//
//  ConnectivityRecord.swift
//  Connectivity
//
//  Created by Uladzimir Kelin on 18.10.25.
//

import Foundation

public struct ConnectivityRecord: Equatable, Sendable, Codable {
    public var jsonValue: String

    /// When the record was created, timeIntervalSinceReferenceDate
    public var timestamp: TimeInterval

    public init(jsonValue: String, timestamp: TimeInterval) {
        self.jsonValue = jsonValue
        self.timestamp = timestamp
    }

    public enum CodingKeys: String, CodingKey {
        case jsonValue = "v"
        case timestamp = "t"
    }
}

public extension [ConnectivityMessageKey: ConnectivityRecord] {
    mutating func replaceIfNewest(_ value: ConnectivityRecord, for key: ConnectivityMessageKey) {
        guard let previous = self[key] else {
            self[key] = value
            return
        }
        if value.timestamp > previous.timestamp {
            self[key] = value
        }
    }
}
