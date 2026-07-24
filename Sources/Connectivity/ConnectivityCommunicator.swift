//
//  ConnectivityCommunicator.swift
//  Connectivity
//
//  Created by Uladzimir Kelin on 14.10.25.
//

import Combine
import Foundation

/// Incapsulates communication between iOS and watchOS apps using Connectivity.
/// The data, that needs to be stored, transfered through `Portable`,
/// however `receiver` and `sender` could be also used for messages.
///
/// App must have only one Communicator, and only one Receiver and Sender.
@MainActor
public final class ConnectivityCommunicator {
    public let receiver: ConnectivityReceiver

    public let sender: ConnectivitySender

    public static let defaultThrottle: RunLoop.SchedulerTimeType.Stride = .milliseconds(900)

    private let messageKey: ConnectivityMessageKey

    private let makePortableMessage: () throws -> ConnectivityMessage

    /// We use this update block to prevent whole class from being generic on `Portable`.
    private let applyReceivedPortableData: (Data) -> Void

    private let sendingThrottle: RunLoop.SchedulerTimeType.Stride

    /// Prevents loops such as when recevied data gets sent again.
    private var isProcessingReceivedData: Bool = false

    private var cancellables: [AnyCancellable] = []

    /// Initializes a new Communicator with the given observable value that would be shared
    /// between iOS and watchOS apps. For every change a throttled message would be sent under the given key.
    public init<Observable: Portable>(
        observable: Observable,
        key: ConnectivityMessageKey = .sharedSettings,
        throttle: RunLoop.SchedulerTimeType.Stride = defaultThrottle
    ) where Observable.PortableRepresentation: Codable {
        messageKey = key
        sendingThrottle = throttle
        #if os(watchOS)
        receiver = ConnectivityReceiver(
            receiveIn: .watchOS,
            via: .settings,
            uniqueKeys: true
        )
        sender = ConnectivitySender(sendingTo: .iOS, via: .settings)
        #else
        receiver = ConnectivityReceiver(receiveIn: .iOS, via: .settings, uniqueKeys: true)
        sender = ConnectivitySender(sendingTo: .watchOS, via: .settings)
        #endif
        makePortableMessage = {
            try ConnectivityMessage(key: key, value: observable.portable)
        }
        applyReceivedPortableData = { data in
            do {
                let portable = try JSONDecoder().decode(
                    Observable.PortableRepresentation.self,
                    from: data
                )
                debugLog("Received:", portable)
                observable.updateValues(with: portable)
            } catch let error {
                consoleLog("Failed to decode `\(key.rawValue)` JSON:", error)
            }
        }
        setupReceiving()
        setupSending(with: observable.objectWillChange.map({ _ in Void() }).eraseToAnyPublisher())
    }
}

private extension ConnectivityCommunicator {
    func setupReceiving() {
        NotificationCenter.default
            .publisher(for: ConnectivityReceiver.didReceiveDataNotification)
            .sink { [weak self] _ in
                Task {
                    guard let s = self else { return }
                    guard s.isProcessingReceivedData == false else { return }
                    s.isProcessingReceivedData = true
                    s.processReceivedConnectivityData()
                    // Defer flag reset to next run loop to handle the race situation
                    // when Portable's `objectWillChange` is scheduled on the
                    // next run loop but flag is not set already.
                    Task { @MainActor in
                        s.isProcessingReceivedData = false
                    }
                }
            }
            .store(in: &cancellables)
    }

    func processReceivedConnectivityData() {
        let records = receiver.records
        guard let jsonStr = records[messageKey]?.jsonValue else { return }
        guard let jsonData = jsonStr.data(using: .utf8) else {
            consoleLog("Corrupted json string for `\(messageKey.rawValue)`!")
            return
        }
        applyReceivedPortableData(jsonData)
    }

    // Automatically sends Portable updates to the counterpart.
    func setupSending(with objectWillChange: AnyPublisher<Void, Never>) {
        objectWillChange
            .throttle(for: sendingThrottle, scheduler: RunLoop.main, latest: true)
            // Reschedule on the next run loop to allow local state to finish updating.
            .delay(for: .milliseconds(0), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let s = self else { return }
                guard !s.isProcessingReceivedData else { return }
                do {
                    s.sender.send(try s.makePortableMessage())
                } catch {
                    consoleLog("ConnectivityMessage init error:", error)
                }
            }
            .store(in: &cancellables)
    }
}
