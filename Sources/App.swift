import Cocoa
import SwiftUI
import ApplicationServices

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var status: NSStatusItem!
    private let popover = NSPopover()
    private let state = PanelState()
    private let engine = WindowEngine()
    private let queue = DispatchQueue(label: "local.chuangge.windows", qos: .userInitiated)
    private var lastApp: NSRunningApplication?
    private var target: NSRunningApplication?
    private var requestStarted = false

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let workspace = NSWorkspace.shared
        remember(workspace.frontmostApplication)
        workspace.notificationCenter.addObserver(self, selector:#selector(activated(_:)),
                                                  name:NSWorkspace.didActivateApplicationNotification, object:nil)
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = status.button {
            button.image = Self.menuIcon()
            button.toolTip = "窗格 · 窗口布局"
            button.setAccessibilityLabel("窗格")
            button.target = self
            button.action = #selector(toggle)
        }
        state.perform = { [weak self] in self?.run($0) }
        state.grant = { [weak self] in self?.askForAccess() }
        state.quit = { NSApp.terminate(nil) }
        popover.behavior = .transient
        popover.animates = false
        popover.contentViewController = NSHostingController(rootView:PanelView(state:state))
        DispatchQueue.main.asyncAfter(deadline:.now()+0.35) { [weak self] in self?.show() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    private static func menuIcon() -> NSImage {
        let image = NSImage(size:NSSize(width:20,height:18),flipped:false) { _ in
            NSColor.black.set()
            for rect in [NSRect(x:1.25,y:2.25,width:7.5,height:13.5),
                         NSRect(x:11.25,y:10.25,width:7.5,height:5.5),
                         NSRect(x:11.25,y:2.25,width:7.5,height:5.5)] {
                let path = NSBezierPath(roundedRect:rect, xRadius:1.5, yRadius:1.5)
                path.lineWidth = 1.5
                path.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private func remember(_ app: NSRunningApplication?) {
        guard let app, app.processIdentifier != getpid(), app.activationPolicy == .regular else { return }
        lastApp = app
    }

    @objc private func activated(_ note: Notification) {
        remember(note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
    }

    @objc private func toggle() {
        if popover.isShown { popover.performClose(nil) } else { show() }
    }

    private func show() {
        guard !popover.isShown, let button = status?.button else { return }
        remember(NSWorkspace.shared.frontmostApplication)
        target = lastApp?.isTerminated == false ? lastApp : nil
        state.target = target?.localizedName ?? ""
        state.icon = target?.icon
        state.trusted = AXIsProcessTrusted()
        state.notice = nil
        if let view = popover.contentViewController?.view {
            let size = view.fittingSize
            view.frame.size = size
            popover.contentSize = size
        }
        popover.show(relativeTo:button.bounds, of:button, preferredEdge:.minY)
    }

    private func askForAccess() {
        popover.performClose(nil)
        if AXIsProcessTrusted() {
            state.trusted = true
            show()
            return
        }
        if !requestStarted {
            requestStarted = true
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key:true] as CFDictionary)
        } else if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func run(_ command: WindowCommand) {
        guard !state.running else { return }
        state.trusted = AXIsProcessTrusted()
        guard state.trusted else { return }
        let screens = NSScreen.screens
        guard let top = screens.first?.frame.maxY else { return }
        let displays = screens.map {
            Display(bounds:desktopRect($0.frame,primaryTop:top),
                    usable:desktopRect($0.visibleFrame,primaryTop:top))
        }
        let pid = target?.processIdentifier ?? -1
        let candidates = Set(NSWorkspace.shared.runningApplications.compactMap { app -> pid_t? in
            guard app.activationPolicy == .regular, !app.isHidden, !app.isTerminated else { return nil }
            return app.processIdentifier
        })
        state.notice = nil
        state.running = true
        queue.async { [weak self, engine] in
            let message = engine.perform(command,focusPID:pid,displays:displays,allowedPIDs:candidates)
            let undoable = engine.canUndo
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.state.canUndo = undoable
                self.state.running = false
                self.state.notice = message
                if message == nil { self.popover.performClose(nil) }
            }
        }
    }
}
