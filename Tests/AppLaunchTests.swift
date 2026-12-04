import AppKit
import ApplicationServices
import CoreGraphics

@main
enum AppLaunchTests {
    @MainActor
    static func main() async {
        do {
            try await testLaunch()
        } catch {
            fputs("FAIL: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    @MainActor
    private static func testLaunch() async throws {
        guard !NSScreen.screens.isEmpty, windowsOnScreen() != nil else {
            throw failure("The app launch test requires a logged-in macOS desktop with WindowServer access.")
        }
        guard CommandLine.arguments.count == 2 else { throw failure("Usage: app-launch-tests <app bundle>") }
        let url = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = ["-checkUpdatesAtStartup", "NO"]
        let app = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        defer { app.terminate() }
        try await expectWindows(1, for: app, step: "Cold launch")

        if AXIsProcessTrusted() {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &value) == .success,
                  let windows = value as? [AXUIElement], windows.count == 1,
                  AXUIElementCopyAttributeValue(windows[0], kAXCloseButtonAttribute as CFString, &value) == .success,
                  let button = value, CFGetTypeID(button) == AXUIElementGetTypeID(),
                  AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString) == .success else {
                throw failure("Could not close the app's main window via Accessibility.")
            }
            try await expectWindows(0, for: app, step: "Close")
            print("PASS: closing the main window leaves the launcher running")
        } else {
            print("SKIP: closing the bundled app by its native button requires Accessibility authorization")
        }

        let reopened = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        guard reopened.processIdentifier == app.processIdentifier else {
            reopened.terminate()
            throw failure("Reopening started a second process.")
        }
        try await expectWindows(1, for: reopened, step: "Reopen")
        print("PASS: the bundled application opens exactly one main window at launch and reopen")
    }

    private static func windowsOnScreen() -> [[String: Any]]? {
        CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
    }

    @MainActor
    private static func expectWindows(_ expected: Int, for app: NSRunningApplication, step: String) async throws {
        for _ in 0..<100 {
            guard !app.isTerminated else { throw failure("\(step): application exited.") }
            let windows = windowsOnScreen()?.filter { window in
                guard window[kCGWindowOwnerPID as String] as? Int32 == app.processIdentifier,
                      window[kCGWindowLayer as String] as? Int == 0,
                      let bounds = window[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
                return bounds["Width", default: 0] >= 865 && bounds["Height", default: 0] >= 600
            }
            if windows?.count == expected { return }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        throw failure("\(step): expected \(expected) visible main window(s).")
    }

    private static func failure(_ message: String) -> NSError {
        NSError(domain: "AppLaunchTests", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
