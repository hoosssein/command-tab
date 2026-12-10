import AppKit
import SwiftUI
import SwitcherCore

/// UI layer: the switcher panel content: a list or a grid of tiles (docs/kb/product-spec.md section 4).
struct SwitcherView: View {
    let model: SwitcherModel
    let onClick: (Int) -> Void

    var body: some View {
        let metrics = model.metrics
        let size = model.panelSize
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                Group {
                    if metrics.layout == .list {
                        list(metrics)
                    } else {
                        tiles(metrics)
                    }
                }
                .padding(Theme.outerPadding)
            }
            .scrollIndicators(.never)
            .onChange(of: model.selected) { _, _ in scrollToSelection(proxy) }
            .onChange(of: model.revision) { _, _ in scrollToSelection(proxy) }
            .onAppear { scrollToSelection(proxy) }
        }
        .frame(width: size.width, height: size.height)
        .modifier(GlassBackground(cornerRadius: Theme.panelCornerRadius))
    }

    private func list(_ metrics: PanelMetrics) -> some View {
        VStack(spacing: metrics.spacing) {
            ForEach(Array(model.rows.enumerated()), id: \.element.id) { index, row in
                SwitcherRowView(row: row, thumbnail: model.thumbnails[row.id], isSelected: index == model.selected,
                                metrics: metrics)
                    .id(row.id)
                    .contentShape(Rectangle())
                    .onTapGesture { onClick(index) }
            }
        }
    }

    /// Tiles fill the grid row by row from the top left, so ↑ and ↓ keep the column.
    private func tiles(_ metrics: PanelMetrics) -> some View {
        let count = model.rows.count
        let columns = max(model.grid.columns, 1)
        let gridRows = (count + columns - 1) / columns
        return VStack(alignment: .leading, spacing: metrics.spacing) {
            ForEach(0..<gridRows, id: \.self) { gridRow in
                HStack(spacing: metrics.spacing) {
                    ForEach(gridRow * columns ..< min((gridRow + 1) * columns, count), id: \.self) { index in
                        let row = model.rows[index]
                        SwitcherTileView(row: row, thumbnail: model.thumbnails[row.id],
                                         isSelected: index == model.selected, metrics: metrics)
                            .id(row.id)
                            .contentShape(Rectangle())
                            .onTapGesture { onClick(index) }
                    }
                }
            }
        }
    }

    private func scrollToSelection(_ proxy: ScrollViewProxy) {
        guard model.rows.indices.contains(model.selected) else { return }
        proxy.scrollTo(model.rows[model.selected].id)
    }
}

/// UI layer: one row of the list: picture, smart title, app name.
struct SwitcherRowView: View {
    let row: SwitcherRow
    let thumbnail: NSImage?
    let isSelected: Bool
    let metrics: PanelMetrics

    var body: some View {
        HStack(spacing: Theme.iconSpacing) {
            ItemPicture(row: row, thumbnail: thumbnail, metrics: metrics)
            VStack(alignment: .leading, spacing: 1) {
                Text(row.title)
                    .font(Theme.titleFont)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(row.subtitle)
                    .font(Theme.subtitleFont)
                    .lineLimit(1)
                    .opacity(isSelected ? 0.85 : 0.6)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .padding(.horizontal, Theme.rowPadding)
        .frame(height: metrics.itemSize.height)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: Theme.rowCornerRadius, style: .continuous)
                    .fill(Color.accentColor)
            }
        }
    }
}

/// UI layer: one tile: a large picture with the smart title under it, like the macOS app switcher.
struct SwitcherTileView: View {
    let row: SwitcherRow
    let thumbnail: NSImage?
    let isSelected: Bool
    let metrics: PanelMetrics

    var body: some View {
        VStack(spacing: Theme.tileTitleGap) {
            ItemPicture(row: row, thumbnail: thumbnail, metrics: metrics)
                .opacity(row.isFaint ? 0.6 : 1)
            Text(row.title)
                .font(Theme.tileTitleFont)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: metrics.itemSize.width - 2 * Theme.tilePadding, height: Theme.tileTitleHeight)
        }
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .padding(Theme.tilePadding)
        .frame(width: metrics.itemSize.width, height: metrics.itemSize.height)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: Theme.tileCornerRadius, style: .continuous)
                    .fill(Color.accentColor)
            }
        }
    }
}

/// UI layer: the picture of an item: the app icon, or the window screenshot with the app icon on its corner.
/// Without a screenshot (no permission, minimized, not taken yet) the app icon is shown in the same space.
struct ItemPicture: View {
    let row: SwitcherRow
    let thumbnail: NSImage?
    let metrics: PanelMetrics

    var body: some View {
        let size = metrics.pictureSize
        if metrics.preview == .screenshot, let thumbnail {
            Image(nsImage: thumbnail)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: metrics.layout == .list ? 4 : 8, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .frame(width: size.width, height: size.height)
                .overlay(alignment: .bottomTrailing) {
                    icon(metrics.badgeSize)
                        .offset(x: metrics.badgeSize * 0.15, y: metrics.badgeSize * 0.15)
                }
        } else if metrics.preview == .screenshot {
            icon(min(metrics.fallbackIconSize, size.height))
                .frame(width: size.width, height: size.height)
        } else {
            icon(size.height)
                .frame(width: size.width, height: size.height)
        }
    }

    private func icon(_ side: CGFloat) -> some View {
        Image(nsImage: row.icon)
            .resizable()
            .interpolation(.high)
            .frame(width: side, height: side)
    }
}

/// UI layer: Liquid Glass on macOS 26, the system blur on macOS 14 and 15 (docs/kb/product-spec.md section 6).
/// The `#if` keeps the build working with an SDK older than macOS 26.
struct GlassBackground: ViewModifier {
    let cornerRadius: CGFloat

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(VisualEffectBackground().clipShape(shape))
        }
        #else
        content.background(VisualEffectBackground().clipShape(shape))
        #endif
    }
}

/// UI layer: `NSVisualEffectView` behind the window, for macOS 14 and 15.
struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
