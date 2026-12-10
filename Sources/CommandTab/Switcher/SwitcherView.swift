import AppKit
import SwiftUI

/// UI layer: the switcher list (docs/kb/product-spec.md section 4).
struct SwitcherView: View {
    let model: SwitcherModel
    let onClick: (Int) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(spacing: Theme.rowSpacing) {
                    ForEach(Array(model.rows.enumerated()), id: \.element.id) { index, row in
                        SwitcherRowView(row: row, isSelected: index == model.selected)
                            .id(row.id)
                            .contentShape(Rectangle())
                            .onTapGesture { onClick(index) }
                    }
                }
                .padding(Theme.outerPadding)
            }
            .scrollIndicators(.never)
            .onChange(of: model.selected) { _, _ in scrollToSelection(proxy) }
            .onChange(of: model.revision) { _, _ in scrollToSelection(proxy) }
            .onAppear { scrollToSelection(proxy) }
        }
        .frame(width: Theme.panelWidth, height: model.panelSize.height)
        .modifier(GlassBackground(cornerRadius: Theme.panelCornerRadius))
    }

    private func scrollToSelection(_ proxy: ScrollViewProxy) {
        guard model.rows.indices.contains(model.selected) else { return }
        proxy.scrollTo(model.rows[model.selected].id)
    }
}

/// UI layer: one row: icon, smart title, app name.
struct SwitcherRowView: View {
    let row: SwitcherRow
    let isSelected: Bool

    var body: some View {
        HStack(spacing: Theme.iconSpacing) {
            Image(nsImage: row.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: Theme.iconSize, height: Theme.iconSize)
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
        .frame(height: Theme.rowHeight)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: Theme.rowCornerRadius, style: .continuous)
                    .fill(Color.accentColor)
            }
        }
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
