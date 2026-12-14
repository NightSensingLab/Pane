import Cocoa

@main
enum WindowTests {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        guard AXIsProcessTrusted() else {
            print("SKIP: terminal needs Accessibility to test the fixture")
            exit(77)
        }
        let screens = NSScreen.screens
        let top = screens[0].frame.maxY
        let displays = screens.map { Display(bounds:desktopRect($0.frame,primaryTop:top),
                                             usable:desktopRect($0.visibleFrame,primaryTop:top)) }
        let target = displays[0].usable
        // AppKit may reserve a single point at the Dock boundary when resized via AX.
        // Require exact internal dividers and never allow the frame to cross the Dock.
        func matches(_ observed: CGRect, _ expected: CGRect) -> Bool {
            observed == expected || (observed.origin == expected.origin &&
              observed.width == expected.width && expected.maxY == target.maxY &&
              observed.height == expected.height - 1)
        }
        let fixture = Process()
        fixture.executableURL = URL(fileURLWithPath: CommandLine.arguments[1])
        let pipe = Pipe()
        fixture.standardOutput = pipe
        try fixture.run()
        defer { if fixture.isRunning { fixture.terminate() } }
        precondition(pipe.fileHandleForReading.readData(ofLength:1) == Data([1]))
        let pid = fixture.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        var focus: CFTypeRef?
        precondition(AXUIElementCopyAttributeValue(appElement, "AXFocusedWindow" as CFString, &focus) == .success)
        let window = focus as! AXUIElement
        func rectangles() -> [Int:CGRect] {
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],
                                                  kCGNullWindowID) as! [[String:Any]]
            var map = [Int:CGRect]()
            for item in list where item[kCGWindowOwnerPID as String] as? pid_t == pid &&
                item[kCGWindowLayer as String] as? Int == 0 {
                let id = item[kCGWindowNumber as String] as! Int
                map[id] = CGRect(dictionaryRepresentation:item[kCGWindowBounds as String] as! CFDictionary)
            }
            return map
        }
        let original = rectangles()
        precondition(original.count == 4)
        let engine = WindowEngine()
        func run(_ command: WindowCommand) -> Bool {
            let result = engine.perform(command, focusPID:pid, displays:displays, allowedPIDs:[pid])
            // Give the window server time to commit geometry changes before comparing its snapshot.
            Thread.sleep(forTimeInterval:0.105)
            return result == nil
        }
        var failures = 0
        func check(_ ok:Bool, _ message:String) {
            if !ok { failures += 1 }
            print(ok ? "PASS" : "FAIL", message)
        }
        check(!engine.canUndo && !run(.undo), "empty undo does nothing")
        for layout in Layout.allCases {
            let expected = layout.frames(in:target)
            for (index, frame) in expected.enumerated() {
                let placed = run(.place(layout,index))
                let current = rectangles()
                let touchesOne = original.filter { current[$0.key] != $0.value }.count == 1
                check(placed && touchesOne && current.values.contains(where: { matches($0, frame) }),
                      "single \(layout) #\(index+1)")
                check(run(.undo) && rectangles() == original && !engine.canUndo, "restore single")
            }
            let tiled = run(.tile(layout))
            let current = rectangles()
            check(tiled && expected.allSatisfy { rect in current.values.contains(where: { matches($0, rect) }) } &&
                  original.filter { current[$0.key] != $0.value }.count == layout.count,
                  "tile \(layout) on real windows")
            check(run(.undo) && rectangles() == original && !engine.canUndo, "restore batch by window ID")
        }
        check(run(.fill) && rectangles().values.contains(where: { matches($0, target) }), "fill")
        check(run(.undo) && rectangles() == original, "restore fill")
        check(!run(.place(.rows,5)) && rectangles() == original, "invalid slot blocked")
        precondition(AXUIElementSetAttributeValue(window,"AXMinimized" as CFString,kCFBooleanTrue) == .success)
        for _ in 0..<60 {
            if rectangles().count == 3 { break }
            Thread.sleep(forTimeInterval: 0.05)
        }
        let three = rectangles()
        check(three.count == 3 && !run(.tile(.quarters)) && rectangles() == three && !engine.canUndo,
              "not enough visible windows leaves all untouched")
        fixture.terminate()
        fixture.waitUntilExit()
        if failures > 0 { print("\(failures) failed"); exit(1) }
    }
}
