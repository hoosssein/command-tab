import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// UI layer: sizes and fonts of the switcher panel (docs/kb/product-spec.md section 4).
/// Colors come from the system (accent color, light and dark mode), so the panel follows the Mac's theme.
enum Theme {
    static let panelWidth: CGFloat = 620
    static let outerPadding: CGFloat = 8
    static let rowHeight: CGFloat = 48
    static let rowSpacing: CGFloat = 2
    static let rowPadding: CGFloat = 10
    static let iconSize: CGFloat = 32
    static let iconSpacing: CGFloat = 12
    static let rowCornerRadius: CGFloat = 12
    static let panelCornerRadius: CGFloat = 22

    static let titleFont = Font.system(size: 13, weight: .semibold)
    static let subtitleFont = Font.system(size: 11)
    static let titleNSFont = NSFont.systemFont(ofSize: 13, weight: .semibold)

    /// Room for the title text in a row.
    static let titleWidth: CGFloat = panelWidth - 2 * outerPadding - 2 * rowPadding - iconSize - iconSpacing - 4

    /// True when `text` fits on the title line without being cut.
    @MainActor
    static func titleFits(_ text: String) -> Bool {
        (text as NSString).size(withAttributes: [.font: titleNSFont]).width <= titleWidth
    }

    /// Panel height for `rows` rows, showing at most `maxRows`.
    static func panelHeight(rows: Int, maxRows: Int) -> CGFloat {
        let n = CGFloat(min(max(rows, 1), max(maxRows, 1)))
        return n * rowHeight + (n - 1) * rowSpacing + 2 * outerPadding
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
