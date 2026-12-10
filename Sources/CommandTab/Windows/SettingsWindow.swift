import AppKit
import Combine
import ServiceManagement
import SwiftUI
import SwitcherCore
import SwitcherKit

/// UI layer: the Settings window (docs/kb/configuration.md). Every change is saved at once.
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let store: ConfigStore
    /// Called with every changed config.
    var onChange: (AppConfig) -> Void = { _ in }
    /// Called with true while a shortcut is being recorded.
    var onRecording: (Bool) -> Void = { _ in }
    private(set) var config: AppConfig

    init(store: ConfigStore = ConfigStore()) {
        self.store = store
        config = store.load()
    }

    var isVisible: Bool { window?.isVisible == true }

    func show() {
        if window == nil {
            let view = SettingsView(initial: config,
                                    onChange: { [weak self] in self?.changed($0) },
                                    onRecording: { [weak self] in self?.onRecording($0) })
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 700),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "Command Tab Settings"
            window.isReleasedWhenClosed = false
            window.contentMinSize = NSSize(width: 520, height: 420)
            window.contentView = NSHostingView(rootView: view)
            window.setContentSize(NSSize(width: 600, height: 700))
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.orderOut(nil)
    }

    private func changed(_ new: AppConfig) {
        guard new != config else { return }
        config = new
        do {
            try store.save(new)
        } catch {
            Log.app.error("cannot save settings: \(error.localizedDescription, privacy: .public)")
        }
        onChange(new)
    }
}

/// UI layer: all settings on one page: shortcuts first, then general options.
struct SettingsView: View {
    @State private var config: AppConfig
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var permissionGranted = AccessibilityPermission.isGranted
    @State private var screenRecordingGranted = ScreenRecordingPermission.isGranted
    let onChange: (AppConfig) -> Void
    let onRecording: (Bool) -> Void

    init(initial: AppConfig, onChange: @escaping (AppConfig) -> Void, onRecording: @escaping (Bool) -> Void) {
        _config = State(initialValue: initial)
        self.onChange = onChange
        self.onRecording = onRecording
    }

    private struct Delay: Hashable {
        let label: String
        let ms: Int
    }

    private static let delays = [Delay(label: "Immediately", ms: 0), Delay(label: "0.1 s", ms: 100),
                                 Delay(label: "0.2 s", ms: 200), Delay(label: "0.3 s", ms: 300),
                                 Delay(label: "0.5 s", ms: 500)]

    var body: some View {
        Form {
            Section {
                ForEach($config.shortcuts) { $shortcut in
                    ShortcutEditor(shortcut: $shortcut,
                                   duplicateOf: config.duplicate(of: shortcut.id),
                                   canRemove: config.shortcuts.count > 1,
                                   onRemove: { remove(shortcut.id) },
                                   onRecording: onRecording)
                }
                Button {
                    config.shortcuts.append(.newShortcut())
                } label: {
                    Label("Add shortcut", systemImage: "plus")
                }
            } header: {
                Text("Shortcuts")
            } footer: {
                Text("While the list is open: Shift or ← goes back. → goes forward. ↑ and ↓ move up and down. W closes the window. Q quits the app. Esc closes the list. Release the held key to switch.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Layout", selection: $config.layout) {
                    Text("List").tag(PanelLayout.list)
                    Text("Large tiles, side by side").tag(PanelLayout.horizontal)
                }
                Picker("Picture", selection: $config.preview) {
                    Text("App icon").tag(PreviewStyle.appIcon)
                    Text("Window screenshot").tag(PreviewStyle.screenshot)
                }
                .onChange(of: config.preview) { _, new in
                    // The system asks for the permission the first time.
                    if new == .screenshot && !ScreenRecordingPermission.isGranted {
                        screenRecordingGranted = ScreenRecordingPermission.request()
                    }
                }
                if config.layout == .list {
                    Stepper(value: $config.maxVisibleRows, in: AppConfig.visibleRowsRange) {
                        Text("Rows visible: \(config.maxVisibleRows)")
                    }
                }
            } header: {
                Text("Look")
            } footer: {
                Text(lookHelp).foregroundStyle(.secondary)
            }

            Section("General") {
                Picker("Show the list after", selection: $config.showDelayMs) {
                    ForEach(Self.delays, id: \.self) { delay in
                        Text(delay.label).tag(delay.ms)
                    }
                    if !Self.delays.contains(where: { $0.ms == config.showDelayMs }) {
                        Text("\(config.showDelayMs) ms").tag(config.showDelayMs)
                    }
                }
                Toggle("Show icon in menu bar", isOn: $config.showMenuBarIcon)
                Toggle("Open at login", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { _, on in setOpenAtLogin(on) }
                if let loginError {
                    Text(loginError).foregroundStyle(.red).font(.callout)
                }
            }

            Section("Permission") {
                HStack {
                    Image(systemName: permissionGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(permissionGranted ? .green : .orange)
                    Text(permissionGranted ? "Accessibility permission is on." : "Accessibility permission is missing.")
                    Spacer()
                    Button("Open System Settings") {
                        AccessibilityPermission.request()
                        NSWorkspace.shared.open(AccessibilityPermission.settingsURL)
                    }
                }
                if config.preview == .screenshot {
                    HStack {
                        Image(systemName: screenRecordingGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(screenRecordingGranted ? .green : .orange)
                        Text(screenRecordingGranted
                             ? "Screen Recording permission is on."
                             : "Screen Recording permission is missing. App icons are shown instead of screenshots.")
                        Spacer()
                        Button("Open System Settings") {
                            ScreenRecordingPermission.request()
                            NSWorkspace.shared.open(ScreenRecordingPermission.settingsURL)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 520, minHeight: 420)
        .onChange(of: config) { _, new in onChange(new) }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            permissionGranted = AccessibilityPermission.isGranted
            screenRecordingGranted = ScreenRecordingPermission.isGranted
        }
    }

    private var lookHelp: String {
        var text = config.layout == .list
            ? "List: one row per window."
            : "Large tiles: side by side, like the macOS app switcher. More rows when they do not fit the screen."
        if config.preview == .screenshot {
            text += " Window screenshots need the Screen Recording permission. Minimized windows show the app icon."
        }
        return text
    }

    private func remove(_ id: String) {
        // Removing inside the ForEach that draws the row can crash SwiftUI; do it on the next turn.
        DispatchQueue.main.async {
            config.shortcuts.removeAll { $0.id == id }
        }
    }

    private func setOpenAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = "Could not change this: \(error.localizedDescription)"
        }
    }
}

/// UI layer: the settings of one shortcut.
struct ShortcutEditor: View {
    @Binding var shortcut: ShortcutConfig
    let duplicateOf: String?
    let canRemove: Bool
    let onRemove: () -> Void
    let onRecording: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Toggle("", isOn: $shortcut.enabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                TextField("Name", text: $shortcut.name)
                    .textFieldStyle(.plain)
                    .font(.headline)
                Spacer()
                Button(role: .destructive, action: onRemove) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .disabled(!canRemove)
                .help("Remove this shortcut")
            }
            HStack(spacing: 6) {
                Text("Hold")
                ModifierToggle(symbol: "⌃", name: "Control", flag: .control, modifiers: $shortcut.modifiers)
                ModifierToggle(symbol: "⌥", name: "Option", flag: .option, modifiers: $shortcut.modifiers)
                ModifierToggle(symbol: "⌘", name: "Command", flag: .command, modifiers: $shortcut.modifiers)
                Text("and press")
                KeyRecorder(shortcut: $shortcut, onRecording: onRecording)
            }
            Picker("Shows", selection: $shortcut.mode) {
                Text("All windows").tag(SwitcherMode.allWindows)
                Text("Windows of the current app").tag(SwitcherMode.appWindows)
            }
            if shortcut.mode == .allWindows {
                Toggle("Only open windows (skip apps that have no window)", isOn: $shortcut.onlyOpenWindows)
            }
            Toggle("Include minimized windows", isOn: $shortcut.includeMinimized)
            Toggle("Include hidden apps", isOn: $shortcut.includeHiddenApps)
            if let problem = shortcut.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.callout)
            } else if let duplicateOf, shortcut.enabled {
                Label("Same keys as “\(duplicateOf)”. This one does nothing.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.callout)
            }
        }
        .padding(.vertical, 4)
        .opacity(shortcut.enabled ? 1 : 0.6)
    }
}

/// UI layer: a toggle button for one held modifier key.
struct ModifierToggle: View {
    let symbol: String
    let name: String
    let flag: Modifiers
    @Binding var modifiers: Modifiers

    var body: some View {
        let on = modifiers.contains(flag)
        Button {
            if on { modifiers.remove(flag) } else { modifiers.insert(flag) }
        } label: {
            Text(symbol)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 22)
        }
        .buttonStyle(.bordered)
        .tint(on ? Color.accentColor : Color.secondary)
        .help(on ? "\(name) is held" : "Hold \(name)")
    }
}

/// UI layer: click, then press a key (optionally with ⌃ ⌥ ⌘) to set the shortcut's key.
struct KeyRecorder: View {
    @Binding var shortcut: ShortcutConfig
    let onRecording: (Bool) -> Void
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        Button {
            recording ? stop() : start()
        } label: {
            Text(recording ? "Press a key…" : shortcut.keyLabel)
                .font(.system(size: 13, weight: .medium))
                .frame(minWidth: 70)
        }
        .buttonStyle(.bordered)
        .help("Click, then press the key. Hold ⌃, ⌥ or ⌘ while pressing to set them too. Esc cancels.")
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        onRecording(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let code = event.keyCode
            let modifiers = KeyMapping.modifiers(event.modifierFlags).subtracting(.shift)
            if code == KeyCodes.escape && modifiers.isEmpty {
                stop()
                return nil
            }
            let normalized = KeyCodes.normalized(code)
            shortcut.keyCode = normalized
            shortcut.keyLabel = KeyMapping.label(code: normalized, characters: event.charactersIgnoringModifiers)
            if !modifiers.isEmpty { shortcut.modifiers = modifiers }
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording {
            recording = false
            onRecording(false)
        }
    }
}
