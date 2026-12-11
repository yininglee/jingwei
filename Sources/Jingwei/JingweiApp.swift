import SwiftUI
import AppKit

@main
struct JingweiApp: App {
    @StateObject private var store = WorkspaceStore()

    var body: some Scene {
        Window("经纬", id: "workspace") {
            WorkspaceView(store: store)
                .frame(minWidth: 940, minHeight: 680)
                .preferredColorScheme(.light)
        }
        .defaultSize(width: 1240, height: 838)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

enum WorkspaceSheet: Identifiable {
    case node(WorkspaceNode, isNew: Bool)
    case execution(Execution, editing: Bool)
    case attach(UUID)

    var id: UUID {
        switch self {
        case .node(let node, _): node.id
        case .execution(let record, _): record.id
        case .attach(let id): id
        }
    }
}

struct WorkspaceView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var store: WorkspaceStore
    @State private var selectedIDs: Set<UUID> = []
    @State private var inspectedID: UUID?
    @State private var choosingFocus = false
    @State private var sheet: WorkspaceSheet?
    @State private var deletingID: UUID?
    @State private var confirmingDeletion = false
    @State private var clearingExamples = false
    @State private var today = Date()
    @State private var scrollToNode: UUID?
    @State private var newNoteID: UUID?
    @State private var createExpanded = false
    @State private var newPoint = CGPoint(x: 66, y: 114)

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                board
                Rectangle().fill(Theme.line).frame(width: 1)
                DailySidebar(
                    data: store.data,
                    today: today,
                    choosingFocus: $choosingFocus,
                    openNode: reveal,
                    record: newExecution,
                    openRecord: { sheet = .execution($0, editing: false) },
                    toggleFocusPin: toggleFocusPin,
                    removeFocus: removeFocus
                )
                .frame(width: geo.size.width < 1100 ? 310 : 346)
            }
        }
        .foregroundStyle(Theme.ink)
        .background(Theme.panel)
        .tint(Theme.blue)
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { today = $0 }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in today = Date() }
        .onChange(of: dayKey(today)) { choosingFocus = false }
        .onExitCommand {
            createExpanded = false
            choosingFocus = false
            setSelection([])
        }
        .sheet(item: $sheet, content: sheetContent)
        .confirmationDialog("删除\(store.data.node(deletingID)?.kind.title ?? "节点")？", isPresented: $confirmingDeletion, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                guard let id = deletingID else { return }
                store.change { $0.removeNodes([id]) }
                selectedIDs.remove(id)
                if inspectedID == id { inspectedID = nil }
                deletingID = nil
            }
        } message: {
            Text("此节点的执行记录将一并删除。其直接下级会成为自由事件。")
        }
        .confirmationDialog("清除示例数据？", isPresented: $clearingExamples, titleVisibility: .visible) {
            Button("清除示例", role: .destructive) {
                store.change { $0.removeExamples() }
                selectedIDs.formIntersection(store.data.nodes.map(\.id))
                if let inspectedID, !selectedIDs.contains(inspectedID) {
                    self.inspectedID = nil
                }
            }
        } message: {
            Text("示例节点和示例执行记录将被移除。")
        }
    }

    private var boardActions: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: createExpanded ? 4 : 0) {
                Button { createExpanded = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.blue)
                        .rotationEffect(.degrees(createExpanded ? 45 : 0))
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: createExpanded)
                        .frame(width: 40, height: 40)
                        .background(Theme.white, in: Circle())
                        .overlay { Circle().strokeBorder(Theme.line).allowsHitTesting(false) }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("新建")
                .accessibilityHint("展开新建目标、事件和便签")

                VStack(alignment: .leading, spacing: 4) {
                    Button { create(.goal) } label: {
                        Label("新建目标", systemImage: "scope")
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(width: 80, alignment: .leading)
                    }
                    .buttonStyle(ActionStyle())
                    .keyboardShortcut("g", modifiers: [.command, .shift])
                    Button { create(.event) } label: {
                        Label("新建事件", systemImage: NodeKind.event.icon)
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(width: 80, alignment: .leading)
                    }
                    .buttonStyle(ActionStyle())
                    .keyboardShortcut("n", modifiers: .command)
                    Button(action: createNote) {
                        Label("新建便签", systemImage: "note.text")
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(width: 80, alignment: .leading)
                    }
                    .buttonStyle(ActionStyle())
                }
                .fixedSize()
                .frame(width: createExpanded ? nil : 0, height: createExpanded ? nil : 0, alignment: .topLeading)
                .clipped()
                .allowsHitTesting(createExpanded)
                .accessibilityHidden(!createExpanded)
            }
            .contentShape(Rectangle())
            .onHover { createExpanded = $0 }
            .shadow(color: Theme.ink.opacity(0.08), radius: 7, y: 3)
            if let issue = store.issue {
                Label(issue, systemImage: "exclamationmark.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.red)
                    .padding(6)
                    .framedSurface(Theme.panel)
            }
        }
    }

    private var board: some View {
        let inspectedNode = choosingFocus ? nil : store.data.node(inspectedID)
        return BoardView(
            data: store.data,
            selectedIDs: selectedIDs,
            inspectorVisible: inspectedNode != nil,
            choosingFocus: choosingFocus,
            today: today,
            scrollToNode: $scrollToNode,
            newNoteID: $newNoteID,
            newPoint: $newPoint,
            select: select,
            setSelection: setSelection,
            move: store.moveNodes,
            editNote: store.editNote,
            setNoteCollapsed: store.setNoteCollapsed,
            removeNote: { id in store.change { $0.notes.removeAll { $0.id == id } } },
            openRecord: { sheet = .execution($0, editing: false) },
            showMenu: nodeActions,
            cancelPicking: { choosingFocus = false },
            createFirst: { create(.goal) },
            clearExamples: hasExamples ? { clearingExamples = true } : nil
        )
        .overlay(alignment: .topLeading) {
            boardActions
                .padding(.top, 22)
                .padding(.leading, 25)
        }
        .overlay(alignment: .topTrailing) {
            if let node = inspectedNode {
                NodeInspector(
                    node: node,
                    data: store.data,
                    today: today,
                    close: { setSelection([]) },
                    edit: { sheet = .node(node, isNew: false) },
                    record: { newExecution(node.id) },
                    addFocus: { addFocus(node.id) },
                    createChild: { create(.event, parentID: node.id) },
                    attach: { sheet = .attach(node.id) },
                    detach: { store.detachEvent(node.id) },
                    select: reveal,
                    openRecord: { sheet = .execution($0, editing: false) }
                )
                .padding(.top, 88)
                .padding(.trailing, CanvasNotesLayout.inspectorTrailing(hasNotes: !store.data.notes.isEmpty))
                .padding(.bottom, 70)
            }
        }
    }

    private var hasExamples: Bool {
        store.data.nodes.contains(where: \.isExample) || store.data.executions.contains(where: \.isExample)
    }

    @ViewBuilder
    private func nodeActions(_ node: WorkspaceNode) -> some View {
        Button("查看详情") { reveal(node.id) }
        Button("编辑\(node.kind.title)…") { sheet = .node(node, isNew: false) }
        Divider()
        if node.kind == .event {
            let focus = store.data.focus(on: today)
            let isPinned = store.data.isFocusPinned(node.id)
            let isInFocus = focus.contains(node.id)
            Button("记录执行…") { newExecution(node.id) }
            if isInFocus {
                Button(isPinned ? "取消固定并移出" : "移出今日三件事") { removeFocus(node.id) }
            } else {
                Button("加入今日三件事") { addFocus(node.id) }
                    .disabled(focus.count >= WorkspaceData.focusLimit)
            }
            Button(isPinned ? "取消固定" : "固定到今日三件事") { toggleFocusPin(node.id) }
                .disabled(!isInFocus && focus.count >= WorkspaceData.focusLimit)
        }
        Button(node.kind == .goal ? "新建关联事件…" : "新建子事件…") { create(.event, parentID: node.id) }
        Button(node.kind == .goal ? "绑定已有事件…" : "绑定已有子事件…") { sheet = .attach(node.id) }
        if node.kind == .event && node.parentID != nil {
            Button("解除绑定") { store.detachEvent(node.id) }
        }
        Divider()
        Button("删除\(node.kind.title)…", role: .destructive) {
            deletingID = node.id
            confirmingDeletion = true
        }
    }

    @ViewBuilder
    private func sheetContent(_ route: WorkspaceSheet) -> some View {
        switch route {
        case .node(let node, let isNew):
            NodeEditor(node: node, isNew: isNew, data: store.data) {
                store.saveNode($0)
                if isNew {
                    setSelection([])
                    scrollToNode = $0.id
                }
            }
        case .execution(let execution, let editing):
            if let node = store.data.node(execution.eventID) {
                ExecutionEditor(
                    record: execution,
                    eventName: node.name,
                    editing: editing,
                    isNew: !store.data.executions.contains { $0.id == execution.id },
                    save: store.saveExecution,
                    delete: { store.change { $0.executions.removeAll { $0.id == execution.id } } }
                )
            }
        case .attach(let parentID):
            if let parent = store.data.node(parentID) {
                AttachEditor(parent: parent, data: store.data) { node in
                    var updated = node
                    updated.parentID = parentID
                    store.saveNode(updated)
                }
            }
        }
    }

    private func select(_ id: UUID) {
        if choosingFocus {
            if store.data.node(id)?.kind == .event { addFocus(id) }
        } else {
            reveal(id)
        }
    }

    private func setSelection(_ ids: Set<UUID>) {
        selectedIDs = ids
        inspectedID = nil
    }

    private func reveal(_ id: UUID) {
        choosingFocus = false
        selectedIDs = [id]
        inspectedID = id
        scrollToNode = id
    }

    private func addFocus(_ id: UUID) {
        store.change { _ = $0.setFocus(id, on: today) }
        choosingFocus = false
    }

    private func toggleFocusPin(_ id: UUID) {
        store.change { data in
            _ = data.setFocusPinned(!data.isFocusPinned(id), for: id, on: today)
        }
        choosingFocus = false
    }

    private func removeFocus(_ id: UUID) {
        store.change { $0.removeFocus(id, on: today) }
    }

    private func createNote() {
        createExpanded = false
        choosingFocus = false
        setSelection([])

        let note = CanvasNote()
        store.change { $0.notes.append(note) }
        newNoteID = note.id
    }

    private func create(_ kind: NodeKind, parentID: UUID? = nil) {
        createExpanded = false
        let parent = store.data.node(parentID)
        let point: CGPoint
        if let parent {
            point = CGPoint(x: parent.x + 260, y: parent.y)
        } else {
            point = newPoint
        }
        let position = vacantPosition(startingAt: point)
        let color: NodeColor
        if let parent {
            color = store.data.color(for: parent)
        } else if kind == .goal {
            let count = store.data.nodes.filter { $0.kind == .goal }.count
            color = [.blue, .green, .slate][count % 3]
        } else {
            color = .amber
        }
        sheet = .node(WorkspaceNode(
            kind: kind, name: "", detail: "", parentID: parentID,
            color: color, x: position.x, y: position.y
        ), isNew: true)
    }

    private func vacantPosition(startingAt point: CGPoint) -> CGPoint {
        var position = point
        while store.data.nodes.contains(where: { abs($0.x - position.x) < 212 && abs($0.y - position.y) < 98 }) {
            position.y += 105
        }
        return position
    }

    private func newExecution(_ id: UUID, on day: Date = Date()) {
        let now = Date()
        let calendar = Calendar.current
        let date = calendar.isDate(day, inSameDayAs: now) ? now : day
        sheet = .execution(Execution(eventID: id, date: date, detail: ""), editing: true)
    }
}
