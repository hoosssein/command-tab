#if os(macOS)
import AppKit
import CoreGraphics
import ScreenCaptureKit

/// Data layer: the Screen Recording permission. Needed only for window screenshots.
public enum ScreenRecordingPermission {
    public static var isGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// Shows the system prompt the first time. Later calls only return the current state.
    @discardableResult
    public static func request() -> Bool { CGRequestScreenCaptureAccess() }

    public static let settingsURL =
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!
}

/// Data layer: window screenshots for the switcher (docs/kb/architecture.md, "Window screenshots").
/// Uses ScreenCaptureKit. The images are kept per window number, so the next session shows them at once.
@MainActor
public final class WindowCapture {
    private var cache: [UInt32: CGImage] = [:]
    private var task: Task<Void, Never>?

    public init() {}

    /// False for window ids that are not real window server ids (the fallback hash), which cannot be captured.
    public static func canCapture(_ window: UInt32) -> Bool { WindowEnumerator.isRealWindowNumber(window) }

    /// The last screenshot of the window, if there is one.
    public func image(for window: UInt32) -> CGImage? { cache[window] }

    /// Takes screenshots of `windows` in this order and calls `onImage` (main actor) for each one.
    /// A new call stops the previous one. Does nothing without the Screen Recording permission.
    public func capture(_ windows: [UInt32], maxPixelSize: CGSize,
                        onImage: @escaping @MainActor (UInt32, CGImage) -> Void) {
        task?.cancel()
        task = nil
        guard !windows.isEmpty, ScreenRecordingPermission.isGranted else { return }
        task = Task { [weak self] in
            let start = Date()
            let count = await WindowCapture.captureAll(windows, maxPixelSize: maxPixelSize) { number, image in
                self?.cache[number] = image
                onImage(number, image)
            }
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            KitLog.windows.debug("screenshots: \(count) of \(windows.count) windows in \(ms) ms")
        }
    }

    public func cancel() {
        task?.cancel()
        task = nil
    }

    /// Drops the screenshots of windows that are gone.
    public func keepOnly(_ windows: Set<UInt32>) {
        cache = cache.filter { windows.contains($0.key) }
    }

    /// Runs off the main actor. Returns how many screenshots were taken.
    nonisolated private static func captureAll(_ windows: [UInt32], maxPixelSize: CGSize,
                                               deliver: @escaping @MainActor (UInt32, CGImage) -> Void) async -> Int {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        } catch {
            KitLog.windows.error("cannot list windows for screenshots: \(error.localizedDescription, privacy: .public)")
            return 0
        }
        var byNumber: [UInt32: SCWindow] = [:]
        for window in content.windows { byNumber[window.windowID] = window }
        var count = 0
        for number in windows {
            if Task.isCancelled { break }
            guard let window = byNumber[number], window.frame.width >= 1, window.frame.height >= 1 else { continue }
            let config = SCStreamConfiguration()
            // Never larger than the window itself at 2x.
            let scale = min(maxPixelSize.width / window.frame.width, maxPixelSize.height / window.frame.height, 2)
            config.width = max(1, Int((window.frame.width * scale).rounded()))
            config.height = max(1, Int((window.frame.height * scale).rounded()))
            config.showsCursor = false
            config.capturesAudio = false
            config.ignoreShadowsSingleWindow = true
            let filter = SCContentFilter(desktopIndependentWindow: window)
            guard let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            else { continue }
            count += 1
            await deliver(number, image)
        }
        return count
    }
}
#endif
