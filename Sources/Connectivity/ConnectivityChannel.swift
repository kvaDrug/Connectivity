//
//  ConnectivityChannel.swift
//  Connectivity
//
//  Created by Uladzimir Kelin on 18.11.25.
//

import Foundation

/// Connectivity channel, marked by string id, through wich ConnectivitySender and
/// ConnectivityReceiver communicate.
public struct ConnectivityChannel: RawRepresentable, Codable, Hashable, Sendable,
    ExpressibleByStringLiteral
{
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        rawValue = value
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        rawValue = try container.decode(String.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

// MARK: Default channels
public extension ConnectivityChannel {
    /// Settings-like values.
    static let settings: Self = "sett"

    /// Logs emited from Apple Watch.
    static let watchLog: Self = "wlog"
}

// MARK: CustomStringConvertible
extension ConnectivityChannel: CustomStringConvertible {
    public var description: String {
        rawValue
    }
}
