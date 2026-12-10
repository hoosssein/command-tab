import Foundation

/// Model layer: keys in most-recently-used order (index 0 = most recent).
public struct MRUList<Key: Hashable & Sendable>: Sendable, Equatable {
    public private(set) var keys: [Key] = []
    /// The list never grows past this; the oldest keys are dropped.
    public let capacity: Int

    public init(capacity: Int = 1000) {
        self.capacity = max(1, capacity)
    }

    /// Moves `key` to the front (adds it if it is new).
    public mutating func touch(_ key: Key) {
        if let index = keys.firstIndex(of: key) {
            if index == 0 { return }
            keys.remove(at: index)
        }
        keys.insert(key, at: 0)
        if keys.count > capacity { keys.removeLast(keys.count - capacity) }
    }

    /// Adds the keys that are not in the list yet at the end, in the given order. Known keys keep their place.
    public mutating func seed(_ newKeys: [Key]) {
        var known = Set(keys)
        for key in newKeys where known.insert(key).inserted {
            keys.append(key)
        }
        if keys.count > capacity { keys.removeLast(keys.count - capacity) }
    }

    public mutating func remove(_ key: Key) {
        keys.removeAll { $0 == key }
    }

    public mutating func removeAll(where shouldRemove: (Key) -> Bool) {
        keys.removeAll(where: shouldRemove)
    }

    /// Rank of each key: 0 for the most recent.
    public var ranks: [Key: Int] {
        var result: [Key: Int] = [:]
        result.reserveCapacity(keys.count)
        for (index, key) in keys.enumerated() { result[key] = index }
        return result
    }

    public func rank(of key: Key) -> Int? { keys.firstIndex(of: key) }

    public var first: Key? { keys.first }
}
