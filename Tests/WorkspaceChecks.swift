import Foundation

@main
struct WorkspaceChecks {
    @MainActor
    static func main() {
        let checks = Self()
        checks.testDescendantExecutionsAppearOnBothAncestorsAndOnceOnCalendar()
        checks.testFocusEnforcesTwoDistinctEventsPerLocalDay()
        checks.testCycleIsRejectedAndDeletingParentKeepsChildRecords()
        checks.testLocalReloadAndClearingExamplesPreserveUserRecords()
        checks.testDetachingAnEventPreservesItsSubtreeAndRecords()
        checks.testSelectingAndMovingSeveralNodes()
        print("6 workspace checks passed.")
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

    func testFocusEnforcesTwoDistinctEventsPerLocalDay() {
        let first = makeEvent("first")
        let second = makeEvent("second")
        let third = makeEvent("third")
        let goal = WorkspaceNode(kind: .goal, name: "goal", detail: "", color: .blue, x: 0, y: 0)
        let day = Date()
        let nextDay = require(Calendar.current.date(byAdding: .day, value: 1, to: day))
        var data = WorkspaceData(nodes: [first, second, third, goal])

        expect(data.setFocus(first.id, on: day))
        expect(!data.setFocus(first.id, on: day))
        expect(!data.setFocus(goal.id, on: day))
        expect(data.setFocus(second.id, on: day))
        expect(!data.setFocus(third.id, on: day))
        expect(data.focus(on: day) == [first.id, second.id])
        expect(data.focus(on: nextDay) == [])
        expect(data.setFocus(third.id, on: nextDay))
        data.removeFocus(first.id, on: day)
        expect(data.setFocus(third.id, on: day))
        expect(data.focus(on: day) == [second.id, third.id])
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

    private func makeEvent(_ name: String, parent: UUID? = nil) -> WorkspaceNode {
        WorkspaceNode(kind: .event, name: name, detail: "", parentID: parent, color: .amber, x: 0, y: 0)
    }
}
