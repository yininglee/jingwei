import Foundation
import SwiftUI

enum NodeKind: String, Codable {
    case goal, event

    var title: String { self == .goal ? "目标" : "事件" }
    var icon: String { self == .goal ? "scope" : "square.stack" }
}

enum NodeColor: String, Codable, CaseIterable {
    case blue, green, amber, slate

    var title: String {
        switch self {
        case .blue: "钴蓝"
        case .green: "松绿"
        case .amber: "琥珀"
        case .slate: "蓝灰"
        }
    }
}

struct WorkspaceNode: Codable, Identifiable, Equatable {
    var id = UUID()
    var kind: NodeKind
    var name: String
    var detail: String
    var createdAt = Date()
    var parentID: UUID?
    var color: NodeColor
    var x: CGFloat
    var y: CGFloat
    var isExample = false

    var canvasFrame: CGRect {
        CGRect(x: x, y: y, width: kind == .goal ? 196 : 192, height: kind == .goal ? 92 : 72)
    }
}

struct Execution: Codable, Identifiable, Equatable {
    var id = UUID()
    var eventID: UUID
    var date: Date
    var detail: String
    var isExample = false
}

struct CanvasNote: Codable, Identifiable, Equatable {
    var id: UUID
    var text: String
    // Preserve the previous format so older app copies can still read the notes.
    var x: CGFloat
    var y: CGFloat
    var isCollapsed: Bool

    init(id: UUID = UUID(), text: String = "", x: CGFloat = 0, y: CGFloat = 0, isCollapsed: Bool = false) {
        self.id = id
        self.text = text
        self.x = x
        self.y = y
        self.isCollapsed = isCollapsed
    }

    private enum CodingKeys: String, CodingKey {
        case id, text, x, y, isCollapsed
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        text = try values.decode(String.self, forKey: .text)
        x = try values.decode(CGFloat.self, forKey: .x)
        y = try values.decode(CGFloat.self, forKey: .y)
        isCollapsed = try values.decodeIfPresent(Bool.self, forKey: .isCollapsed) ?? false
    }
}

struct WorkspaceData: Codable {
    static let focusLimit = 3

    private struct PinnedFocusSnapshot: Codable {
        let day: Date
        var ids: [UUID]
    }

    var nodes: [WorkspaceNode]
    var executions: [Execution]
    var focusByDay: [String: [UUID]]
    var notes: [CanvasNote] = []
    private var pinnedFocusIDs: [UUID]
    private var pinnedFocusHistory: [PinnedFocusSnapshot] = []

    init(nodes: [WorkspaceNode] = [], executions: [Execution] = [], focusByDay: [String: [UUID]] = [:]) {
        self.nodes = nodes
        self.executions = executions
        self.focusByDay = focusByDay
        pinnedFocusIDs = []
    }

    private enum CodingKeys: String, CodingKey {
        case nodes, executions, focusByDay, pinnedFocusIDs, pinnedFocusHistory, notes
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        nodes = try values.decode([WorkspaceNode].self, forKey: .nodes)
        executions = try values.decode([Execution].self, forKey: .executions)
        focusByDay = try values.decode([String: [UUID]].self, forKey: .focusByDay)
        pinnedFocusIDs = try values.decodeIfPresent([UUID].self, forKey: .pinnedFocusIDs) ?? []
        pinnedFocusHistory = try values.decodeIfPresent([PinnedFocusSnapshot].self, forKey: .pinnedFocusHistory) ?? []
        notes = try values.decodeIfPresent([CanvasNote].self, forKey: .notes) ?? []
    }

    func node(_ id: UUID?) -> WorkspaceNode? {
        guard let id else { return nil }
        return nodes.first { $0.id == id }
    }

    func nodeIDs(intersecting region: CGRect) -> Set<UUID> {
        guard !region.isEmpty else { return [] }
        return Set(nodes.lazy.filter { !$0.canvasFrame.intersection(region).isEmpty }.map(\.id))
    }

    func ancestors(of id: UUID) -> [WorkspaceNode] {
        var visited: Set<UUID> = [id]
        var ancestors: [WorkspaceNode] = []
        var parent = node(id)?.parentID
        while let current = node(parent), visited.insert(current.id).inserted {
            ancestors.append(current)
            parent = current.parentID
        }
        return ancestors
    }

    func canParent(_ id: UUID, to parent: UUID?) -> Bool {
        guard let parent else { return true }
        return id != parent && node(parent) != nil && !ancestors(of: parent).contains { $0.id == id }
    }

    func color(for node: WorkspaceNode) -> NodeColor {
        let lineage = ancestors(of: node.id)
        return lineage.last?.color ?? node.color
    }

    func records(for event: UUID) -> [Execution] {
        executions.filter {
            $0.eventID == event || ancestors(of: $0.eventID).contains { $0.id == event }
        }.sorted { $0.date > $1.date }
    }

    func records(on day: Date) -> [Execution] {
        executions.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }
            .sorted { $0.date > $1.date }
    }

    func focus(on day: Date) -> [UUID] {
        var result: [UUID] = []
        let dailyIDs = focusByDay[dayKey(day)] ?? []
        let pinnedIDs = pinnedFocusHistory.last { $0.day <= day }?.ids ?? []
        for id in pinnedIDs + dailyIDs where !result.contains(id) && node(id)?.kind == .event {
            result.append(id)
            if result.count == Self.focusLimit { break }
        }
        return result
    }

    func isFocusPinned(_ id: UUID) -> Bool {
        pinnedFocusIDs.contains(id)
    }

    mutating func startPinnedFocusHistory(on day: Date) -> Bool {
        guard pinnedFocusHistory.isEmpty, !pinnedFocusIDs.isEmpty else { return false }
        recordPinnedFocus(on: day)
        return true
    }

    private mutating func recordPinnedFocus(on day: Date) {
        let start = Calendar.current.startOfDay(for: day)
        if let index = pinnedFocusHistory.firstIndex(where: { $0.day == start }) {
            pinnedFocusHistory[index].ids = pinnedFocusIDs
        } else {
            pinnedFocusHistory.append(PinnedFocusSnapshot(day: start, ids: pinnedFocusIDs))
            pinnedFocusHistory.sort { $0.day < $1.day }
        }
    }

    func pendingFocus(on day: Date) -> [UUID] {
        let planned = focus(on: day)
        guard !planned.isEmpty else { return [] }

        var recorded: Set<UUID> = []
        for entry in records(on: day) {
            recorded.insert(entry.eventID)
            recorded.formUnion(ancestors(of: entry.eventID).map(\.id))
        }
        return planned.filter { !recorded.contains($0) }
    }

    mutating func setFocus(_ id: UUID, on day: Date) -> Bool {
        guard node(id)?.kind == .event else { return false }
        let existing = focus(on: day)
        guard !existing.contains(id), existing.count < Self.focusLimit else { return false }
        focusByDay[dayKey(day), default: []].append(id)
        return true
    }

    mutating func setFocusPinned(_ pinned: Bool, for id: UUID, on day: Date) -> Bool {
        guard node(id)?.kind == .event, isFocusPinned(id) != pinned else { return false }

        if pinned {
            let existing = focus(on: day)
            guard existing.contains(id) || existing.count < Self.focusLimit else { return false }
            pinnedFocusIDs.append(id)
        } else {
            pinnedFocusIDs.removeAll { $0 == id }
            let key = dayKey(day)
            if focusByDay[key]?.contains(id) != true {
                focusByDay[key, default: []].append(id)
            }
        }
        recordPinnedFocus(on: day)
        return true
    }

    mutating func removeFocus(_ id: UUID, on day: Date) {
        if isFocusPinned(id) {
            pinnedFocusIDs.removeAll { $0 == id }
            recordPinnedFocus(on: day)
        }
        focusByDay[dayKey(day)]?.removeAll { $0 == id }
    }

    mutating func removeNodes(_ ids: Set<UUID>) {
        nodes.removeAll { ids.contains($0.id) }
        for index in nodes.indices where nodes[index].parentID.map(ids.contains) == true {
            nodes[index].parentID = nil
        }
        executions.removeAll { ids.contains($0.eventID) }
        pinnedFocusIDs.removeAll { ids.contains($0) }
        for index in pinnedFocusHistory.indices {
            pinnedFocusHistory[index].ids.removeAll { ids.contains($0) }
        }
        focusByDay = focusByDay.mapValues { $0.filter { !ids.contains($0) } }
    }

    mutating func removeExamples() {
        removeNodes(Set(nodes.filter(\.isExample).map(\.id)))
        executions.removeAll(where: \.isExample)
    }

    static func example(relativeTo today: Date = Date()) -> WorkspaceData {
        let calendar = Calendar.current
        func date(_ offset: Int, _ hour: Int = 9, _ minute: Int = 0) -> Date {
            let day = calendar.date(byAdding: .day, value: offset, to: today) ?? today
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        }

        let health = WorkspaceNode(kind: .goal, name: "建立运动习惯", detail: "用跑步和基础力量训练保持体能。", createdAt: date(-15), color: .blue, x: 66, y: 174, isExample: true)
        let run = WorkspaceNode(kind: .event, name: "晨间跑步", detail: "轻松跑 30 分钟。", createdAt: date(-14), parentID: health.id, color: .blue, x: 334, y: 110, isExample: true)
        let strength = WorkspaceNode(kind: .event, name: "力量训练", detail: "练习核心和下肢力量。", createdAt: date(-13), parentID: health.id, color: .blue, x: 334, y: 243, isExample: true)
        let core = WorkspaceNode(kind: .event, name: "核心练习", detail: "平板支撑、死虫式。", createdAt: date(-10), parentID: strength.id, color: .blue, x: 604, y: 194, isExample: true)
        let stretch = WorkspaceNode(kind: .event, name: "训练后拉伸", detail: "重点放在髋部和小腿。", createdAt: date(-10), parentID: strength.id, color: .blue, x: 604, y: 295, isExample: true)
        let learning = WorkspaceNode(kind: .goal, name: "持续输入与输出", detail: "把有价值的内容变成自己的知识。", createdAt: date(-12), color: .green, x: 66, y: 415, isExample: true)
        let read = WorkspaceNode(kind: .event, name: "读书摘记", detail: "阅读 20 页，记下一条想法。", createdAt: date(-11), parentID: learning.id, color: .green, x: 334, y: 426, isExample: true)
        let recap = WorkspaceNode(kind: .event, name: "整理本周待办", detail: "关掉过期事项，整理下一步。", createdAt: date(-8), color: .amber, x: 334, y: 551, isExample: true)
        let records = [
            Execution(eventID: run.id, date: date(-1, 7, 30), detail: "晨跑 4 公里，配速保持稳定。", isExample: true),
            Execution(eventID: core.id, date: date(-1, 18, 45), detail: "平板支撑 3 组，每组 45 秒。", isExample: true),
            Execution(eventID: read.id, date: date(-1, 21, 10), detail: "读完第三章，补充一条摘记。", isExample: true),
            Execution(eventID: run.id, date: date(-3, 7, 25), detail: "沿河慢跑 30 分钟。", isExample: true),
            Execution(eventID: stretch.id, date: date(-4, 18, 50), detail: "完成 10 分钟拉伸。", isExample: true),
            Execution(eventID: run.id, date: date(-5, 7, 40), detail: "完成轻松跑。", isExample: true),
            Execution(eventID: read.id, date: date(-5, 20, 20), detail: "阅读 23 页。", isExample: true),
            Execution(eventID: strength.id, date: date(-8, 19, 0), detail: "完成深蹲与臀桥。", isExample: true)
        ]
        return WorkspaceData(nodes: [health, run, strength, core, stretch, learning, read, recap], executions: records)
    }
}

func dayKey(_ date: Date) -> String {
    let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
    return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
}

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published private(set) var data: WorkspaceData
    @Published private(set) var issue: String?
    private let url: URL
    private var loadFailed = false

    init(url: URL? = nil) {
        let directory = URL.applicationSupportDirectory.appending(path: "Jingwei", directoryHint: .isDirectory)
        self.url = url ?? directory.appending(path: "workspace.json")
        if FileManager.default.fileExists(atPath: self.url.path) {
            do {
                var loaded = try JSONDecoder().decode(WorkspaceData.self, from: Data(contentsOf: self.url))
                let recordedInitialPins = loaded.startPinnedFocusHistory(on: Date())
                data = loaded
                if recordedInitialPins { persist() }
            } catch {
                data = WorkspaceData()
                loadFailed = true
                issue = "无法读取本机数据。原文件已保留。"
            }
        } else {
            data = .example()
            persist()
        }
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(data).write(to: url, options: .atomic)
            issue = nil
        } catch {
            issue = "保存失败。请检查本机磁盘空间和权限。"
        }
    }

    @discardableResult
    func change(_ update: (inout WorkspaceData) -> Void) -> Bool {
        guard !loadFailed else { return false }
        update(&data)
        persist()
        return issue == nil
    }

    func saveNode(_ node: WorkspaceNode) {
        guard node.kind == .goal || data.canParent(node.id, to: node.parentID) else { return }
        var updated = node
        updated.isExample = false
        change {
            if let index = $0.nodes.firstIndex(where: { $0.id == node.id }) {
                $0.nodes[index] = updated
            } else {
                $0.nodes.append(updated)
            }
        }
    }

    func detachEvent(_ id: UUID) {
        guard var event = data.node(id), event.kind == .event, event.parentID != nil else { return }
        event.parentID = nil
        saveNode(event)
    }

    func moveNodes(_ ids: Set<UUID>, by translation: CGSize) {
        guard !ids.isEmpty, translation != .zero else { return }
        change { data in
            for index in data.nodes.indices where ids.contains(data.nodes[index].id) {
                data.nodes[index].x += translation.width
                data.nodes[index].y += translation.height
            }
        }
    }

    func editNote(_ id: UUID, text: String) {
        guard let index = data.notes.firstIndex(where: { $0.id == id }),
              data.notes[index].text != text else { return }
        change { $0.notes[index].text = text }
    }

    func setNoteCollapsed(_ id: UUID, collapsed: Bool) {
        guard let index = data.notes.firstIndex(where: { $0.id == id }),
              data.notes[index].isCollapsed != collapsed else { return }
        change { $0.notes[index].isCollapsed = collapsed }
    }

    func saveExecution(_ execution: Execution) {
        guard data.node(execution.eventID)?.kind == .event else { return }
        change {
            var updated = execution
            updated.isExample = false
            if let eventIndex = $0.nodes.firstIndex(where: { $0.id == updated.eventID }) {
                $0.nodes[eventIndex].isExample = false
            }
            if let index = $0.executions.firstIndex(where: { $0.id == execution.id }) {
                $0.executions[index] = updated
            } else {
                $0.executions.append(updated)
            }
        }
    }
}
