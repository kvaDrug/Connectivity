//
//  SessionDelegateMulticast.swift
//  Connectivity
//
//  Created by Uladzimir Kelin on 1.04.25.
//

@preconcurrency public import Combine
import WatchConnectivity

/// Multicasts delegate messages through publishes, so many receivers can subscribe.
/// - Note: Use public `AnyPublisher` properties to subscribe. Private
/// `PassthroughSubject` properties are incapsulated to prevent `.send()` from
/// being called outside of the class.
@MainActor
public final class SessionDelegateMulticast: NSObject, WCSessionDelegate {
    public let activationDidComplete: AnyPublisher<Result<WCSessionActivationState, Error>, Never>

    public let didReceiveApplicationContext: AnyPublisher<PropertyListSendable, Never>

    public let didReceiveMessage: AnyPublisher<PropertyListSendable, Never>

    public let didReceiveUserInfo: AnyPublisher<PropertyListSendable, Never>

    public let didFinishUserInfoTransfer: AnyPublisher<UserInfoTransferStatus, Never>

    public let reachabilityDidChange: AnyPublisher<Bool, Never>

    private let _activationDidComplete = PassthroughSubject<
        Result<WCSessionActivationState, Error>, Never
    >()

    private let _didReceiveApplicationContext = PassthroughSubject<PropertyListSendable, Never>()

    private let _didReceiveMessage = PassthroughSubject<PropertyListSendable, Never>()

    private let _didReceiveUserInfo = PassthroughSubject<PropertyListSendable, Never>()

    private let _didFinishUserInfoTransfer = PassthroughSubject<UserInfoTransferStatus, Never>()

    private let _reachabilityDidChange = PassthroughSubject<Bool, Never>()

    public override init() {
        activationDidComplete = _activationDidComplete.eraseToAnyPublisher()
        didReceiveApplicationContext = _didReceiveApplicationContext.eraseToAnyPublisher()
        didReceiveMessage = _didReceiveMessage.eraseToAnyPublisher()
        didReceiveUserInfo = _didReceiveUserInfo.eraseToAnyPublisher()
        didFinishUserInfoTransfer = _didFinishUserInfoTransfer.eraseToAnyPublisher()
        reachabilityDidChange = _reachabilityDidChange.eraseToAnyPublisher()
        super.init()
    }

    public nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        Task { @MainActor in
            if let someError = error {
                _activationDidComplete.send(.failure(someError))
            } else {
                _activationDidComplete.send(.success(activationState))
            }
        }
    }

    public nonisolated func session(
        _ session: WCSession,
        didReceiveApplicationContext context: [String: Any]
    ) {
        let sendableContext = PropertyListSendable(context)
        Task { @MainActor in
            self._didReceiveApplicationContext.send(sendableContext)
        }
    }

    public nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let sendableMessage = PropertyListSendable(message)
        Task { @MainActor in
            _didReceiveMessage.send(sendableMessage)
        }
    }

    public nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        let sendableUserInfo = PropertyListSendable(userInfo)
        Task { @MainActor in
            _didReceiveUserInfo.send(sendableUserInfo)
        }
    }

    public nonisolated func session(
        _ session: WCSession,
        didFinish userInfoTransfer: WCSessionUserInfoTransfer,
        error: Error?
    ) {
        let status = UserInfoTransferStatus(userInfoTransfer, error: error)
        Task { @MainActor in
            _didFinishUserInfoTransfer.send(status)
        }
    }

    public nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let isReachable = session.isReachable
        Task { @MainActor in
            _reachabilityDidChange.send(isReachable)
        }
    }

    #if os(iOS)
    public nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
    }

    public nonisolated func sessionDidDeactivate(_ session: WCSession) {
    }
    #endif
}

// MARK: - Sendables
extension SessionDelegateMulticast: Sendable {
    // Errors supressed with @preconcurrency import
    // @MainActor
}

/// We can't send typical property list represented as [String: Any] because of Any.
/// However we know, that Any there could be only Number, String, etc. So we use this workaround
/// to make that dictionary Sendable.
public struct PropertyListSendable: @unchecked Sendable {
    public var propertyList: [String: Any]

    public init(_ dictionary: [String: Any]) {
        propertyList = dictionary
    }
}

/// Immutable data for WCSessionUserInfoTransfer.
public struct UserInfoTransferStatus: Sendable {
    #if os(iOS)
    public let isCurrentComplicationInfo: Bool
    #endif

    public let isTransferring: Bool

    public let error: (any Error)?

    public init(_ transfer: WCSessionUserInfoTransfer, error: Error?) {
        #if os(iOS)
        isCurrentComplicationInfo = transfer.isCurrentComplicationInfo
        #endif
        isTransferring = transfer.isTransferring
        self.error = error
    }
}
