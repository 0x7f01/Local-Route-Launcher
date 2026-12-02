import AppKit
import SwiftUI

@MainActor
final class FullScreenObserver: NSObject, NSWindowDelegate {
    var entered = false
    var exited = false
    func windowDidEnterFullScreen(_ notification: Notification) { entered = true }
    func windowDidExitFullScreen(_ notification: Notification) { exited = true }
}

@main
enum DockLifecycleTests {
    @MainActor
    static func main() async throws {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        let defaults = UserDefaults(suiteName: "local.route.ui-test")!
        defer { defaults.removePersistentDomain(forName: "local.route.ui-test"); app.appearance = nil }
        let store = LauncherStore(defaults: defaults, monitor: false, previewVersion: try String(contentsOfFile: "VERSION").trimmingCharacters(in: .whitespacesAndNewlines))
        delegate.store = store
        guard delegate.mainWindow == nil else { fatalError("The app must start without a pre-created window") }
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification, object: app))
        guard let main = delegate.mainWindow, main.isVisible, let host = main.contentView else {
            fatalError("Startup must create and show the main window")
        }
        guard main.styleMask.contains(.resizable), main.collectionBehavior.contains(.fullScreenPrimary),
              main.standardWindowButton(.zoomButton)?.isEnabled == true else { fatalError("Green button must support resizing and full screen") }
        store.theme = .dark
        guard app.appearance?.name == .darkAqua else { fatalError("Dark preference did not reach native windows") }
        store.theme = .light
        guard app.appearance?.name == .aqua else { fatalError("Light preference did not reach native windows") }
        store.theme = .system
        guard app.appearance == nil else { fatalError("System appearance remains overridden") }
        main.setContentSize(NSSize(width: 1024, height: 840))
        try await Task.sleep(nanoseconds: 500_000_000)
        guard app.activationPolicy() == .regular else { fatalError("Main window must show Dock icon") }

        host.layoutSubtreeIfNeeded()
        guard abs(host.frame.height - main.frame.height) < 1 else { fatalError("Content must extend behind the native title bar; do not stack title bars") }
        if let root = main.contentView?.superview, let bitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds) {
            root.cacheDisplay(in: root.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/native-window.png"))
        }
        for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            if let button = main.standardWindowButton(type) {
                let rect = button.convert(button.bounds, to: nil)
                guard abs(main.frame.height - rect.midY - 24) < 1 else { fatalError("Native controls must align to the 48-point header") }
            }
        }
        let originalFrame = main.frame
        main.zoom(nil)
        try await Task.sleep(nanoseconds: 350_000_000)
        guard main.frame != originalFrame else { fatalError("Zoom button action must change the window frame") }
        main.zoom(nil)
        try await Task.sleep(nanoseconds: 500_000_000)
        let fullScreenObserver = FullScreenObserver()
        main.delegate = fullScreenObserver
        main.toggleFullScreen(nil)
        for _ in 0..<100 {
            if fullScreenObserver.entered { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        guard fullScreenObserver.entered, main.styleMask.contains(.fullScreen) else { fatalError("Green button must enter full screen") }
        try await Task.sleep(nanoseconds: 1_000_000_000)
        main.toggleFullScreen(nil)
        for _ in 0..<100 {
            if fullScreenObserver.exited { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        guard fullScreenObserver.exited, !main.styleMask.contains(.fullScreen) else { fatalError("Full screen must be reversible") }
        try await Task.sleep(nanoseconds: 1_000_000_000)

        let panel = NSPanel(contentRect: NSRect(x: 100, y: 100, width: 150, height: 70),
                            styleMask: [.nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.orderFront(nil)
        panel.close()
        try await Task.sleep(nanoseconds: 200_000_000)
        guard app.activationPolicy() == .regular else { fatalError("Closing a secondary panel must not hide Dock icon") }

        main.close()
        try await Task.sleep(nanoseconds: 200_000_000)
        guard app.activationPolicy() == .accessory else { fatalError("Closing main window must hide Dock icon") }
        let shouldUseDefault = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false)
        try await Task.sleep(nanoseconds: 200_000_000)
        guard !shouldUseDefault, app.activationPolicy() == .regular, main.isVisible, delegate.mainWindow === main else {
            fatalError("Reopening must restore the existing window and Dock icon")
        }
        _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: true)
        guard app.windows.filter({ $0.title == main.title }).count == 1 else { fatalError("Reopening must not create duplicate windows") }
        main.close()
        try await Task.sleep(nanoseconds: 200_000_000)
        guard app.activationPolicy() == .accessory else { fatalError("Repeated close must remain supported") }
        print("PASS: appearance preferences; green-button zoom and full screen; main window close hides Dock; secondary panel close preserves Dock; reopen restores window and Dock; repeated close works")
    }
}
