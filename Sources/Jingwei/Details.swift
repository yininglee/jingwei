import SwiftUI

struct NodeInspector: View {
    let node: WorkspaceNode
    let data: WorkspaceData
    let today: Date
    let close: () -> Void
    let edit: () -> Void
    let record: () -> Void
    let addFocus: () -> Void
    let createChild: () -> Void
    let attach: () -> Void
    let detach: () -> Void
    let select: (UUID) -> Void
    let openRecord: (Execution) -> Void

    private var color: NodeColor { data.color(for: node) }
    private var children: [WorkspaceNode] { data.nodes.filter { $0.parentID == node.id } }
    private var executions: [Execution] { node.kind == .event ? data.records(for: node.id) : [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                KindBadge(icon: node.kind.icon, color: color, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(node.kind.title).font(.system(size: 10, weight: .medium)).foregroundStyle(color.ink)
                    Text(node.name).font(.system(size: 15, weight: .bold)).lineLimit(2)
                }
                Spacer(minLength: 2)
                IconButton(icon: "pencil", label: "编辑\(node.kind.title)", action: edit)
                IconButton(icon: "xmark", label: "关闭详情", action: close)
            }
            .padding(13)
            Rectangle().fill(Theme.line).frame(height: 1)
            ViewThatFits(in: .vertical) {
                contents
                ScrollView { contents }.scrollIndicators(.visible)
            }
        }
        .frame(width: 286)
        .framedSurface(Theme.panel, radius: 12)
        .shadow(color: Theme.ink.opacity(0.14), radius: 16, y: 5)
    }

    private var contents: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("创建时间").foregroundStyle(Theme.muted)
                Spacer()
                Text(formattedTimestamp(node.createdAt)).monospacedDigit()
            }
            .font(.system(size: 11))
            if !node.detail.isEmpty {
                Text(node.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let parent = data.node(node.parentID) {
                HStack(spacing: 8) {
                    Button { select(parent.id) } label: {
                        Label(parent.name, systemImage: parent.kind.icon)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(color.ink)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .help("查看上级\(parent.kind.title)")
                    Spacer(minLength: 0)
                    Button("解除绑定", action: detach)
                        .buttonStyle(ActionStyle())
                        .fixedSize()
                }
            } else if node.kind == .event {
                Label("自由事件", systemImage: "circle.dotted")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            if node.kind == .event {
                HStack(spacing: 6) {
                    Button(action: record) { Label("记录执行", systemImage: "plus") }
                        .buttonStyle(ActionStyle(prominent: true))
                    if data.isFocusPinned(node.id) {
                        Label("已固定", systemImage: "pin.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.blue)
                    } else if data.focus(on: today).contains(node.id) {
                        Label("已加入今日", systemImage: "checkmark")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.green)
                    } else if data.focus(on: today).count < WorkspaceData.focusLimit {
                        Button("加入今日", action: addFocus).buttonStyle(ActionStyle())
                    }
                }
                Divider()
                HStack {
                    Text("执行记录").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text("\(executions.count) 次").font(.system(size: 11)).foregroundStyle(Theme.muted)
                }
                if executions.isEmpty {
                    Text("暂无执行记录").font(.system(size: 11)).foregroundStyle(Theme.muted)
                }
                ForEach(executions) { execution in
                    Button { openRecord(execution) } label: {
                        HStack(spacing: 7) {
                            RecordMark(color: color, inherited: execution.eventID != node.id)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(formattedTimestamp(execution.date)).font(.system(size: 11, weight: .medium))
                                if execution.eventID != node.id, let source = data.node(execution.eventID) {
                                    Text(source.name).font(.system(size: 10)).foregroundStyle(Theme.muted).lineLimit(1)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 8)).foregroundStyle(Theme.muted)
                        }
                        .padding(7)
                        .framedSurface(radius: 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            Divider()
            HStack(spacing: 5) {
                Text(node.kind == .goal ? "关联事件" : "子事件")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                IconButton(icon: "link", label: "绑定已有事件", action: attach)
                IconButton(icon: "plus", label: "新建下级事件", action: createChild)
            }
            ForEach(children) { child in
                Button { select(child.id) } label: {
                    Label(child.name, systemImage: "square.stack")
                        .font(.system(size: 11))
                        .foregroundStyle(color.ink)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(13)
    }
}

struct NodeEditor: View {
    private enum ParentSelection: Hashable {
        case unbound
        case node(UUID)
    }

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusName: Bool
    @State var node: WorkspaceNode
    let isNew: Bool
    let data: WorkspaceData
    let save: (WorkspaceNode) -> Void

    private var name: String { node.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var possibleParents: [WorkspaceNode] {
        data.nodes.filter { data.canParent(node.id, to: $0.id) }
    }
    private var parentSelection: Binding<ParentSelection> {
        Binding {
            node.parentID.map(ParentSelection.node) ?? .unbound
        } set: { selection in
            switch selection {
            case .unbound: node.parentID = nil
            case .node(let id): node.parentID = id
            }
        }
    }

    var body: some View {
        EditorFrame(title: isNew ? "新建\(node.kind.title)" : "编辑\(node.kind.title)", icon: node.kind.icon, color: node.color) {
            FieldLabel(title: "名称") {
                TextField("输入\(node.kind.title)名称", text: $node.name)
                    .textFieldStyle(.plain)
                    .padding(9)
                    .framedSurface()
                    .focused($focusName)
                    .accessibilityLabel("名称")
            }
            FieldLabel(title: "描述") {
                NoteField(text: $node.detail)
            }
            if node.kind == .event {
                FieldLabel(title: "上级") {
                    Picker("上级", selection: parentSelection) {
                        Text("无上级 · 自由事件").tag(ParentSelection.unbound)
                        ForEach(possibleParents) { item in
                            Text("\(item.kind.title) · \(item.name)").tag(ParentSelection.node(item.id))
                        }
                    }
                    .labelsHidden()
                    .accessibilityLabel("上级")
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if node.parentID == nil {
                FieldLabel(title: "颜色") {
                    HStack(spacing: 10) {
                        ForEach(NodeColor.allCases, id: \.self) { color in
                            Button { node.color = color } label: {
                                ZStack {
                                    Circle().fill(color.tint)
                                    Circle().strokeBorder(color == node.color ? color.ink : color.border, lineWidth: color == node.color ? 2 : 1)
                                    if color == node.color {
                                        Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(color.ink)
                                    }
                                }
                                .frame(width: 24, height: 24)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(color.title)
                            .accessibilityAddTraits(color == node.color ? .isSelected : [])
                            .help(color.title)
                        }
                    }
                }
            }
        } footer: {
            Spacer()
            Button("取消") { dismiss() }.buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
            Button(isNew ? "创建" : "保存") {
                node.name = name
                save(node)
                dismiss()
            }
            .buttonStyle(ActionStyle(prominent: true))
            .disabled(name.isEmpty)
            .opacity(name.isEmpty ? 0.48 : 1)
            .keyboardShortcut(.defaultAction)
        }
        .onAppear { focusName = true }
    }
}

struct ExecutionEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var record: Execution
    let eventName: String
    @State var editing: Bool
    let isNew: Bool
    let save: (Execution) -> Void
    let delete: () -> Void
    @State private var confirmDelete = false

    var body: some View {
        EditorFrame(title: isNew ? "记录执行" : "执行详情", icon: "checkmark", color: .green) {
            Text(eventName).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.green)
            FieldLabel(title: "执行时间") {
                if editing {
                    DatePicker("执行时间", selection: $record.date, displayedComponents: [.date, .hourAndMinute])
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                        .labelsHidden()
                } else {
                    Text(formattedTimestamp(record.date)).font(.system(size: 13))
                }
            }
            FieldLabel(title: "描述") {
                if editing {
                    NoteField(text: $record.detail)
                } else {
                    Text(record.detail.isEmpty ? "未填写描述" : record.detail)
                        .font(.system(size: 13))
                        .foregroundStyle(record.detail.isEmpty ? Theme.muted : Theme.ink)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .frame(minHeight: 64, alignment: .top)
                        .framedSurface()
                }
            }
        } footer: {
            if !isNew {
                Button("删除记录", role: .destructive) { confirmDelete = true }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.red)
                    .font(.system(size: 12))
            }
            Spacer()
            Button(editing ? "取消" : "关闭") { dismiss() }
                .buttonStyle(ActionStyle())
                .keyboardShortcut(.cancelAction)
            if editing {
                Button("保存记录") { save(record); dismiss() }
                    .buttonStyle(ActionStyle(prominent: true))
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("编辑记录") { editing = true }.buttonStyle(ActionStyle())
            }
        }
        .confirmationDialog("删除这条执行记录？", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除", role: .destructive) { delete(); dismiss() }
        }
    }
}

struct AttachEditor: View {
    @Environment(\.dismiss) private var dismiss
    let parent: WorkspaceNode
    let data: WorkspaceData
    let attach: (WorkspaceNode) -> Void
    @State private var selected: UUID?
    @State private var search = ""

    private var candidates: [WorkspaceNode] {
        data.nodes.filter {
            $0.kind == .event && $0.parentID != parent.id && data.canParent($0.id, to: parent.id)
                && (search.isEmpty || $0.name.localizedStandardContains(search))
        }
    }

    var body: some View {
        EditorFrame(title: "绑定已有事件", icon: "link", color: .blue) {
            Text("上级 · \(parent.name)").font(.system(size: 12)).foregroundStyle(Theme.muted)
            TextField("搜索事件", text: $search).textFieldStyle(.roundedBorder)
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(candidates) { item in
                        Button { selected = item.id } label: {
                            HStack {
                                Text(item.name).lineLimit(1)
                                Spacer()
                                if let previous = data.node(item.parentID) {
                                    Text(previous.name).foregroundStyle(Theme.muted).lineLimit(1)
                                }
                                if selected == item.id {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.blue)
                                }
                            }
                            .font(.system(size: 12))
                            .padding(8)
                            .framedSurface(selected == item.id ? NodeColor.blue.tint : Theme.white)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if candidates.isEmpty {
                        Text("没有可绑定的事件")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(height: 165)
        } footer: {
            Spacer()
            Button("取消") { dismiss() }.buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
            Button("绑定") {
                if let node = candidates.first(where: { $0.id == selected }) {
                    attach(node)
                    dismiss()
                }
            }
            .buttonStyle(ActionStyle(prominent: true))
            .disabled(!candidates.contains(where: { $0.id == selected }))
            .opacity(candidates.contains(where: { $0.id == selected }) ? 1 : 0.48)
            .keyboardShortcut(.defaultAction)
        }
    }
}

private struct EditorFrame<Content: View, Footer: View>: View {
    let title: String
    let icon: String
    let color: NodeColor
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                KindBadge(icon: icon, color: color, size: 32)
                Text(title).font(.system(size: 19, weight: .bold))
            }
            .padding(19)
            Rectangle().fill(Theme.line).frame(height: 1)
            VStack(alignment: .leading, spacing: 14, content: content)
                .padding(19)
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(spacing: 8, content: footer)
                .padding(14)
        }
        .frame(width: 400)
        .background(Theme.panel)
        .foregroundStyle(Theme.ink)
    }
}

private struct FieldLabel<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
            content()
        }
    }
}

private struct NoteField: View {
    @Binding var text: String

    var body: some View {
        TextEditor(text: $text)
            .font(.system(size: 13))
            .scrollContentBackground(.hidden)
            .padding(5)
            .frame(height: 84)
            .framedSurface()
            .accessibilityLabel("描述")
    }
}
