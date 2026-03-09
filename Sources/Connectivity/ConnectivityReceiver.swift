//
//  WatchReceiver.swift
//  Connectivity
//
//  Created by Vladimir Kelin on 17.01.23.
//

import Combine
import FileStorage
import WatchConnectivity

/// Recivers data from the paired counterpart. Stores the last received data, no additional store needed.
/// Uses both channels of messaging: guaranted delivery with background support and fast messages.
/// An app could have only one Receiver for a `channel`.
@MainActor
public class ConnectivityReceiver {
    /// Called when remote data arrives. Object is a ConnectivityReceiver.
    public static let didReceiveDataNotification = Notification.Name(
        "ConnectivityReceiverDidReceiveDataNotification"
    )

    /// Channel through wich communication goes. Sender should have the same channel.
    public let channel: ConnectivityChannel

    /// Where the messages should be received.
    public let destination: ConnectivityCounterpart

    /// If `true`, the receiver will summarize the log producing unique `records` for every key.
    /// This is needed when we care only about last value, for example subscription status.
    public let uniqueKeys: Bool

    public let sessionManager = ConnectivitySessionManager.shared

    public var watchSession: WCSession { sessionManager.session }

    /// Applied for `log` and `storedLog`.
    public let maxLogLength: Int

    /// The latest processed messages are stored here.
    /// All the received messages stored here to prevent situation when data is replaced by new data before processed.
    /// Also helps, when sometimes `receivedApplicationContext` fails to get the pervious data.
    public private(set) var log = [ConnectivityMessage]()

    private let storedLogUserDefaultsKey = "ConnectivityReceiver.storedMessageLog"

    /// Records have the latest value (with timestamp) for the given key. Obtained from the messages.
    /// This value is ignored if `uniqueKeys = false`.
    public private(set) var records = [ConnectivityMessageKey: ConnectivityRecord]()

    private var lastReceivedUserInfo: [String: Any] = [:]

    /// Messages recently received from various connectivity channels
    private var receivedLog: [ConnectivityMessage] {
        var arrayOfDicts = [[String: Any]]()
        arrayOfDicts += watchSession.receivedApplicationContext["log"] as? [[String: Any]] ?? []
        arrayOfDicts += lastReceivedUserInfo["log"] as? [[String: Any]] ?? []
        return arrayOfDicts.compactMap { ConnectivityMessage(dict: $0) }
    }

    /// Here the `log` is stored between app runs for consistency.
    private var storedLog: FileArrayStorage<ConnectivityMessage>

    /// Store values so when the app started we always have last data.
    /// This value is ignored if `uniqueKeys = false`.
    private var storedRecords: FileObjectStorage<[ConnectivityMessageKey: ConnectivityRecord]>

    private var combineSubscriptions = [AnyCancellable]()

    /// Create receiver listening for messages at specific channel.
    /// - Parameters:
    ///   - target: Explicitly specify counterpart, where the message should be received, for filtering.
    ///   - channel: Channel from which to receive, for filtering and cache. Consider as unique id.
    ///   - uniqueKeys: If `true` will populate `records` dictionary, with the latest values from
    ///   log for every key.
    ///   - maxLogLength: Log length limit, for both in-memory and stored.
    public init(
        receiveIn target: ConnectivityCounterpart,
        via channel: ConnectivityChannel,
        uniqueKeys: Bool,
        maxLogLength: Int = 100
    ) {
        self.destination = target
        self.channel = channel
        self.uniqueKeys = uniqueKeys
        self.maxLogLength = maxLogLength
        storedLog = FileArrayStorage(
            fileName: "ConnectivityReceiverLog-\(channel.rawValue)",
            maxSize: maxLogLength
        )
        storedRecords = FileObjectStorage(
            [ConnectivityMessageKey: ConnectivityRecord].self,
            fileName: "ConnectivityReceiverRecords-\(channel.rawValue)"
        )
        setupDelegateListeners()

        Task { @MainActor in
            var awakenLog: [ConnectivityMessage]? = nil
            do {
                awakenLog = try await storedLog.getAll()
                if uniqueKeys {
                    // Process the stroed values, so we have something at start
                    records = try await storedRecords.get() ?? [:]
                }
            } catch {
                consoleLog("ConnectivityReceiver failed to awake log:", error)
            }
            log = awakenLog ?? []
            processReceivedData()
        }
    }

    /// Send message to itself.
    public func appendMessage(_ message: ConnectivityMessage) {
        var prepared = message.withChannel(channel)
        if prepared.destination == nil {
            prepared = prepared.withDestination(destination)
        }
        log.append(prepared)
        processReceivedData()
    }

    /// Clear all received data
    public func clear() {
        log = []
        records = [:]
        lastReceivedUserInfo = [:]
        Task {
            do {
                try await storedLog.clear()
                try await storedRecords.clear()
            } catch {
                consoleLog("ConnectivityReceiver.clear:", error)
            }
        }
    }

    public func dumpToFile() {
        Task {
            do {
                try await storedLog.appendBatch(log)
                try await storedRecords.save(records)
            } catch {
                consoleLog("ConnectivityReceiver.dumpToFile", error)
            }
        }
    }

    private func notifyAboutUpdate() {
        NotificationCenter.default.post(
            name: type(of: self).didReceiveDataNotification,
            object: self,
            userInfo: nil
        )
    }

    /// Main data processing. All data (stored and received) should pass this method.
    /// The data is merged and sorted so the risk of missing or misordered messages is reduced.
    private func processReceivedData() {
        // Merge all messages together, the `reduce()` and `updateValues(with:)`
        // will decide which are the latest ones.
        var mergedLog = receivedLog.filter(matchesReceiver)
        mergedLog += log
        mergedLog = mergedLog.filter(matchesReceiver)
        mergedLog.reduce(ifLonger: maxLogLength)
        // Save for future, otherwise if the app will restart it will have no messages.
        log = mergedLog
        if uniqueKeys {
            updateValues(with: mergedLog)
        }
        notifyAboutUpdate()
        dumpToFile()
    }

    private func updateValues(with log: [ConnectivityMessage]) {
        // By timestamp, latest at the end.
        let sortedLog = log.sorted()
        var newRecords = records
        for message in sortedLog {
            newRecords.replaceIfNewest(message.makeRecord(), for: message.key)
        }
        records = newRecords
    }

    private func matchesReceiver(_ message: ConnectivityMessage) -> Bool {
        message.destination == destination
            && message.channel == channel
    }
}

// MARK: WCSessionDelegate events
private extension ConnectivityReceiver {
    func setupDelegateListeners() {
        let multicast = sessionManager.delegate
        multicast.activationDidComplete
            .sink(receiveValue: handleActivationDidComplete)
            .store(in: &combineSubscriptions)
        multicast.didReceiveApplicationContext
            .sink(receiveValue: handleApplicationContext)
            .store(in: &combineSubscriptions)
        multicast.didReceiveMessage
            .sink(receiveValue: handleMessage)
            .store(in: &combineSubscriptions)
        multicast.didReceiveUserInfo
            .sink { [weak self] userInfo in
                self?.handleUserInfo(userInfo.propertyList)
            }
            .store(in: &combineSubscriptions)
    }

    func handleActivationDidComplete(_ result: Result<WCSessionActivationState, Error>) {
        switch result {
        case .success(let activationState):
            if activationState == .activated {
                processReceivedData()
            }
        case .failure(let error):
            consoleLog("\(type(of: self)): WCSession activation failed:", error)
        }
    }

    func handleApplicationContext(_ context: PropertyListSendable) {
        processReceivedData()
    }

    func handleMessage(_ message: PropertyListSendable) {
        guard let connectivityMessage = ConnectivityMessage(dict: message.propertyList) else {
            consoleLog("ERROR: \(type(of: self)) received unexpected message:", message)
            return
        }

        log += [connectivityMessage]
        processReceivedData()
    }

    func handleUserInfo(_ userInfo: [String: Any]) {
        lastReceivedUserInfo = userInfo
        processReceivedData()
    }
}

// MARK: Sendable
extension ConnectivityReceiver: Sendable {
    // Sendable, since @MainActor
}
