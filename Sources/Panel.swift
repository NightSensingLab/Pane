import SwiftUI

final class PanelState: ObservableObject {
    @Published var batch = false
    @Published var trusted = false
    @Published var running = false
    @Published var canUndo = false
    @Published var notice: String?
    @Published var target = ""
    @Published var icon: NSImage?
    var perform: (WindowCommand) -> Void = { _ in }
    var grant: () -> Void = {}
    var quit: () -> Void = {}
}

private extension Layout {
    var arrows: [String] {
        switch self {
        case .halves: return ["arrow.left", "arrow.right"]
        case .rows: return ["arrow.up", "arrow.down"]
        case .thirds: return ["arrow.left", "scope", "arrow.right"]
        case .quarters: return ["arrow.up.left", "arrow.up.right", "arrow.down.left", "arrow.down.right"]
        }
    }
    var positions: [String] {
        switch self {
        case .halves: return ["左半屏","右半屏"]
        case .rows: return ["上半屏","下半屏"]
        case .thirds: return ["左栏","中栏","右栏"]
        case .quarters: return ["左上角","右上角","左下角","右下角"]
        }
    }
}

private let ink = Color(red: 0.12, green: 0.36, blue: 0.89)
private let lightInk = Color(red: 0.54, green: 0.74, blue: 1)

private struct LayoutView: View {
    let layout: Layout
    let batch: Bool
    let send: (WindowCommand) -> Void
    @State private var over: Int?
    @Environment(\.colorScheme) var scheme
    private var active: Color { scheme == .dark ? lightInk : ink }

    var body: some View {
        VStack(spacing: 7) {
            if batch {
                Button { send(.tile(layout)) } label: {
                    diagram.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(layout.rawValue)
                .onHover { over = $0 ? 0 : nil }
            } else {
                diagram
            }
            Text(layout.rawValue)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(over == nil ? Color.primary : active)
                .accessibilityHidden(true)
        }
        .onChange(of: batch) { _ in over = nil }
    }

    private var diagram: some View {
        VStack(spacing: 3) {
            ForEach(0..<layout.rowCount, id: \.self) { row in
                HStack(spacing: 3) {
                    ForEach(0..<layout.columns, id: \.self) { column in
                        let index = row * layout.columns + column
                        if batch {
                            tile(index, highlighted: over != nil)
                        } else {
                            Button { send(.place(layout,index)) } label: {
                                tile(index, highlighted: over == index)
                            }
                            .buttonStyle(.plain)
                            .onHover { entered in
                                if entered { over = index }
                                else if over == index { over = nil }
                            }
                            .accessibilityLabel("移到" + layout.positions[index])
                        }
                    }
                }
            }
        }
        .padding(4)
        .frame(height: 80)
        .background(Color.primary.opacity(scheme == .dark ? 0.07 : 0.045),
                    in: RoundedRectangle(cornerRadius: 12, style:.continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style:.continuous)
            .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1))
    }

    private func tile(_ index: Int, highlighted: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let tint = active.opacity(scheme == .dark ? 0.72 : 0.8)
        return ZStack {
            shape.fill(highlighted ? ink : active.opacity(scheme == .dark ? 0.15 : 0.105))
            shape.strokeBorder(highlighted ? ink : active.opacity(0.23), lineWidth: 1)
            if batch {
                Text("\(index+1)").font(.system(size: 14, weight: .semibold, design: .rounded))
            } else {
                Image(systemName: layout.arrows[index]).font(.system(size: 13, weight: .semibold))
            }
        }
        .foregroundColor(highlighted ? .white : tint)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.11), value: highlighted)
    }
}

private struct ToolButton: ButtonStyle {
    @Environment(\.isEnabled) var enabled
    @State private var inside = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(Color.primary.opacity(configuration.isPressed ? 0.14 : inside && enabled ? 0.10 : 0.055),
                        in: RoundedRectangle(cornerRadius: 9, style:.continuous))
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.42)
            .onHover { inside = $0 }
    }
}

struct PanelView: View {
    @ObservedObject var state: PanelState
    @Environment(\.colorScheme) var scheme
    @State private var overQuit = false

    var body: some View {
        VStack(spacing: 0) {
            header
            HStack(spacing: 0) {
                mode("当前窗口", symbol:"macwindow", batch:false)
                mode("一键排列", symbol:"rectangle.3.group", batch:true)
            }
            .padding(3)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 11, style:.continuous))
            .padding(.top, 14)
            HStack(spacing: 5) {
                if state.running { ProgressView().controlSize(.small) }
                Text(state.running ? "正在调整窗口…" :
                        (state.notice ?? (state.batch ? "点击布局，按编号排列最前面的几个窗口" : "点击下方区域，移动当前窗口")))
                    .font(.system(size: 12))
                    .foregroundStyle(state.notice == nil ? Color.secondary : (scheme == .dark ? Color.yellow : Color(red:0.66, green:0.31, blue:0.04)))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal:false, vertical:true)
            }.frame(height: 42)
            VStack(spacing: 15) {
                HStack(spacing: 16) {
                    layout(.halves)
                    layout(.rows)
                }
                HStack(spacing: 16) {
                    layout(.thirds)
                    layout(.quarters)
                }
            }
            .disabled(state.running)
            Divider().padding(.vertical, 14)
            if state.trusted {
                HStack(spacing: 10) {
                    Button { state.perform(.fill) } label: {
                        Label("铺满", systemImage:"arrow.up.left.and.arrow.down.right")
                    }.accessibilityLabel("铺满").help("将当前窗口铺满可用屏幕")
                    Button { state.perform(.undo) } label: {
                        Label("撤销", systemImage:"arrow.uturn.backward")
                    }.accessibilityLabel("撤销").disabled(!state.canUndo).help("恢复上一次调整前的位置和大小")
                }
                .disabled(state.running)
                .buttonStyle(ToolButton())
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "lock.open").foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("需要辅助功能权限").font(.system(size: 12, weight:.medium))
                        Text("允许“窗格”移动和缩放窗口").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Button("去设置", action: state.grant)
                        .controlSize(.large).buttonStyle(.borderedProminent).tint(ink)
                        .accessibilityLabel("开启辅助功能")
                }.frame(height: 32)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 17)
        .frame(width: 358)
    }

    private func layout(_ item: Layout) -> some View {
        LayoutView(layout:item, batch: state.batch) { command in
            if state.trusted { state.perform(command) }
            else { state.grant() }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 33, height: 33).padding(-3).accessibilityHidden(true)
            Text("窗格").font(.system(size: 18, weight:.semibold))
            Spacer(minLength: 12)
            if !state.target.isEmpty {
                HStack(spacing: 5) {
                    if let icon = state.icon {
                        Image(nsImage: icon).resizable().frame(width: 17,height: 17)
                            .accessibilityHidden(true)
                    }
                    Text(state.target).font(.system(size: 12)).lineLimit(1).foregroundStyle(.secondary)
                }
                Divider().frame(height: 14).padding(.horizontal, 3)
            }
            Button(action: state.quit) {
                Image(systemName:"power").font(.system(size: 14,weight:.medium))
                    .foregroundStyle(overQuit ? Color.red : Color.secondary)
                    .frame(width: 24,height: 24).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityLabel("退出窗格").help("退出窗格").onHover { overQuit = $0 }
        }
    }

    private func mode(_ name:String, symbol:String, batch:Bool) -> some View {
        let selected = state.batch == batch
        return Button {
            state.notice = nil
            state.batch = batch
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 13, weight:.medium))
                Text(name).font(.system(size: 13, weight: selected ? .semibold : .medium))
            }
            .foregroundStyle(selected ? Color.primary : Color.secondary)
            .frame(maxWidth:.infinity, minHeight: 29)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 8, style:.continuous)
                        .fill(scheme == .dark ? Color.white.opacity(0.15) : .white)
                        .shadow(color: .black.opacity(0.09),radius: 1.5,y: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
