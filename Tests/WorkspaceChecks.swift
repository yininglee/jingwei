import Foundation

@main
struct WorkspaceChecks {
    @MainActor
    static func main() throws {
        let checks = Self()
        checks.testDescendantExecutionsAppearOnBothAncestorsAndOnceOnCalendar()
        checks.testFocusEnforcesThreeDistinctEventsPerLocalDay()
        try checks.testPinnedFocusSurvivesRolloverAndReload()
        try checks.testLegacyPinnedFocusStartsHistoryWithoutBackfillingPlans()
        checks.testPendingFocusClearsWhenAnExecutionIsRecorded()
        checks.testCycleIsRejectedAndDeletingParentKeepsChildRecords()
        checks.testLocalReloadAndClearingExamplesPreserveUserRecords()
        checks.testDetachingAnEventPreservesItsSubtreeAndRecords()
        checks.testSelectingAndMovingSeveralNodes()
        checks.testCanvasNoteSurvivesEditsAndReload()
        print("10 workspace checks passed.")
    }

    private func expect(_ condition: Bool, line: UInt = #line) {
        precondition(condition, "Workspace check failed on line \(line)")
    }

    private func require<T>(_ value: T?, line: UInt = #line) -> T {
        guard let value else { fatalError("Missing value on line \(line)") }
        return value
    }

    func testDescendantExecutionsAppearOnBothAncestorsAndOnceOnCalendar() {
        let day = Date()
        let parent = makeEvent("parent")
        let child = makeEvent("child", parent: parent.id)
        let grandchild = makeEvent("grandchild", parent: child.id)
        let unrelated = makeEvent("unrelated")
        let record = Execution(eventID: grandchild.id, date: day, detail: "done")
        var data = WorkspaceData(nodes: [parent, child, grandchild, unrelated], executions: [record])

        expect(data.records(for: parent.id) == [record])
        expect(data.records(for: child.id) == [record])
        expect(data.records(for: grandchild.id) == [record])
        expect(data.records(for: unrelated.id) == [])
        expect(data.records(on: day) == [record])

        data.nodes[1].parentID = unrelated.id
        expect(data.records(for: parent.id) == [])
        expect(data.records(for: unrelated.id) == [record])
    }

    func testFocusEnforcesThreeDistinctEventsPerLocalDay() {
        let first = makeEvent("first")
        let second = makeEvent("second")
        let third = makeEvent("third")
        let fourth = makeEvent("fourth")
        let goal = WorkspaceNode(kind: .goal, name: "goal", detail: "", color: .blue, x: 0, y: 0)
        let day = Date()
        let nextDay = require(Calendar.current.date(byAdding: .day, value: 1, to: day))
        var data = WorkspaceData(nodes: [first, second, third, fourth, goal])

        expect(data.setFocus(first.id, on: day))
        expect(!data.setFocus(first.id, on: day))
        expect(!data.setFocus(goal.id, on: day))
        expect(data.setFocus(second.id, on: day))
        expect(data.setFocus(third.id, on: day))
        expect(!data.setFocus(fourth.id, on: day))
        expect(data.focus(on: day) == [first.id, second.id, third.id])
        expect(data.focus(on: nextDay) == [])
        expect(data.setFocus(third.id, on: nextDay))
        data.removeFocus(first.id, on: day)
        expect(data.setFocus(fourth.id, on: day))
        expect(data.focus(on: day) == [second.id, third.id, fourth.id])
    }

    @MainActor
    func testPinnedFocusSurvivesRolloverAndReload() throws {
        struct LegacyWorkspace: Encodable {
            var nodes: [WorkspaceNode]
            var executions: [Execution] = []
            var focusByDay: [String: [UUID]]
        }

        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let url = folder.appending(path: "workspace.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let day = Date()
        let nextDay = require(Calendar.current.date(byAdding: .day, value: 1, to: day))
        let laterDay = require(Calendar.current.date(byAdding: .day, value: 2, to: day))
        let temporary = makeEvent("temporary")
        let saved = makeEvent("saved")
        let additional = makeEvent("additional")
        let overflow = makeEvent("overflow")
        let legacy = LegacyWorkspace(
            nodes: [temporary, saved, additional, overflow],
            focusByDay: [dayKey(day): [temporary.id, saved.id]]
        )
        try JSONEncoder().encode(legacy).write(to: url)
        let store = WorkspaceStore(url: url)
        expect(store.issue == nil)
        expect(store.data.notes.isEmpty)
        expect(store.data.focus(on: day) == [temporary.id, saved.id])
        expect(!store.data.isFocusPinned(saved.id))

        expect(store.change { data in
            expect(data.setFocusPinned(true, for: additional.id, on: day))
            expect(data.setFocusPinned(true, for: saved.id, on: day))
            expect(!data.setFocusPinned(true, for: overflow.id, on: day))
            expect(!data.setFocus(saved.id, on: day))
            expect(!data.setFocus(overflow.id, on: day))
        })

        let loaded = WorkspaceStore(url: url)
        expect(loaded.issue == nil)
        expect(loaded.data.focus(on: day) == [additional.id, saved.id, temporary.id])
        expect(loaded.data.focus(on: nextDay) == [additional.id, saved.id])
        expect(loaded.data.isFocusPinned(additional.id))
        expect(loaded.change { data in
            expect(data.setFocusPinned(false, for: saved.id, on: nextDay))
            expect(!data.isFocusPinned(saved.id))
            expect(data.focus(on: nextDay) == [additional.id, saved.id])
            expect(data.focus(on: laterDay) == [additional.id])
            data.removeFocus(additional.id, on: nextDay)
            expect(data.focus(on: nextDay) == [saved.id])
            expect(data.focus(on: laterDay).isEmpty)
            expect(data.setFocusPinned(true, for: overflow.id, on: nextDay))
            data.removeNodes([overflow.id])
            expect(!data.isFocusPinned(overflow.id))
            expect(data.focus(on: laterDay).isEmpty)
        })
        let history = WorkspaceStore(url: url).data
        expect(history.pendingFocus(on: day) == [additional.id, saved.id, temporary.id])
        expect(history.pendingFocus(on: nextDay) == [saved.id])
        expect(history.pendingFocus(on: laterDay).isEmpty)
    }

    @MainActor
    func testLegacyPinnedFocusStartsHistoryWithoutBackfillingPlans() throws {
        struct LegacyWorkspace: Encodable {
            let nodes: [WorkspaceNode]
            let executions: [Execution]
            let focusByDay: [String: [UUID]]
            let pinnedFocusIDs: [UUID]
        }

        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let url = folder.appending(path: "workspace.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let today = Date()
        let yesterday = require(Calendar.current.date(byAdding: .day, value: -1, to: today))
        let pinned = makeEvent("pinned")
        let pending = makeEvent("pending")
        let completed = makeEvent("completed")
        let legacy = LegacyWorkspace(
            nodes: [pinned, pending, completed],
            executions: [Execution(eventID: completed.id, date: yesterday, detail: "")],
            focusByDay: [dayKey(yesterday): [pending.id, completed.id]],
            pinnedFocusIDs: [pinned.id]
        )
        try JSONEncoder().encode(legacy).write(to: url)

        let store = WorkspaceStore(url: url)
        expect(store.issue == nil)
        expect(store.data.pendingFocus(on: yesterday) == [pending.id])
        expect(store.data.pendingFocus(on: today) == [pinned.id])
        let saved = try JSONDecoder().decode(WorkspaceData.self, from: Data(contentsOf: url))
        expect(saved.pendingFocus(on: yesterday) == [pending.id])
        expect(saved.pendingFocus(on: today) == [pinned.id])
    }

    func testPendingFocusClearsWhenAnExecutionIsRecorded() {
        let today = Date()
        let yesterday = require(Calendar.current.date(byAdding: .day, value: -1, to: today))
        let parent = makeEvent("parent")
        let child = makeEvent("child", parent: parent.id)
        let pinned = makeEvent("pinned")
        let temporary = makeEvent("temporary")
        var data = WorkspaceData(nodes: [parent, child, pinned, temporary], executions: [
            Execution(eventID: pinned.id, date: yesterday, detail: "yesterday")
        ])
        expect(data.setFocusPinned(true, for: pinned.id, on: today))
        expect(data.setFocus(parent.id, on: today))
        expect(data.setFocus(temporary.id, on: today))
        expect(data.pendingFocus(on: today) == [pinned.id, parent.id, temporary.id])
        expect(data.records(on: today).isEmpty)

        let childRecord = Execution(eventID: child.id, date: today, detail: "done")
        let pinnedRecord = Execution(eventID: pinned.id, date: today, detail: "done")
        data.executions.append(childRecord)
        data.executions.append(pinnedRecord)
        expect(data.pendingFocus(on: today) == [temporary.id])
        expect(Set(data.records(on: today).map(\.id)) == [childRecord.id, pinnedRecord.id])

        data.executions.removeAll { $0.id == childRecord.id }
        expect(data.pendingFocus(on: today) == [parent.id, temporary.id])
        data.removeFocus(temporary.id, on: today)
        expect(data.pendingFocus(on: today) == [parent.id])
    }

    func testCycleIsRejectedAndDeletingParentKeepsChildRecords() {
        let parent = makeEvent("parent")
        let child = makeEvent("child", parent: parent.id)
        let record = Execution(eventID: child.id, date: Date(), detail: "done")
        var data = WorkspaceData(nodes: [parent, child], executions: [record])

        expect(!data.canParent(parent.id, to: child.id))
        expect(!data.canParent(child.id, to: child.id))
        expect(data.canParent(child.id, to: parent.id))
        data.removeNodes([parent.id])
        expect(data.node(child.id) != nil)
        expect(data.node(child.id)?.parentID == nil)
        expect(data.records(for: child.id) == [record])
    }

    @MainActor
    func testLocalReloadAndClearingExamplesPreserveUserRecords() {
        let url = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString)
            .appending(path: "workspace.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = WorkspaceStore(url: url)
        let event = require(store.data.nodes.first { $0.kind == .event })
        let today = Date()
        let record = Execution(eventID: event.id, date: today, detail: "my record")
        store.saveExecution(record)
        store.moveNodes([event.id], by: CGSize(width: -400 - event.x, height: 440 - event.y))
        store.change {
            _ = $0.setFocus(event.id, on: today)
            $0.removeExamples()
        }

        let loaded = WorkspaceStore(url: url)
        expect(loaded.issue == nil)
        expect(loaded.data.nodes.map(\.id) == [event.id])
        expect(loaded.data.node(event.id)?.x == -400)
        expect(loaded.data.executions == [record])
        expect(loaded.data.focus(on: today) == [event.id])
    }

    @MainActor
    func testDetachingAnEventPreservesItsSubtreeAndRecords() {
        let url = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString)
            .appending(path: "workspace.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = WorkspaceStore(url: url)
        let goal = WorkspaceNode(kind: .goal, name: "goal", detail: "", color: .blue, x: 0, y: 0)
        let parent = makeEvent("parent", parent: goal.id)
        let event = makeEvent("event", parent: parent.id)
        let child = makeEvent("child", parent: event.id)
        let today = Date()
        let record = Execution(eventID: child.id, date: today, detail: "done")
        store.change {
            $0 = WorkspaceData(nodes: [goal, parent, event, child], executions: [record])
            _ = $0.setFocus(event.id, on: today)
        }
        expect(store.data.records(for: parent.id) == [record])

        store.detachEvent(event.id)
        store.detachEvent(parent.id)

        let loaded = WorkspaceStore(url: url)
        var unboundEvent = event
        unboundEvent.parentID = nil
        expect(loaded.issue == nil)
        expect(loaded.data.nodes.count == 4)
        expect(loaded.data.node(event.id) == unboundEvent)
        expect(require(loaded.data.node(parent.id)).parentID == nil)
        expect(loaded.data.node(child.id) == child)
        expect(loaded.data.records(for: parent.id).isEmpty)
        expect(loaded.data.records(for: event.id) == [record])
        expect(loaded.data.records(on: today) == [record])
        expect(loaded.data.focus(on: today) == [event.id])
    }

    @MainActor
    func testSelectingAndMovingSeveralNodes() {
        let url = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString)
            .appending(path: "workspace.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = WorkspaceStore(url: url)
        let goal = WorkspaceNode(kind: .goal, name: "goal", detail: "", color: .blue, x: -100, y: -25)
        var event = makeEvent("event", parent: goal.id)
        event.x = 150
        let other = WorkspaceNode(kind: .event, name: "other", detail: "", color: .green, x: 160, y: 80)
        store.change { $0 = WorkspaceData(nodes: [goal, event, other]) }

        let selection = store.data.nodeIDs(intersecting: CGRect(x: 10, y: -15, width: 170, height: 76))
        expect(selection == [goal.id, event.id])
        expect(store.data.nodeIDs(intersecting: CGRect(x: 10, y: -15, width: 170, height: 0)).isEmpty)
        expect(store.data.nodeIDs(intersecting: CGRect(x: 10, y: -15, width: 170, height: 95)) == selection)
        store.moveNodes(selection, by: CGSize(width: 40, height: -10))

        let loaded = WorkspaceStore(url: url)
        expect(loaded.issue == nil)
        expect(loaded.data.node(goal.id)?.canvasFrame.origin == CGPoint(x: -60, y: -35))
        expect(loaded.data.node(event.id)?.canvasFrame.origin == CGPoint(x: 190, y: -10))
        expect(loaded.data.node(event.id)?.parentID == goal.id)
        expect(loaded.data.node(other.id) == other)
    }

    @MainActor
    func testCanvasNoteSurvivesEditsAndReload() {
        let url = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString)
            .appending(path: "workspace.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = WorkspaceStore(url: url)
        let legacyNote = Data("""
        {"id":"00000000-0000-0000-0000-000000000001","text":"","x":-40,"y":110}
        """.utf8)
        let note = require(try? JSONDecoder().decode(CanvasNote.self, from: legacyNote))
        expect(!note.isCollapsed)
        expect(store.change { $0.notes.append(note) })
        store.editNote(note.id, text: "随手记\n下一步")
        store.setNoteCollapsed(note.id, collapsed: true)

        let loaded = WorkspaceStore(url: url)
        let saved = require(loaded.data.notes.first)
        expect(saved.id == note.id)
        expect(saved.text == "随手记\n下一步")
        expect(saved.isCollapsed)
        expect(saved.x == note.x && saved.y == note.y)
        expect(loaded.data.nodes == store.data.nodes)
        expect(loaded.data.executions == store.data.executions)
        loaded.setNoteCollapsed(note.id, collapsed: false)
        let expanded = require(WorkspaceStore(url: url).data.notes.first)
        expect(!expanded.isCollapsed)
        expect(expanded.text == saved.text)
        expect(loaded.change { $0.notes.removeAll { $0.id == note.id } })
        expect(WorkspaceStore(url: url).data.notes.isEmpty)
    }

    private func makeEvent(_ name: String, parent: UUID? = nil) -> WorkspaceNode {
        WorkspaceNode(kind: .event, name: name, detail: "", parentID: parent, color: .amber, x: 0, y: 0)
    }
}
