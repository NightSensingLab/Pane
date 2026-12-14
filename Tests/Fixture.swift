import Cocoa

// Four temporary standard windows. No user application is ever a test target.
@main
class Fixture: NSObject, NSApplicationDelegate {
    var windows: [NSWindow] = []
    static func main() {
        let app = NSApplication.shared
        let fixture = Fixture()
        app.setActivationPolicy(.accessory)
        app.delegate = fixture
        withExtendedLifetime(fixture) { app.run() }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        let screen = NSScreen.screens[0].visibleFrame
        for i in (1...4).reversed() {
            let offset = CGFloat(i) * 35
            let rect = NSRect(x: screen.minX + 35 + offset, y: screen.minY + 50 + offset,
                              width: 340, height: 240)
            let window = NSWindow(contentRect: rect, styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "窗格 · 测试 \(i)"
            window.animationBehavior = .none
            windows.append(window)
            window.orderFrontRegardless()
        }
        windows.last?.makeKeyAndOrderFront(nil)
        DispatchQueue.main.asyncAfter(deadline:.now() + 0.2) {
            FileHandle.standardOutput.write(Data([1]))
        }
        DispatchQueue.main.asyncAfter(deadline:.now() + 20) { NSApp.terminate(nil) }
    }
}
