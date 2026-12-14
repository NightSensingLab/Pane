import Cocoa
import ApplicationServices

struct Display {
    let bounds: CGRect
    let usable: CGRect
}

enum WindowCommand {
    case place(Layout, Int), tile(Layout), fill, undo
}

private func read(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var result: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, key as CFString, &result) == .success else { return nil }
    return result
}

private func canSet(_ element: AXUIElement, _ key: String) -> Bool {
    var value: DarwinBoolean = false
    return AXUIElementIsAttributeSettable(element, key as CFString, &value) == .success && value.boolValue
}

private func near(_ a: CGRect, _ b: CGRect) -> Bool {
    abs(a.minX - b.minX) < 2 && abs(a.minY - b.minY) < 2 &&
    abs(a.width - b.width) < 2 && abs(a.height - b.height) < 2
}

private struct Window {
    let element: AXUIElement
    let frame: CGRect

    init?(_ element: AXUIElement) {
        AXUIElementSetMessagingTimeout(element, 0.35)
        guard read(element, kAXRoleAttribute) as? String == kAXWindowRole,
              let subrole = read(element, kAXSubroleAttribute) as? String,
              subrole == kAXStandardWindowSubrole || subrole == kAXUnknownSubrole,
              read(element, kAXMinimizedAttribute) as? Bool != true,
              read(element, "AXFullScreen") as? Bool != true,
              canSet(element, kAXPositionAttribute), canSet(element, kAXSizeAttribute),
              let frame = Self.bounds(of: element), frame.width > 0, frame.height > 0 else { return nil }
        self.element = element
        self.frame = frame
    }

    static func bounds(of element: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let p = read(element, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
              let s = read(element, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID(),
              AXValueGetValue(p as! AXValue, .cgPoint, &origin),
              AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    func move(to target: CGRect) -> Bool {
        if frame == target { return true }
        var size = target.size
        var point = target.origin
        guard let sizeValue = AXValueCreate(.cgSize, &size),
              let position = AXValueCreate(.cgPoint, &point) else { return false }
        // Shrink before moving. Repeat the size request for apps that constrain
        // a resize at the edge of the screen before accepting a new position.
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, sizeValue)
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, position)
        if Self.bounds(of: element) == target { return true }
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, sizeValue)
        guard let result = Self.bounds(of: element) else { return false }
        return near(result, target)
    }
}

// Only use this object from its owning serial queue. No titles or screenshots are needed.
final class WindowEngine {
    private var history: [[Window]] = []
    var canUndo: Bool { !history.isEmpty }

    private func application(_ pid: pid_t) -> AXUIElement {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, 0.4)
        return element
    }

    private func focused(_ pid: pid_t) -> Window? {
        let app = application(pid)
        guard let element = read(app, kAXFocusedWindowAttribute) ?? read(app, kAXMainWindowAttribute),
              CFGetTypeID(element) == AXUIElementGetTypeID() else { return nil }
        return Window(element as! AXUIElement)
    }

    // Match on-screen Quartz entries to AX windows of the same app, in front-to-back
    // order. The focused window is always first, even if a panel was above it.
    private func others(after first: Window, on index: Int, screens: [CGRect],
                        allowed: Set<pid_t>, count: Int) -> [Window] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                              kCGNullWindowID) as? [[String:Any]] ?? []
        var cache: [pid_t:[Window]] = [:]
        var result = [Window]()
        for item in list {
            guard item[kCGWindowLayer as String] as? Int == 0,
                  let pid = item[kCGWindowOwnerPID as String] as? pid_t, allowed.contains(pid),
                  (item[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let dict = item[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: dict),
                  displayIndex(for: rect, in: screens) == index else { continue }

            if cache[pid] == nil {
                let windows = read(application(pid), kAXWindowsAttribute) as? [AXUIElement] ?? []
                cache[pid] = windows.compactMap(Window.init)
            }
            guard let match = cache[pid]?.firstIndex(where: { near($0.frame, rect) }),
                  let window = cache[pid]?.remove(at: match),
                  !CFEqual(first.element, window.element) else { continue }
            result.append(window)
            if result.count == count { break }
        }
        return result
    }

    // Returns a user-visible diagnostic only if the operation was incomplete.
    func perform(_ command: WindowCommand, focusPID: pid_t, displays: [Display],
                 allowedPIDs: Set<pid_t>) -> String? {
        guard AXIsProcessTrusted() else { return "请先在系统设置中允许“窗格”使用辅助功能。" }
        if case .undo = command {
            guard let old = history.popLast() else { return "还没有可以撤销的操作。" }
            var complete = true
            for saved in old {
                if Window(saved.element)?.move(to: saved.frame) != true { complete = false }
            }
            return complete ? nil : "部分窗口已关闭或无法还原。"
        }
        guard allowedPIDs.contains(focusPID), let first = focused(focusPID) else {
            return "请先选中一个可调整大小的普通窗口，并退出全屏。"
        }
        let screens = displays.map(\.bounds)
        guard let index = displayIndex(for:first.frame, in:screens) else { return "找不到窗口所在的屏幕。" }
        let area = displays[index].usable
        var windows = [first]
        let frames: [CGRect]
        switch command {
        case let .place(layout, slot):
            let options = layout.frames(in: area)
            guard options.indices.contains(slot) else { return "所选区域不可用。" }
            frames = [options[slot]]
        case .fill: frames = [area]
        case .tile(let layout):
            frames = layout.frames(in: area)
            windows += others(after:first, on:index, screens:screens, allowed:allowedPIDs, count:frames.count-1)
            guard frames.count == windows.count else {
                return "当前屏幕还缺 \(frames.count - windows.count) 个可排列的窗口，请先打开或取消最小化。"
            }
        case .undo: return nil
        }
        var saved = [Window]()
        var exact = true
        for (window, target) in zip(windows, frames) where window.frame != target {
            if !window.move(to: target) { exact = false }
            saved.append(window)
        }
        if !saved.isEmpty {
            history.append(saved)
            if history.count > 10 { history.removeFirst() }
        }
        if windows.count > 1 {
            for window in windows.reversed() {
                AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
            }
        }
        return exact ? nil : "应用限制了窗口大小，部分位置可能有偏差。可点“撤销”还原。"
    }
}
