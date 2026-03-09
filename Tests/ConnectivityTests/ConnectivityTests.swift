import Foundation
import Testing
@testable import Connectivity

private struct Payload: Codable, Equatable {
    let value: Int
}

extension ConnectivityMessageKey {
    static let customTestKey: Self = "custom-key"
}

extension ConnectivityChannel {
    static let customTestChannel: Self = "custom-test-channel"
}

@Test func connectivityMessageKeySupportsStringLiteralAndCodableRoundtrip() throws {
    let key: ConnectivityMessageKey = .customTestKey
    #expect(key.rawValue == "custom-key")
    #expect(key.description == "custom-key")

    let encoded = try JSONEncoder().encode(key)
    let decoded = try JSONDecoder().decode(ConnectivityMessageKey.self, from: encoded)
    #expect(decoded == key)
}

@Test func connectivityChannelSupportsStringLiteralAndCodableRoundtrip() throws {
    let channel: ConnectivityChannel = .customTestChannel
    #expect(channel.rawValue == "custom-test-channel")
    #expect(channel.description == "custom-test-channel")

    let encoded = try JSONEncoder().encode(channel)
    let decoded = try JSONDecoder().decode(ConnectivityChannel.self, from: encoded)
    #expect(decoded == channel)
}

@Test func connectivityMessageEncodesAndDecodesThroughDictionary() throws {
    let payload = Payload(value: 42)
    let message = try ConnectivityMessage(
        key: .sharedSettings,
        value: payload,
        destination: .watchOS,
        channel: .settings
    )

    let decodedPayload = try JSONDecoder().decode(
        Payload.self,
        from: #require(message.jsonValue.data(using: .utf8))
    )
    #expect(decodedPayload == payload)
    #expect(message.destination == .watchOS)

    let decodedFromDictionary = try #require(ConnectivityMessage(dict: message.dictionary))
    #expect(decodedFromDictionary.key == message.key)
    #expect(decodedFromDictionary.jsonValue == message.jsonValue)
    #expect(decodedFromDictionary.destination == message.destination)
    #expect(decodedFromDictionary.channel == message.channel)
}

@Test func connectivityMessageReductionKeepsNewestPerKey() {
    let older = ConnectivityMessage(dict: [
        "key": ConnectivityMessageKey.sharedSettings.rawValue,
        "value": "{\"value\":1}",
        "timestamp": 1.0,
    ])!
    let newer = ConnectivityMessage(dict: [
        "key": ConnectivityMessageKey.sharedSettings.rawValue,
        "value": "{\"value\":2}",
        "timestamp": 2.0,
    ])!
    let secondKey = ConnectivityMessage(dict: [
        "key": "another-key",
        "value": "{\"value\":3}",
        "timestamp": 1.5,
    ])!

    var log = [older, newer, secondKey]
    log.reduce(ifLonger: 2)

    #expect(log.count == 2)
    #expect(log.contains(where: { $0.key == .sharedSettings && $0.jsonValue == newer.jsonValue }))
    #expect(log.contains(where: { $0.key.rawValue == "another-key" }))
}

@Test func connectivityRecordReplaceIfNewestOnlyUpdatesOnNewerTimestamp() {
    var records: [ConnectivityMessageKey: ConnectivityRecord] = [:]
    let key = ConnectivityMessageKey.sharedSettings

    records.replaceIfNewest(ConnectivityRecord(jsonValue: "old", timestamp: 10), for: key)
    records.replaceIfNewest(ConnectivityRecord(jsonValue: "stale", timestamp: 9), for: key)
    #expect(records[key]?.jsonValue == "old")

    records.replaceIfNewest(ConnectivityRecord(jsonValue: "new", timestamp: 11), for: key)
    #expect(records[key]?.jsonValue == "new")
}

@Test func connectivityMessageComparableSortsByTimestampAscending() {
    let latest = ConnectivityMessage(dict: [
        "key": "k1",
        "value": "1",
        "timestamp": 3.0,
    ])!
    let earliest = ConnectivityMessage(dict: [
        "key": "k2",
        "value": "2",
        "timestamp": 1.0,
    ])!
    let middle = ConnectivityMessage(dict: [
        "key": "k3",
        "value": "3",
        "timestamp": 2.0,
    ])!

    let sorted = [latest, earliest, middle].sorted()
    #expect(sorted.map(\.timestamp) == [1.0, 2.0, 3.0])
}
