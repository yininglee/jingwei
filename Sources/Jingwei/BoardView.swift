import SwiftUI
import AppKit

struct BoardView<MenuContent: View>: View {
    let data: WorkspaceData
    let selectedIDs: Set<UUID>
    let inspectorVisible: Bool
    let choosingFocus: Bool
    let today: Date
    @Binding var scrollToNode: UUID?
    @Binding var newNoteID: UUID?
    @Binding var newPoint: CGPoint
    let select: (UUID) -> Void
    let setSelection: (Set<UUID>) -> Void
    let move: (Set<UUID>, CGSize) -> Void
    let editNote: (UUID, String) -> Void
    let setNoteCollapsed: (UUID, Bool) -> Void
    let removeNote: (UUID) -> Void
    let openRecord: (Execution) -> Void
    let showMenu: (WorkspaceNode) -> MenuContent
    let cancelPicking: () -> Void
    let createFirst: () -> Void
    let clearExamples: (() -> Void)?

    @State private var scale: CGFloat = 1
    @State private var origin: CGPoint = .zero
    @State private var initialized = false
    @State private var selectedTool: Tool = .select
    @State private var spaceHeld = false
    @State private var backgroundDragPans: Bool?
    @State private var nodeDragTool: Tool?
    @GestureState private var backgroundDrag: DragGesture.Value?
    @GestureState private var nodeDrag: NodeDrag?
    @FocusState private var focusedNoteID: UUID?

    private enum Tool {
        case select, hand
    }

    private struct NodeDrag {
        let source: UUID
        let translation: CGSize
    }

    private var activeTool: Tool { spaceHeld ? .hand : selectedTool }
    private var toolForNodeDrag: Tool { nodeDragTool ?? activeTool }
    private var pansBackground: Bool { activeTool == .hand || choosingFocus }
    private var isEmpty: Bool { data.nodes.isEmpty && data.notes.isEmpty }

    private var movingIDs: Set<UUID> {
        guard toolForNodeDrag == .select, let nodeDrag else { return [] }
        return dragGroup(from: nodeDrag.source)
    }

    private var offset: CGPoint {
        let backgroundPan = backgroundDragPans == true ? backgroundDrag?.translation ?? .zero : .zero
        let handPan = toolForNodeDrag == .hand ? nodeDrag?.translation ?? .zero : .zero
        return CGPoint(x: origin.x + backgroundPan.width + handPan.width,
                       y: origin.y + backgroundPan.height + handPan.height)
    }

    var body: some View {
        GeometryReader { geo in
            let marquee = backgroundDragPans == false ? backgroundDrag.map { selectionRect(for: $0, in: geo.size) } : nil
            let highlightedIDs = marquee.map(nodes(in:)) ?? selectedIDs
            let focusIDs = Set(data.focus(on: today))
            let notesFrame = CanvasNotesLayout.frame(notes: data.notes, in: geo.size)
            let inspectorRight = geo.size.width - CanvasNotesLayout.inspectorTrailing(hasNotes: !data.notes.isEmpty)
            ZStack(alignment: .topLeading) {
                grid
                    .contentShape(Rectangle())
                    .gesture(backgroundGesture(in: geo.size))
                    .onTapGesture {
                        focusedNoteID = nil
                        if !choosingFocus && !spaceHeld { setSelection([]) }
                    }
                    .accessibilityHidden(true)
                connections(highlightedIDs)
                    .allowsHitTesting(false)
                ForEach(data.nodes) { node in
                    card(node, selected: highlightedIDs.contains(node.id), inFocus: focusIDs.contains(node.id))
                }
                if let marquee, !marquee.isEmpty {
                    Path(marquee)
                        .fill(Theme.blue.opacity(0.10))
                        .overlay { Path(marquee).stroke(Theme.blue, lineWidth: 1) }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .zIndex(3)
                }
                if isEmpty {
                    VStack(spacing: 12) {
                        KindBadge(icon: "scope", color: .blue, size: 42)
                        Text("画布上还没有目标或事件")
                            .font(.system(size: 15, weight: .semibold))
                        Button("创建第一个目标", action: createFirst)
                            .buttonStyle(ActionStyle(prominent: true))
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                BoardInputMonitor { event, location in
                    if inspectorVisible && location.x > inspectorRight - 286 && location.x < inspectorRight
                        && location.y > 88 && location.y < geo.size.height - 70 {
                        return false
                    }
                    if event.type == .magnify {
                        zoom(scale * (1 + event.magnification), around: location)
                    } else if event.modifierFlags.contains(.command) {
                        zoom(scale * exp(event.scrollingDeltaY * 0.012), around: location)
                    } else {
                        if !choosingFocus && notesFrame.contains(location) {
                            return false
                        }
                        origin.x += event.scrollingDeltaX
                        origin.y += event.scrollingDeltaY
                    }
                    return true
                } spaceChanged: { held in
                    spaceHeld = held
                }
                .allowsHitTesting(false)
            }
            .coordinateSpace(name: "board")
            .overlay(alignment: .topTrailing) { boardIndicator(selectedCount: highlightedIDs.count) }
            .overlay(alignment: .topTrailing) {
                if !data.notes.isEmpty {
                    fixedNotes(in: notesFrame.size)
                        .padding(.top, CanvasNotesLayout.top)
                        .padding(.trailing, CanvasNotesLayout.trailing)
                }
            }
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 10) {
                    toolbar(in: geo.size)
                    moreMenu(in: geo.size)
                }
                .padding(.leading, 24)
                .padding(.bottom, 21)
            }
            .overlay(alignment: .bottomTrailing) {
                if !data.nodes.isEmpty {
                    minimap(in: geo.size).padding(.trailing, 23).padding(.bottom, 21)
                }
            }
            .clipped()
            .onAppear {
                if !initialized {
                    fit(geo.size)
                    initialized = true
                }
                updateNewPoint(geo.size)
            }
            .onChange(of: origin) { updateNewPoint(geo.size) }
            .onChange(of: scale) { updateNewPoint(geo.size) }
            .onChange(of: geo.size) { updateNewPoint(geo.size) }
            .onChange(of: backgroundDrag == nil) { _, finished in
                if finished { backgroundDragPans = nil }
            }
            .onChange(of: nodeDrag == nil) { _, finished in
                if finished { nodeDragTool = nil }
            }
            .onChange(of: scrollToNode) { _, id in
                guard let node = data.node(id) else { return }
                focusedNoteID = nil
                reveal(node.canvasFrame, in: geo.size)
                scrollToNode = nil
            }
        }
        .background(Theme.paper)
    }

    private func backgroundGesture(in viewport: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("board"))
            .updating($backgroundDrag) { value, state, _ in state = value }
            .onChanged { _ in
                if backgroundDragPans == nil { backgroundDragPans = pansBackground }
            }
            .onEnded { value in
                if backgroundDragPans ?? pansBackground {
                    pan(by: value.translation)
                } else {
                    setSelection(nodes(in: selectionRect(for: value, in: viewport)))
                }
                backgroundDragPans = nil
            }
    }

    private func selectionRect(for drag: DragGesture.Value, in viewport: CGSize) -> CGRect {
        CGRect(origin: drag.startLocation, size: drag.translation)
            .standardized
            .intersection(CGRect(origin: .zero, size: viewport))
    }

    private func nodes(in screenRect: CGRect) -> Set<UUID> {
        guard !screenRect.isEmpty else { return [] }
        let canvasRect = CGRect(x: (screenRect.minX - origin.x) / scale, y: (screenRect.minY - origin.y) / scale,
                                width: screenRect.width / scale, height: screenRect.height / scale)
        return data.nodeIDs(intersecting: canvasRect)
    }

    private func pan(by translation: CGSize) {
        origin.x += translation.width
        origin.y += translation.height
    }

    private func dragGroup(from id: UUID) -> Set<UUID> {
        selectedIDs.contains(id) ? selectedIDs : [id]
    }

    private func boardIndicator(selectedCount: Int) -> some View {
        Group {
            if choosingFocus {
                HStack(spacing: 8) {
                    Image(systemName: "cursorarrow.click")
                    Text("在画布中点选一个事件")
                    IconButton(icon: "xmark", label: "取消选择", action: cancelPicking)
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.blue)
                .padding(.leading, 10)
                .padding(.trailing, 3)
                .frame(height: 32)
                .framedSurface(NodeColor.blue.tint, border: NodeColor.blue.border)
            } else if selectedCount > 0 && !inspectorVisible {
                Label("已选中 \(selectedCount) 个节点", systemImage: "rectangle.dashed")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.blue)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .framedSurface(NodeColor.blue.tint, border: NodeColor.blue.border)
            } else {
                HStack(spacing: 13) {
                    legend("目标", icon: "scope", color: Theme.blue)
                    legend("事件", icon: "square.stack", color: Theme.muted)
                    legend("自由事件", icon: "circle.dotted", color: NodeColor.amber.ink)
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 12)
                .frame(height: 32)
                .framedSurface(Theme.panel)
            }
        }
        .padding(.trailing, 25)
        .padding(.top, 22)
    }

    private func legend(_ title: String, icon: String, color: Color) -> some View {
        Label {
            Text(title).foregroundStyle(Theme.muted)
        } icon: {
            Image(systemName: icon).foregroundStyle(color)
        }
    }

    private var grid: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.paper))
            let step = max(12, 19 * scale)
            let x0 = ((offset.x.truncatingRemainder(dividingBy: step)) + step).truncatingRemainder(dividingBy: step)
            let y0 = ((offset.y.truncatingRemainder(dividingBy: step)) + step).truncatingRemainder(dividingBy: step)
            var dots = Path()
            for x in stride(from: x0, to: size.width, by: step) {
                for y in stride(from: y0, to: size.height, by: step) {
                    dots.addEllipse(in: CGRect(x: x, y: y, width: 1.35, height: 1.35))
                }
            }
            context.fill(dots, with: .color(Color(hex: 0xD6DCE5)))
        }
    }

    private func connections(_ highlightedIDs: Set<UUID>) -> some View {
        Canvas { context, _ in
            for child in data.nodes {
                guard let parent = data.node(child.parentID) else { continue }
                let parentPoint = screenPoint(parent)
                let childPoint = screenPoint(child)
                let parentFrame = parent.canvasFrame
                let start = CGPoint(x: parentPoint.x + parentFrame.width * scale, y: parentPoint.y + parentFrame.height * scale / 2)
                let end = CGPoint(x: childPoint.x, y: childPoint.y + child.canvasFrame.height * scale / 2)
                let handle = max(21, abs(end.x - start.x) * 0.48)
                let color = data.color(for: child)
                let focused = highlightedIDs.contains(child.id) || highlightedIDs.contains(parent.id)
                var edge = Path()
                edge.move(to: start)
                edge.addCurve(to: end, control1: CGPoint(x: start.x + handle, y: start.y),
                              control2: CGPoint(x: end.x - handle, y: end.y))
                context.stroke(edge, with: .color(focused ? color.ink.opacity(0.72) : color.border), lineWidth: focused ? 1.9 : 1.65)
                for port in [start, end] {
                    let circle = Path(ellipseIn: CGRect(x: port.x - 3.5, y: port.y - 3.5, width: 7, height: 7))
                    context.fill(circle, with: .color(Theme.white))
                    context.stroke(circle, with: .color(focused ? color.ink : color.border), lineWidth: 1.35)
                }
            }
        }
    }

    private func card(_ node: WorkspaceNode, selected: Bool, inFocus: Bool) -> some View {
        let color = data.color(for: node)
        let records = node.kind == .event ? data.records(for: node.id) : []
        let children = data.nodes.filter { $0.parentID == node.id }.count
        let at = screenPoint(node)
        return BoardCard(
            node: node, color: color, selected: selected, inFocus: inFocus, pinned: data.isFocusPinned(node.id), childCount: children,
            records: records, choose: { select(node.id) }, openRecord: openRecord, menu: { showMenu(node) }
        )
        .frame(width: node.canvasFrame.width, height: node.canvasFrame.height)
        .overlay {
            if choosingFocus && node.kind == .event && !inFocus {
                Button { select(node.id) } label: {
                    Rectangle().fill(.clear).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("加入今日三件事：\(node.name)")
            }
        }
        .opacity(choosingFocus && (node.kind == .goal || inFocus) ? 0.5 : 1)
        .allowsHitTesting(!choosingFocus || (node.kind == .event && !inFocus))
        .contextMenu { showMenu(node) }
        .gesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named("board"))
                .updating($nodeDrag) { value, state, _ in
                    guard !choosingFocus else { return }
                    state = NodeDrag(source: node.id, translation: value.translation)
                }
                .onChanged { _ in
                    if !choosingFocus && nodeDragTool == nil { nodeDragTool = activeTool }
                }
                .onEnded { value in
                    defer { nodeDragTool = nil }
                    guard !choosingFocus else { return }
                    if toolForNodeDrag == .hand {
                        pan(by: value.translation)
                    } else {
                        move(dragGroup(from: node.id), CGSize(width: value.translation.width / scale,
                                                              height: value.translation.height / scale))
                    }
                }
        )
        .scaleEffect(scale, anchor: .topLeading)
        .offset(x: at.x, y: at.y)
        .zIndex(nodeDrag?.source == node.id || movingIDs.contains(node.id) ? 2 : 1)
    }

    private func fixedNotes(in size: CGSize) -> some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: CanvasNotesLayout.spacing) {
                    ForEach(data.notes) { note in
                        CanvasNoteCard(
                            id: note.id,
                            text: Binding(get: { note.text }, set: { editNote(note.id, $0) }),
                            isCollapsed: note.isCollapsed,
                            focus: $focusedNoteID,
                            toggleCollapsed: { setNoteCollapsed(note.id, !note.isCollapsed) },
                            remove: { removeNote(note.id) }
                        )
                        .id(note.id)
                    }
                }
            }
            .frame(width: size.width, height: size.height)
            .onChange(of: newNoteID, initial: true) { _, id in
                guard let id else { return }
                scroll.scrollTo(id, anchor: .bottom)
                focusedNoteID = id
                newNoteID = nil
            }
        }
        .allowsHitTesting(!choosingFocus)
    }

    private func toolbar(in size: CGSize) -> some View {
        HStack(spacing: 3) {
            IconButton(icon: "cursorarrow", label: "选择节点，拖动空白处框选", active: activeTool == .select) {
                selectedTool = .select
            }
            IconButton(icon: "hand.raised", label: "手形工具，按住空格临时切换", active: activeTool == .hand) {
                selectedTool = .hand
            }
            Rectangle().fill(Theme.line).frame(width: 1, height: 16).padding(.horizontal, 4)
            IconButton(icon: "minus", label: "缩小") { zoom(scale / 1.18, around: center(size)) }
            Button { zoom(1, around: center(size)) } label: {
                Text("\(Int((scale * 100).rounded()))%")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .frame(width: 39, height: 27)
            }
            .buttonStyle(.plain)
            .help("实际大小")
            IconButton(icon: "plus", label: "放大") { zoom(scale * 1.18, around: center(size)) }
            Rectangle().fill(Theme.line).frame(width: 1, height: 16).padding(.horizontal, 4)
            IconButton(icon: "arrow.up.left.and.arrow.down.right", label: "适合窗口") { fit(size) }
        }
        .padding(5)
        .framedSurface(radius: 9)
        .shadow(color: Theme.ink.opacity(0.06), radius: 7, y: 3)
    }

    private func moreMenu(in size: CGSize) -> some View {
        Menu {
            Button("适合窗口") { fit(size) }
            if let clearExamples {
                Divider()
                Button("清除示例数据…", role: .destructive, action: clearExamples)
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .frame(width: 34, height: 37)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 34, height: 37)
        .framedSurface(radius: 9)
        .shadow(color: Theme.ink.opacity(0.06), radius: 7, y: 3)
        .help("更多")
        .accessibilityLabel("工作区选项")
    }

    private func minimap(in viewport: CGSize) -> some View {
        let bounds = nodeBounds().insetBy(dx: -35, dy: -32)
        let size = CGSize(width: 126, height: 83)
        let ratio = min(size.width / bounds.width, size.height / bounds.height)
        let shift = CGPoint(x: (size.width - bounds.width * ratio) / 2, y: (size.height - bounds.height * ratio) / 2)
        return Canvas { context, _ in
            for node in data.nodes {
                let frame = node.canvasFrame
                let rect = CGRect(x: (frame.minX - bounds.minX) * ratio + shift.x, y: (frame.minY - bounds.minY) * ratio + shift.y,
                                  width: frame.width * ratio, height: frame.height * ratio)
                context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(data.color(for: node).border))
            }
            let view = CGRect(x: (-origin.x / scale - bounds.minX) * ratio + shift.x,
                              y: (-origin.y / scale - bounds.minY) * ratio + shift.y,
                              width: viewport.width / scale * ratio, height: viewport.height / scale * ratio)
            let visible = view.intersection(CGRect(origin: CGPoint(x: 1, y: 1), size: CGSize(width: size.width - 2, height: size.height - 2)))
            if !visible.isNull, !visible.isEmpty {
                context.stroke(Path(roundedRect: visible, cornerRadius: 4), with: .color(Theme.blue.opacity(0.62)), lineWidth: 1)
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .onTapGesture { point in
            let x = (point.x - shift.x) / ratio + bounds.minX
            let y = (point.y - shift.y) / ratio + bounds.minY
            origin = CGPoint(x: viewport.width / 2 - x * scale, y: viewport.height / 2 - y * scale)
        }
        .padding(5)
        .framedSurface(radius: 9)
        .shadow(color: Theme.ink.opacity(0.06), radius: 7, y: 3)
        .accessibilityLabel("画布缩略图")
        .help("点击缩略图定位")
    }

    private func screenPoint(_ node: WorkspaceNode) -> CGPoint {
        let translation = movingIDs.contains(node.id) ? nodeDrag?.translation ?? .zero : .zero
        let offset = offset
        return CGPoint(x: node.x * scale + offset.x + translation.width,
                       y: node.y * scale + offset.y + translation.height)
    }

    private func nodeBounds() -> CGRect {
        data.nodes.reduce(CGRect.null) { $0.union($1.canvasFrame) }
    }

    private func center(_ size: CGSize) -> CGPoint {
        CGPoint(x: size.width / 2, y: size.height / 2)
    }

    private func fit(_ viewport: CGSize) {
        let bounds = nodeBounds()
        guard !bounds.isNull else {
            scale = 1
            origin = .zero
            return
        }
        scale = min(1, max(0.08, min((viewport.width - 80) / bounds.width, (viewport.height - 174) / bounds.height)))
        origin = CGPoint(x: (viewport.width - bounds.width * scale) / 2 - bounds.minX * scale,
                         y: 103 - bounds.minY * scale + max(0, (viewport.height - 730) * 0.14))
    }

    private func zoom(_ requested: CGFloat, around anchor: CGPoint) {
        let newScale = min(2.5, max(0.08, requested))
        let ratio = newScale / scale
        origin = CGPoint(x: anchor.x + (origin.x - anchor.x) * ratio, y: anchor.y + (origin.y - anchor.y) * ratio)
        scale = newScale
    }

    private func reveal(_ frame: CGRect, in viewport: CGSize) {
        let visibleFrame = CGRect(x: frame.minX * scale + origin.x, y: frame.minY * scale + origin.y,
                                  width: frame.width * scale, height: frame.height * scale)
        let reserve = CanvasNotesLayout.inspectorTrailing(hasNotes: !data.notes.isEmpty)
        let safeWidth = viewport.width - (inspectorVisible ? 286 + reserve : max(20, reserve))
        guard visibleFrame.minX < 18 || visibleFrame.minY < 82 || visibleFrame.maxX > safeWidth
            || visibleFrame.maxY > viewport.height - 66 else { return }
        origin = CGPoint(
            x: max(26, (safeWidth - visibleFrame.width) / 2) - frame.minX * scale,
            y: max(96, min(viewport.height * 0.37, viewport.height - 66 - visibleFrame.height)) - frame.minY * scale
        )
    }

    private func updateNewPoint(_ viewport: CGSize) {
        let point = CGPoint(x: (max(44, viewport.width * 0.23) - origin.x) / scale,
                            y: (max(104, viewport.height * 0.24) - origin.y) / scale)
        if point != newPoint { newPoint = point }
    }
}

private struct BoardCard<MenuContent: View>: View {
    let node: WorkspaceNode
    let color: NodeColor
    let selected: Bool
    let inFocus: Bool
    let pinned: Bool
    let childCount: Int
    let records: [Execution]
    let choose: () -> Void
    let openRecord: (Execution) -> Void
    @ViewBuilder let menu: () -> MenuContent
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                KindBadge(icon: node.parentID == nil && node.kind == .event ? "circle.dotted" : node.kind.icon,
                          color: color, size: node.kind == .goal ? 27 : 23)
                Text(node.name)
                    .font(.system(size: node.kind == .goal ? 15 : 13, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if inFocus {
                    Image(systemName: pinned ? "pin.fill" : "sun.max.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(color.ink)
                        .help(pinned ? "已固定到今日三件事" : "今日三件事")
                }
                Menu(content: menu) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 22, height: 23)
                        .contentShape(Rectangle())
                        .foregroundStyle(Theme.quiet)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("节点操作")
                .accessibilityLabel("\(node.name)的操作")
            }
            if node.kind == .goal {
                Text(node.detail.isEmpty ? "\(childCount) 个关联事件" : node.detail)
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .foregroundStyle(Theme.muted)
                Text("\(childCount) 个关联事件")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(color.ink)
                    .opacity(node.detail.isEmpty ? 0 : 1)
            } else {
                HStack(spacing: 4) {
                    ForEach(records.prefix(6)) { record in
                        Button { openRecord(record) } label: {
                            RecordMark(color: color, inherited: record.eventID != node.id)
                                .frame(width: 13, height: 15)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(formattedTimestamp(record.date))
                        .accessibilityLabel("执行记录 \(formattedTimestamp(record.date))")
                    }
                    if records.count > 6 {
                        Button("+\(records.count - 6)", action: choose)
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(color.ink)
                            .help("查看全部执行记录")
                    }
                    if records.isEmpty {
                        Text(node.parentID == nil ? "自由事件" : "暂无执行")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                    if !records.isEmpty {
                        Text("\(records.count) 次")
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(Theme.muted)
                    }
                }
                .frame(height: 15)
            }
        }
        .padding(.leading, 11)
        .padding(.trailing, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(node.kind == .goal ? color.tint : Theme.white, in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(selected ? color.ink : node.kind == .goal ? color.border : Theme.line, lineWidth: selected ? 1.6 : 1)
                .allowsHitTesting(false)
        }
        .shadow(color: Theme.ink.opacity(hover ? 0.12 : 0.055), radius: hover ? 7 : 4, y: 2)
        .contentShape(Rectangle())
        .onTapGesture(perform: choose)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityAction { choose() }
        .onHover { hover = $0 }
    }
}

struct RecordMark: View {
    let color: NodeColor
    let inherited: Bool

    var body: some View {
        Circle()
            .fill(inherited ? Color.clear : color.ink)
            .overlay { Circle().strokeBorder(color.ink, lineWidth: 1.15) }
            .frame(width: 7, height: 7)
            .accessibilityHidden(true)
    }
}

private struct BoardInputMonitor: NSViewRepresentable {
    let scroll: (NSEvent, CGPoint) -> Bool
    let spaceChanged: (Bool) -> Void

    func makeNSView(context: Context) -> ObserverView {
        ObserverView()
    }

    func updateNSView(_ view: ObserverView, context: Context) {
        view.scroll = scroll
        view.spaceChanged = spaceChanged
    }

    final class ObserverView: NSView {
        var scroll: ((NSEvent, CGPoint) -> Bool)?
        var spaceChanged: ((Bool) -> Void)?
        private var monitor: Any?
        private var spaceHeld = false
        private var consumesSpace = false
        private static let spaceKeyCode: UInt16 = 49

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
            setSpaceHeld(false)
            guard let window else { return }
            NotificationCenter.default.addObserver(self, selector: #selector(windowResignedKey),
                                                   name: NSWindow.didResignKeyNotification, object: window)
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .magnify, .keyDown, .keyUp]) { [weak self] event in
                guard let self, let window = self.window else { return event }
                if event.type == .keyDown || event.type == .keyUp {
                    return self.handleSpace(event, in: window)
                }
                guard event.window === window, window.attachedSheet == nil else { return event }
                let point = self.convert(event.locationInWindow, from: nil)
                guard self.bounds.contains(point) else { return event }
                let handled = self.scroll?(event, CGPoint(x: point.x, y: self.bounds.height - point.y))
                return handled == true ? nil : event
            }
        }

        private func handleSpace(_ event: NSEvent, in window: NSWindow) -> NSEvent? {
            guard event.keyCode == Self.spaceKeyCode else { return event }
            if event.type == .keyUp {
                let consumed = consumesSpace
                setSpaceHeld(false)
                return consumed ? nil : event
            }
            if spaceHeld { return consumesSpace ? nil : event }

            let modifiers: NSEvent.ModifierFlags = [.command, .control, .option, .shift]
            guard !event.isARepeat, window.isKeyWindow, window.attachedSheet == nil,
                  event.modifierFlags.intersection(modifiers).isEmpty,
                  (window.firstResponder as? NSTextView)?.isEditable != true else { return event }

            let pointer = convert(window.mouseLocationOutsideOfEventStream, from: nil)
            consumesSpace = bounds.contains(pointer)
            setSpaceHeld(true)
            return consumesSpace ? nil : event
        }

        @objc private func windowResignedKey(_ notification: Notification) {
            setSpaceHeld(false)
        }

        private func setSpaceHeld(_ held: Bool) {
            guard spaceHeld != held else { return }
            spaceHeld = held
            if !held { consumesSpace = false }
            spaceChanged?(held)
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
            NotificationCenter.default.removeObserver(self)
        }
    }
}
