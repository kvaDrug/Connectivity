//
//  ConnectivityCounterpart.swift
//  Connectivity
//
//  Created by Uladzimir Kelin on 1.04.25.
//

import Foundation

/// Counterpart of WatchConnectivity communication. We mark all messages with this tag,
/// so later we can determine what counterpart should receive the message.
/// This is important for data sent via Application Context, since it's synced between all devices.
/// In future we can introduce ability to send data to the specific watch only, to support multiple
/// paired watches.
public enum ConnectivityCounterpart: Int, Codable, Sendable {
    case iOS = 0
    case watchOS
}
