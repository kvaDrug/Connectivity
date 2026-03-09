//
//  ConnectivityChannel.swift
//  Connectivity
//
//  Created by Uladzimir Kelin on 18.11.25.
//

import Foundation

/// Connectivity channel, marked by string id, through wich ConnectivitySender and
/// ConnectivityReceiver communicate.
public enum ConnectivityChannel: String {
    /// Settings-like values.
    case settings = "sett"

    /// Logs emited from Apple Watch.
    case watchLog = "wlog"
}
