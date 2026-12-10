import AppKit
import Observation
import SwitcherCore

/// UI layer: one item as shown: the item plus its display title, subtitle and icon.
struct SwitcherRow: Identifiable {
    let id: ItemID
    let item: SwitcherItem
    let title: String
    let subtitle: String
    let icon: NSImage

    /// Builds the rows, with smart titles compared within each app (docs/kb/product-spec.md section 5).
    @MainActor
    static func rows(for items: [SwitcherItem], fits: (String) -> Bool) -> [SwitcherRow] {
        let raw = items.map { $0.hasWindow && !$0.title.isEmpty ? $0.title : $0.appName }
        let titles = TitleShortener.displayTitles(raw, groups: items.map(\.pid), fits: fits)
        return items.indices.map { i in
            let item = items[i]
            return SwitcherRow(id: item.id, item: item, title: titles[i], subtitle: subtitle(for: item),
                               icon: IconCache.icon(pid: item.pid, bundleID: item.bundleID))
        }
    }

    static func subtitle(for item: SwitcherItem) -> String {
        guard item.hasWindow else { return item.appName + " · No open windows" }
        var parts = [item.appName]
        if item.isMinimized { parts.append("Minimized") }
        if item.isAppHidden { parts.append("Hidden") }
        return parts.joined(separator: " · ")
    }

    /// Minimized windows and windows of hidden apps are drawn fainter in the tiles layout.
    var isFaint: Bool { item.isMinimized || item.isAppHidden || !item.hasWindow }
}

/// UI layer: what the switcher panel shows. Observed by `SwitcherView`.
@MainActor
@Observable
final class SwitcherModel {
    private(set) var rows: [SwitcherRow] = []
    private(set) var selected = 0
    /// Changes every time the rows are replaced, so the view can scroll to the selection.
    private(set) var revision = 0
    /// Window screenshots by item, when the Picture setting is "Window screenshot".
    private(set) var thumbnails: [ItemID: NSImage] = [:]
    var maxVisibleRows = 10
    var layout: PanelLayout = .list
    var preview: PreviewStyle = .appIcon
    /// The visible area of the screen the panel is on. Set by the panel before it is shown.
    var screenSize = CGSize(width: 1440, height: 900)

    var metrics: PanelMetrics { PanelMetrics(layout: layout, preview: preview) }

    var grid: GridShape { metrics.grid(count: rows.count, screen: screenSize) }

    var panelSize: CGSize {
        metrics.panelSize(count: rows.count, maxVisibleRows: maxVisibleRows, screen: screenSize)
    }

    var items: [SwitcherItem] { rows.map(\.item) }

    var selectedItem: SwitcherItem? { rows.indices.contains(selected) ? rows[selected].item : nil }

    func set(_ items: [SwitcherItem], selected: Int) {
        let metrics = metrics
        rows = SwitcherRow.rows(for: items, fits: { metrics.titleFits($0) })
        self.selected = rows.isEmpty ? 0 : min(max(0, selected), rows.count - 1)
        revision += 1
    }

    func select(_ index: Int) {
        guard rows.indices.contains(index) else { return }
        selected = index
    }

    /// Next or previous item (Tab, Shift, ← and →).
    func move(by delta: Int) {
        selected = Selection.moved(selected, by: delta, count: rows.count)
    }

    /// ↑ and ↓: one item in the list, one row of tiles in the tiles layout.
    func moveRow(by delta: Int) {
        selected = Selection.movedByRow(selected, by: delta, count: rows.count, columns: grid.columns)
    }

    /// Removes rows; the selection stays at the same position, so the next row is selected.
    func remove(where shouldRemove: (SwitcherItem) -> Bool) {
        let removed = Set(rows.indices.filter { shouldRemove(rows[$0].item) })
        guard !removed.isEmpty else { return }
        let newSelected = Selection.afterRemoval(selected: selected, removed: removed, oldCount: rows.count)
        let kept = rows.indices.filter { !removed.contains($0) }.map { rows[$0].item }
        let metrics = metrics
        rows = SwitcherRow.rows(for: kept, fits: { metrics.titleFits($0) })
        selected = newSelected
        revision += 1
    }

    func setThumbnails(_ images: [ItemID: NSImage]) {
        thumbnails = images
    }

    func setThumbnail(_ image: NSImage, for id: ItemID) {
        thumbnails[id] = image
    }

    func clear() {
        rows = []
        selected = 0
        thumbnails = [:]
        revision += 1
    }
}
