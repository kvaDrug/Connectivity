//
//  WatchSender.swift
//  Connectivity
//
//  Created by Vladimir Kelin on 17.01.23.
//

import Combine
import Foundation
import WatchConnectivity

/// Sends data to the paired counterpart.
/// Uses both connectivity provided ways of messaging: guaranted delivery with background support;
/// and fast messages.
/// An app could have only one Sender for a `channel`.
@MainActor
public final class ConnectivitySender {
    /// Every message will be marked with this target, so it will be delievered to the correct
    /// address.
    public let target: ConnectivityCounterpart

    /// Channel through wich communication goes. Receiver should have the same channel.
    /// Consider this as a label for filtering.
    public let channel: ConnectivityChannel

    /// If the log length greater then this constant, it will be reduced automatically
    public let maxLogLength = 20

    public let sessionManager = ConnectivitySessionManager.shared

    public var watchSession: WCSession {
        sessionManager.session
    }

    /// Last sent messages
    public var log = [ConnectivityMessage]()

    public var complicationUserInfoSettings: ComplicationUserInfoSettings

    private static let lastComplicationInfoTransferDateKey =
        "ConnectivitySender.lastComplicationInfoTransferDate"

    /// The last date of `transferCurrentComplicationUserInfo` call.
    /// Allows to throttle limited transfers if there are too much requests.
    private var lastComplicationInfoTransferDate: Date? {
        get {
            UserDefaults.standard.object(forKey: Self.lastComplicationInfoTransferDateKey) as? Date
        }
        set {
            UserDefaults.standard.set(
                newValue,
                forKey: Self.lastComplicationInfoTransferDateKey
            )
        }
    }

    private var combineSubscriptions = [AnyCancellable]()

    public init(
        sendingTo target: ConnectivityCounterpart,
        via channel: ConnectivityChannel,
        complicationSettings: ComplicationUserInfoSettings = .default
    ) {
        self.target = target
        self.channel = channel
        complicationUserInfoSettings = complicationSettings

        setupDelegateListeners()
    }

    public func send(_ message: ConnectivityMessage) {
        let message = message
            .withDestination(target)
            .withChannel(channel)

        sendFastMessage(message)

        log.append(message)
        log.reduce(ifLonger: maxLogLength)
        sendLog()
    }

    /// For stability will send the entire message log. Receiver will consider the newest messages
    private func sendLog() {
        guard watchSession.canSend else {
            // Can't send right now, wait for activation
            return
        }

        let arrayOfDicts = log.map { $0.dictionary }
        // Application Context
        do {
            try watchSession.updateApplicationContext(["log": arrayOfDicts])
        } catch let err {
            consoleLog("updateApplicationContext ERROR while sending data:", err)
        }

        #if os(iOS)
        // ComplicationUserInfo
        let canThrottle =
            watchSession.remainingComplicationUserInfoTransfers
            < complicationUserInfoSettings.throttledTransfers
        var isThrottled = false
        if canThrottle,
            let lastTransfDate = lastComplicationInfoTransferDate
        {
            isThrottled =
                Date().timeIntervalSince(lastTransfDate)
                >= complicationUserInfoSettings.throttlingInterval
        }
        if !isThrottled {
            // transferCurrentComplicationUserInfo() doesn't send data directly
            // to complications, however it has higher priority then
            // transferUserInfo(). Also, it will wake watchOS app in the background.
            watchSession.transferCurrentComplicationUserInfo(["log": arrayOfDicts])
            lastComplicationInfoTransferDate = Date()
        }
        #endif
    }

    private func sendFastMessage(_ msg: ConnectivityMessage) {
        guard watchSession.canSend else { return }
        watchSession.sendMessage(msg.dictionary, replyHandler: nil)
    }
}

// MARK: WCSessionDelegate events
private extension ConnectivitySender {
    func setupDelegateListeners() {
        let multicast = sessionManager.delegate
        multicast.activationDidComplete
            .sink(receiveValue: handleActivationDidComplete)
            .store(in: &combineSubscriptions)
        multicast.didFinishUserInfoTransfer
            .sink(receiveValue: handleDidFinishUserInfoTransfer)
            .store(in: &combineSubscriptions)
    }

    func handleActivationDidComplete(with result: Result<WCSessionActivationState, any Error>) {
        switch result {
        case .failure(let error):
            consoleLog("\(type(of: self)): WCSession activation failed:", error)
        case .success(_):
            sendLog()
        }
    }

    func handleDidFinishUserInfoTransfer(_ status: UserInfoTransferStatus) {
        guard let e = status.error else { return }
        var errorMsg = "Error while transfering user info"
        #if os(iOS)
        errorMsg += "(isComplications=\(status.isCurrentComplicationInfo))"
        #endif
        errorMsg += "\(e)"
        debugLog(errorMsg)
    }
}

// MARK: ComplicationUserInfoSettings
public extension ConnectivitySender {
    /// Complication user info (`transferCurrentComplicationUserInfo`,
    /// `remainingComplicationUserInfoTransfers`) is a special way to transfer
    /// UserInfo to watchOS fater, with higher priority and in the background.
    struct ComplicationUserInfoSettings: Sendable {
        /// The limit defined in `WCSession.remainingComplicationUserInfoTransfers` docs.
        /// The complications transfers are limited.
        public let dailyTransfersLimit = 50

        /// The transfers without throttling. First n transfers that will be send
        /// without any delay. Normally user should't use them all.
        public let quickTransfers: Int

        public var throttledTransfers: Int {
            max(0, dailyTransfersLimit - quickTransfers)
        }

        /// Throttling interval that applies to the last `(dailyTransfersLimit - quickTransfers)`
        /// transfers. If the user uses all `quickTransfers`, we need to make sure
        /// that data on the complications is still getting updated.
        public let throttlingInterval: TimeInterval

        public init(quickTransfers: Int, throttlingInterval: TimeInterval) {
            self.quickTransfers = quickTransfers
            self.throttlingInterval = throttlingInterval
        }

        public static let `default` = ConnectivitySender.ComplicationUserInfoSettings(
            quickTransfers: 40,
            throttlingInterval: 10 * 60
        )
    }
}
