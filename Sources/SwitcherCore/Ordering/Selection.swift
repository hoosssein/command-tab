import Foundation

/// Model layer: selection math for the switcher rows.
public enum Selection {
    /// Moves `index` by `delta` rows, wrapping around at both ends.
    public static func moved(_ index: Int, by delta: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((index + delta) % count + count) % count
    }

    /// Moves `index` one grid row up (`delta` < 0) or down (`delta` > 0) in a grid of `columns` columns,
    /// filled row by row from the top left. The column stays the same and the rows wrap around.
    /// When the target row is shorter (the last row), the last item is selected. With only one row,
    /// it moves one item, like `moved`, so ↑ and ↓ still do something.
    public static func movedByRow(_ index: Int, by delta: Int, count: Int, columns: Int) -> Int {
        guard count > 0 else { return 0 }
        let columns = max(1, columns)
        let rows = (count + columns - 1) / columns
        guard rows > 1 else { return moved(index, by: delta, count: count) }
        let index = min(max(0, index), count - 1)
        let row = ((index / columns + delta) % rows + rows) % rows
        return min(row * columns + index % columns, count - 1)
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
