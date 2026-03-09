//
//  WCSession+Utils.swift
//  Connectivity
//
//  Created by Uladzimir Kelin on 23.12.25.
//

import WatchConnectivity

public extension WCSession {
    /// Check if a background/foreground message could be send, according to Apple docs.
    var canSend: Bool {
        #if os(watchOS)
        activationState == .activated
        #else
        activationState == .activated
            && isPaired
            && isWatchAppInstalled
        #endif
    }
}
