import Cocoa

@main
enum PanelTests {
    static func main() throws {
        guard AXIsProcessTrusted() else { print("SKIP: Accessibility permission required"); exit(77) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: CommandLine.arguments[1])
        guard FileManager.default.isExecutableFile(atPath: process.executableURL!.path) else {
            print("FAIL: menu bar app missing")
            exit(1)
        }
        try process.run()
        defer { if process.isRunning { process.terminate() } }
        let app = AXUIElementCreateApplication(process.processIdentifier)
        func get(_ element: AXUIElement,_ attr: String) -> CFTypeRef? {
            var value: CFTypeRef?
            AXUIElementCopyAttributeValue(element,attr as CFString,&value)
            return value
        }
        func buttons() -> [String:AXUIElement] {
            var buttons = [String:AXUIElement]()
            func visit(_ element: AXUIElement, depth:Int) {
                if depth > 15 { return }
                if get(element,"AXRole") as? String == "AXButton" {
                    let label = (get(element,"AXDescription") as? String) ?? (get(element,"AXTitle") as? String) ?? ""
                    buttons[label] = element
                }
                for child in (get(element,"AXChildren") as? [AXUIElement] ?? []) {
                    visit(child,depth:depth+1)
                }
            }
            visit(app,depth:0)
            return buttons
        }
        for _ in 0..<40 {
            if buttons()["一键排列"] != nil { break }
            Thread.sleep(forTimeInterval:0.1)
        }
        var failures = 0
        func check(_ ok: Bool, _ message: String) {
            print(ok ? "PASS" : "FAIL", message)
            if !ok { failures += 1 }
        }
        func visible(_ button: AXUIElement) -> Bool {
            guard let value = get(button, "AXPosition"), CFGetTypeID(value) == AXValueGetTypeID(),
                  let top = NSScreen.screens.first?.frame.maxY else { return false }
            var origin = CGPoint.zero
            guard AXValueGetValue(value as! AXValue, .cgPoint, &origin) else { return false }
            return NSScreen.screens.contains {
                desktopRect($0.visibleFrame,primaryTop:top).contains(origin)
            }
        }
        let one = buttons()
        check(!one.isEmpty && one.values.allSatisfy(visible), "every button is inside the usable screen")
        print("Single",one.keys.sorted())
        check(one["退出窗格"] != nil && one["当前窗口"] != nil && one["一键排列"] != nil,"header and mode controls")
        check(one.keys.filter { $0.hasPrefix("移到") }.count == 11, "all 11 positions are individually accessible")
        check((one["铺满"] != nil && one["撤销"] != nil) || one["开启辅助功能"] != nil, "actions or onboarding")
        if let mode = one["一键排列"] {
            AXUIElementPerformAction(mode, kAXPressAction as CFString)
            Thread.sleep(forTimeInterval:0.3)
            let multi = buttons()
            print("Batch",multi.keys.sorted())
            check(Layout.allCases.allSatisfy { multi[$0.rawValue] != nil }, "one button for each batch layout")
            check(multi.keys.allSatisfy { !$0.hasPrefix("移到") }, "single targets inactive in batch mode")
            if let single = multi["当前窗口"] {
                AXUIElementPerformAction(single,kAXPressAction as CFString)
                Thread.sleep(forTimeInterval:0.3)
                check(buttons().keys.filter { $0.hasPrefix("移到") }.count == 11,"toggle back")
            }
        }
        if let quit = buttons()["退出窗格"] {
            AXUIElementPerformAction(quit,kAXPressAction as CFString)
            Thread.sleep(forTimeInterval:0.4)
            check(!process.isRunning, "quit from panel")
        }
        if process.isRunning { process.terminate() }
        if failures > 0 { exit(1) }
    }
}
