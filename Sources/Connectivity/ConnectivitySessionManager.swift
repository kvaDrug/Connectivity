//
//  ConnectivitySessionManager.swift
//  Connectivity
//
//  Created by Uladzimir Kelin on 2.04.25.
//

import WatchConnectivity

/// Stores the session delegate multicast allowing multiple subscriptions to
/// the single session. Managers session activation.
@MainActor
public final class ConnectivitySessionManager {
    public static let shared = ConnectivitySessionManager()

    public var session: WCSession { .default }

    public let delegate: SessionDelegateMulticast

    /// If `true`, fast messages could be send and also complications will
    /// be loaded quickier.
    public var isWatchSessionReachable: Bool {
        session.isReachable
    }

    private init() {
        delegate = SessionDelegateMulticast()

        if WCSession.isSupported() {
            session.delegate = delegate
            session.activate()
        }
    }

    /// This optional method does nothing, but will force`shared` singleton to initialize.
    /// Session activation takes place during initialization. After that Connectivity start
    /// receiving changes and posts update notifications.
    public func activate() {
    }
}

// MARK: Sendable
extension ConnectivitySessionManager: Sendable {
    // Sendable, since the stored properties are Sendable
    // + @MainActor
}
