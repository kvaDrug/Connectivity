//
//  ConnectivityMessage.swift
//  Connectivity
//
//  Created by Vladimir Kelin on 18.01.23.
//

import Foundation

/// Key for connectivity messages.
///
/// New keys can be introduced in extensions:
/// `extension ConnectivityMessageKey { static let myKey: Self = "my-key" }`
public struct ConnectivityMessageKey: RawRepresentable, Codable, Hashable, Sendable,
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

public extension ConnectivityMessageKey {
    /// SharedData transfer.
    static let sharedSettings: Self = "sharedSettings"
}

// MARK: CustomStringConvertible
extension ConnectivityMessageKey: CustomStringConvertible {
    // Custom description without unnecessary module name and type information
    public var description: String {
        rawValue
    }
}

public enum ConnectivityMessageError: Error, LocalizedError, Sendable {
    case failedToEncodeJSONString(key: ConnectivityMessageKey)

    public var errorDescription: String? {
        switch self {
        case .failedToEncodeJSONString(let key):
            "ConnectivityMessage data->string failed, key: \(key.rawValue)"
        }
    }
}

/// A message that travels between iPhone and paired Apple Watch.
/// Only the last message for given key will be received!
/// It may be delayed or lost, so each message has `timestamp` allowing the receiver to find
/// the most relevant data.
public struct ConnectivityMessage {
    public var key: ConnectivityMessageKey

    /// Message payload represented as a JSON string.
    /// WatchConnectivity messaging only supports property list values, so we encode
    /// any codable to a JSON string.
    public var jsonValue: String

    /// When the message is created timeIntervalSinceReferenceDate
    public var timestamp: TimeInterval

    /// Where the message should be delivered. Usually set automatically in the process of sending.
    public var destination: ConnectivityCounterpart?

    /// Channel that the message belongs to.
    public var channel: ConnectivityChannel?

    /// Creates dictionary representation in property-list object style
    public var dictionary: [String: Any] {
        var dict: [String: Any] = [
            "key": key.rawValue,
            "value": jsonValue,
            "timestamp": timestamp,
        ]
        if let someDest = destination?.rawValue {
            dict["->?"] = someDest
        }
        if let someChannel = channel?.rawValue {
            dict["ch"] = someChannel
        }
        return dict
    }

    public init(
        key: ConnectivityMessageKey,
        jsonValue: String,
        destination: ConnectivityCounterpart? = nil,
        channel: ConnectivityChannel? = nil
    ) {
        self.key = key
        self.jsonValue = jsonValue
        timestamp = Date().timeIntervalSinceReferenceDate
        self.destination = destination
        self.channel = channel
    }

    /// - Throws: Encoding errors.
    public init<Value: Codable>(
        key: ConnectivityMessageKey,
        value: Value,
        destination: ConnectivityCounterpart? = nil,
        channel: ConnectivityChannel? = nil
    ) throws {
        let jsonData = try JSONEncoder().encode(value)
        guard let jsonStr = String(bytes: jsonData, encoding: .utf8) else {
            throw ConnectivityMessageError.failedToEncodeJSONString(key: key)
        }
        self.key = key
        self.jsonValue = jsonStr
        timestamp = Date().timeIntervalSinceReferenceDate
        self.destination = destination
        self.channel = channel
    }

    public init?(dict: [String: Any]) {
        guard let keyStr = dict["key"] as? String,
            let val = dict["value"] as? String,
            let timestamp = dict["timestamp"] as? TimeInterval
        else {
            return nil
        }
        key = ConnectivityMessageKey(rawValue: keyStr)
        self.jsonValue = val
        self.timestamp = timestamp
        if let destinationRaw = dict["->?"] as? Int,
            let destination = ConnectivityCounterpart(rawValue: destinationRaw)
        {
            self.destination = destination
        }
        if let channelRaw = dict["ch"] as? String {
            channel = ConnectivityChannel(rawValue: channelRaw)
        }
    }

    /// Set destination for the message.
    public func withDestination(_ newDest: ConnectivityCounterpart?) -> Self {
        var new = self
        new.destination = newDest
        return new
    }

    /// Set channel for the message.
    public func withChannel(_ newChannel: ConnectivityChannel?) -> Self {
        var new = self
        new.channel = newChannel
        return new
    }

    public func makeRecord() -> ConnectivityRecord {
        ConnectivityRecord(jsonValue: jsonValue, timestamp: timestamp)
    }
}

// MARK: Comparable
extension ConnectivityMessage: Comparable, Hashable {
    public static func == (lhs: ConnectivityMessage, rhs: ConnectivityMessage) -> Bool {
        lhs.key == rhs.key
            && lhs.timestamp == rhs.timestamp
            && lhs.destination == rhs.destination
            && lhs.channel == rhs.channel
    }

    public static func < (lhs: ConnectivityMessage, rhs: ConnectivityMessage) -> Bool {
        lhs.timestamp < rhs.timestamp
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(key)
        hasher.combine(timestamp)
        hasher.combine(destination)
        hasher.combine(channel)
    }
}

// MARK: Message Log Tools
public extension Array where Element == ConnectivityMessage {
    /// Remove duplicated messages, keep the last ones. Returns reduced copy.
    func reduced() -> [ConnectivityMessage] {
        var lastMessages = [ConnectivityMessageKey: ConnectivityMessage]()
        for message in self {
            if let sameKeyMsg = lastMessages[message.key] {
                if sameKeyMsg.timestamp < message.timestamp {
                    lastMessages[message.key] = message
                }
            } else {
                lastMessages[message.key] = message
            }
        }
        return Array(lastMessages.values)
    }

    /// If the array is too long, remove duplicated messages, keep the last ones. In place.
    mutating func reduce(ifLonger maxLength: Int = 0) {
        if count > maxLength {
            self = reduced()
        }
    }
}

// MARK: Sendable
extension ConnectivityMessage: Sendable {

}

// MARK: Codable
extension ConnectivityMessage: Codable {

}
