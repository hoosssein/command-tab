import Foundation

/// Model layer: the columns and rows of the tiles layout (docs/kb/product-spec.md section 4).
public struct GridShape: Equatable, Sendable {
    public var columns: Int
    public var rows: Int

    public init(columns: Int, rows: Int) {
        self.columns = columns
        self.rows = rows
    }
}

/// Model layer: grid math for the tiles layout.
public enum TileGrid {
    /// `count` tiles with at most `maxColumns` in a row. Rows are balanced, so the last row is not
    /// nearly empty: 9 tiles with room for 8 give 5 + 4, not 8 + 1.
    public static func shape(count: Int, maxColumns: Int) -> GridShape {
        guard count > 0 else { return GridShape(columns: 0, rows: 0) }
        let maxColumns = max(1, maxColumns)
        let rows = (count + maxColumns - 1) / maxColumns
        let columns = (count + rows - 1) / rows
        return GridShape(columns: columns, rows: rows)
    }

    /// How many items of `itemLength` fit in `length`, with `spacing` between them. At least 1.
    public static func fitting(_ length: Double, itemLength: Double, spacing: Double) -> Int {
        guard itemLength > 0 else { return 1 }
        return max(1, Int((length + spacing) / (itemLength + spacing)))
    }
}
