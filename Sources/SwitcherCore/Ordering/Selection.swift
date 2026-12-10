import Foundation

/// Model layer: selection math for the switcher rows.
public enum Selection {
    /// Moves `index` by `delta` rows, wrapping around at both ends.
    public static func moved(_ index: Int, by delta: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((index + delta) % count + count) % count
    }

    /// The selection after the rows at `removed` are deleted. The selection stays at the same position,
    /// so the row after a removed selected row becomes selected. At the end it moves to the new last row.
    public static func afterRemoval(selected: Int, removed: Set<Int>, oldCount: Int) -> Int {
        let newCount = oldCount - removed.filter { $0 >= 0 && $0 < oldCount }.count
        guard newCount > 0 else { return 0 }
        let before = removed.filter { $0 >= 0 && $0 < selected }.count
        return min(max(0, selected - before), newCount - 1)
    }
}
