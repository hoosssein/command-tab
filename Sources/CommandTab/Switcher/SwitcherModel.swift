import AppKit
import Observation
import SwitcherCore

/// UI layer: one row as shown: the item plus its display title, subtitle and icon.
struct SwitcherRow: Identifiable {
    let id: ItemID
    let item: SwitcherItem
    let title: String
    let subtitle: String
    let icon: NSImage

    /// Builds the rows, with smart titles compared within each app (docs/kb/product-spec.md section 5).
    @MainActor
    static func rows(for items: [SwitcherItem]) -> [SwitcherRow] {
        let raw = items.map { $0.hasWindow && !$0.title.isEmpty ? $0.title : $0.appName }
        let titles = TitleShortener.displayTitles(raw, groups: items.map(\.pid), fits: { Theme.titleFits($0) })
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
}

/// UI layer: what the switcher panel shows. Observed by `SwitcherView`.
@MainActor
@Observable
final class SwitcherModel {
    private(set) var rows: [SwitcherRow] = []
    private(set) var selected = 0
    /// Changes every time the rows are replaced, so the view can scroll to the selection.
    private(set) var revision = 0
    var maxVisibleRows = 10

    var panelSize: CGSize {
        CGSize(width: Theme.panelWidth, height: Theme.panelHeight(rows: rows.count, maxRows: maxVisibleRows))
    }

    var items: [SwitcherItem] { rows.map(\.item) }

    var selectedItem: SwitcherItem? { rows.indices.contains(selected) ? rows[selected].item : nil }

    func set(_ items: [SwitcherItem], selected: Int) {
        rows = SwitcherRow.rows(for: items)
        self.selected = rows.isEmpty ? 0 : min(max(0, selected), rows.count - 1)
        revision += 1
    }

    func select(_ index: Int) {
        guard rows.indices.contains(index) else { return }
        selected = index
    }

    func move(by delta: Int) {
        selected = Selection.moved(selected, by: delta, count: rows.count)
    }

    /// Removes rows; the selection stays at the same position, so the next row is selected.
    func remove(where shouldRemove: (SwitcherItem) -> Bool) {
        let removed = Set(rows.indices.filter { shouldRemove(rows[$0].item) })
        guard !removed.isEmpty else { return }
        let newSelected = Selection.afterRemoval(selected: selected, removed: removed, oldCount: rows.count)
        let kept = rows.indices.filter { !removed.contains($0) }.map { rows[$0].item }
        rows = SwitcherRow.rows(for: kept)
        selected = newSelected
        revision += 1
    }

    func clear() {
        rows = []
        selected = 0
        revision += 1
    }
}
