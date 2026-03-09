//
//  Portable.swift
//  Connectivity
//
//  Created by Vladimir Kelin with help of Codex on 9.03.26.
//

public import Combine

/// Reactive state object that can be transferred through Connectivity.
@MainActor
public protocol Portable: ObservableObject {
    associatedtype PortableRepresentation: Codable

    /// Current codable snapshot used for transfer.
    var portable: PortableRepresentation { get }

    /// Applies a snapshot received from the counterpart.
    func updateValues(with portable: PortableRepresentation)
}
