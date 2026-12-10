import AppKit
import SwiftUI
import SwitcherCore
import UniformTypeIdentifiers

/// UI layer: fixed sizes and fonts of the switcher panel (docs/kb/product-spec.md section 4).
/// Colors come from the system (accent color, light and dark mode), so the panel follows the Mac's theme.
enum Theme {
    static let listWidth: CGFloat = 620
    static let outerPadding: CGFloat = 8
    static let panelCornerRadius: CGFloat = 22
    /// The panel never covers more than this part of the screen's width or height.
    static let maxScreenFraction: CGFloat = 0.9

    // List rows.
    static let rowSpacing: CGFloat = 2
    static let rowPadding: CGFloat = 10
    static let rowCornerRadius: CGFloat = 12
    static let iconSpacing: CGFloat = 12

    // Tiles.
    static let tileSpacing: CGFloat = 8
    static let tilePadding: CGFloat = 10
    static let tileTitleGap: CGFloat = 6
    static let tileTitleHeight: CGFloat = 16
    static let tileCornerRadius: CGFloat = 16
    /// Icon tiles are wider than the icon, so the title has room.
    static let tileMinContentWidth: CGFloat = 132

    static let titleFont = Font.system(size: 13, weight: .semibold)
    static let subtitleFont = Font.system(size: 11)
    static let titleNSFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
    static let tileTitleFont = Font.system(size: 12, weight: .medium)
    static let tileTitleNSFont = NSFont.systemFont(ofSize: 12, weight: .medium)
}

/// UI layer: the sizes that depend on the Layout and Picture settings. The panel size is computed here from
/// the item count, never from SwiftUI's fitting size, so the panel is never 0 × 0.
struct PanelMetrics: Equatable {
    let layout: PanelLayout
    let preview: PreviewStyle

    /// The picture of one item: the app icon, or the area for the window screenshot.
    var pictureSize: CGSize {
        switch (layout, preview) {
        case (.list, .appIcon): CGSize(width: 32, height: 32)
        case (.list, .screenshot): CGSize(width: 72, height: 45)
        case (.horizontal, .appIcon): CGSize(width: 96, height: 96)
        case (.horizontal, .screenshot): CGSize(width: 208, height: 130)
        }
    }

    /// The app icon on the corner of a screenshot.
    var badgeSize: CGFloat { layout == .list ? 20 : 36 }

    /// The app icon shown in the screenshot area when there is no screenshot.
    var fallbackIconSize: CGFloat { layout == .list ? 36 : 80 }

    /// One list row (full width) or one tile.
    var itemSize: CGSize {
        switch layout {
        case .list:
            return CGSize(width: Theme.listWidth - 2 * Theme.outerPadding, height: max(48, pictureSize.height + 14))
        case .horizontal:
            let width = max(pictureSize.width, Theme.tileMinContentWidth) + 2 * Theme.tilePadding
            let height = pictureSize.height + Theme.tileTitleGap + Theme.tileTitleHeight + 2 * Theme.tilePadding
            return CGSize(width: width, height: height)
        }
    }

    var spacing: CGFloat { layout == .list ? Theme.rowSpacing : Theme.tileSpacing }

    /// Room for the title text of one item.
    var titleWidth: CGFloat {
        switch layout {
        case .list: itemSize.width - 2 * Theme.rowPadding - pictureSize.width - Theme.iconSpacing - 4
        case .horizontal: itemSize.width - 2 * Theme.tilePadding - 4
        }
    }

    /// True when `text` fits on the title line without being cut.
    @MainActor
    func titleFits(_ text: String) -> Bool {
        let font = layout == .list ? Theme.titleNSFont : Theme.tileTitleNSFont
        return (text as NSString).size(withAttributes: [.font: font]).width <= titleWidth
    }

    /// Columns and rows for `count` items on a screen whose visible area is `screen`.
    func grid(count: Int, screen: CGSize) -> GridShape {
        switch layout {
        case .list:
            return GridShape(columns: count > 0 ? 1 : 0, rows: count)
        case .horizontal:
            let room = screen.width * Theme.maxScreenFraction - 2 * Theme.outerPadding
            let maxColumns = TileGrid.fitting(Double(room), itemLength: Double(itemSize.width), spacing: Double(spacing))
            return TileGrid.shape(count: count, maxColumns: maxColumns)
        }
    }

    /// The panel size for `count` items. The list shows at most `maxVisibleRows` rows; tiles fit the screen.
    /// Both scroll when there are more.
    func panelSize(count: Int, maxVisibleRows: Int, screen: CGSize) -> CGSize {
        let shape = grid(count: count, screen: screen)
        let visibleRows: Int
        switch layout {
        case .list:
            visibleRows = min(max(shape.rows, 1), max(maxVisibleRows, 1))
        case .horizontal:
            let room = screen.height * Theme.maxScreenFraction - 2 * Theme.outerPadding
            let fit = TileGrid.fitting(Double(room), itemLength: Double(itemSize.height), spacing: Double(spacing))
            visibleRows = min(max(shape.rows, 1), fit)
        }
        let rows = CGFloat(visibleRows)
        let height = rows * itemSize.height + (rows - 1) * spacing + 2 * Theme.outerPadding
        guard layout == .horizontal else { return CGSize(width: Theme.listWidth, height: height) }
        let columns = CGFloat(max(shape.columns, 1))
        return CGSize(width: columns * itemSize.width + (columns - 1) * spacing + 2 * Theme.outerPadding, height: height)
    }
}

/// UI layer: app icons, cached per process.
@MainActor
enum IconCache {
    private static var cache: [String: NSImage] = [:]

    static func icon(pid: Int32, bundleID: String?) -> NSImage {
        let key = "\(pid)-\(bundleID ?? "")"
        if let cached = cache[key] { return cached }
        let image = NSRunningApplication(processIdentifier: pid)?.icon
            ?? bundleID.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
                .map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSWorkspace.shared.icon(for: .applicationBundle)
        cache[key] = image
        return image
    }
}
