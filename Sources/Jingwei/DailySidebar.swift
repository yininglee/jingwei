import SwiftUI

struct DailySidebar: View {
    let data: WorkspaceData
    let today: Date
    @Binding var choosingFocus: Bool
    let openNode: (UUID) -> Void
    let record: (UUID, Date) -> Void
    let openRecord: (Execution) -> Void
    let toggleFocusPin: (UUID) -> Void
    let removeFocus: (UUID) -> Void

    @State private var monthOffset = 0
    @State private var selectedDate = Date()

    private let days = ["一", "二", "三", "四", "五", "六", "日"]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)
    private var calendar: Calendar { .current }
    private var focus: [WorkspaceNode] { data.focus(on: today).compactMap { data.node($0) } }
    private var month: Date {
        let current = calendar.dateInterval(of: .month, for: today)?.start ?? today
        return calendar.date(byAdding: .month, value: monthOffset, to: current) ?? current
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                focusPanel(pendingIDs: Set(data.pendingFocus(on: today)))
                    .padding(.horizontal, 22)
                    .padding(.top, 25)
                    .padding(.bottom, 22)
                Rectangle().fill(Theme.line).frame(height: 1)
                calendarPanel
                    .padding(.horizontal, 22)
                    .padding(.top, 23)
                    .padding(.bottom, 25)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .background(Theme.panel)
        .onAppear { selectedDate = today }
        .onChange(of: dayKey(today)) { _, _ in
            if monthOffset == 0 { selectedDate = today }
        }
    }

    private func focusPanel(pendingIDs: Set<UUID>) -> some View {
        let planned = focus
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                KindBadge(icon: "sun.max", color: .amber, size: 31)
                Text("今日三件事").font(.system(size: 19, weight: .bold))
                Spacer()
                Text("\(planned.count) / \(WorkspaceData.focusLimit)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Theme.paper, in: Capsule())
            }
            Text(today.formatted(.dateTime.year().month(.defaultDigits).day().weekday(.wide).locale(Locale(identifier: "zh_CN"))))
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
                .padding(.bottom, 2)
            ForEach(0..<WorkspaceData.focusLimit, id: \.self) { index in
                if index < planned.count {
                    let node = planned[index]
                    focusRow(node, done: !pendingIDs.contains(node.id))
                } else {
                    emptyFocus
                }
            }
        }
    }

    private var emptyFocus: some View {
        Button { choosingFocus.toggle() } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus.circle")
                    .font(.system(size: 15, weight: .medium))
                Text("从画布添加事件").font(.system(size: 12, weight: .medium))
                Spacer()
                Image(systemName: "arrow.up.left").font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(choosingFocus ? Theme.blue : Theme.muted)
            .padding(.horizontal, 12)
            .frame(height: 43)
            .background(choosingFocus ? NodeColor.blue.tint : Theme.white, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(choosingFocus ? NodeColor.blue.border : Color(hex: 0xCBD3DF),
                                  style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func focusRow(_ node: WorkspaceNode, done: Bool) -> some View {
        let color = data.color(for: node)
        let isPinned = data.isFocusPinned(node.id)
        return HStack(spacing: 6) {
            Button { openNode(node.id) } label: {
                HStack(spacing: 8) {
                    KindBadge(icon: done ? "checkmark" : "square.stack", color: done ? .green : color, size: 27)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Text(node.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                            if isPinned {
                                Image(systemName: "pin.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Theme.blue)
                                    .help("已固定，每天显示")
                                    .accessibilityLabel("已固定")
                            }
                        }
                        Text(done ? "今日已执行" : "待记录")
                            .font(.system(size: 10))
                            .foregroundStyle(done ? Theme.green : Theme.muted)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            IconButton(icon: "plus.square", label: "记录执行") { record(node.id, today) }
            Menu {
                Button("查看事件") { openNode(node.id) }
                Button(isPinned ? "取消固定" : "固定") { toggleFocusPin(node.id) }
                Button(isPinned ? "取消固定并移出" : "移出今日三件事") { removeFocus(node.id) }
            } label: {
                Image(systemName: "ellipsis").frame(width: 22, height: 23)
                    .foregroundStyle(Theme.muted)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("今日事件选项")
        }
        .padding(.horizontal, 8)
        .frame(height: 43)
        .framedSurface()
    }

    private var calendarPanel: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 8) {
                KindBadge(icon: "calendar", color: .blue, size: 31)
                Text("执行日历").font(.system(size: 19, weight: .bold))
                Spacer()
                Button {
                    monthOffset = 0
                    selectedDate = today
                } label: {
                    Text("今天")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .framedSurface(radius: 6)
                }
                .buttonStyle(.plain)
            }
            VStack(spacing: 6) {
                HStack(spacing: 3) {
                    Text(month.formatted(.dateTime.year().month(.defaultDigits).locale(Locale(identifier: "zh_CN"))))
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    IconButton(icon: "chevron.left", label: "上个月") { changeMonth(-1) }
                    IconButton(icon: "chevron.right", label: "下个月") { changeMonth(1) }
                }
                LazyVGrid(columns: columns, spacing: 3) {
                    ForEach(days, id: \.self) { day in
                        Text(day)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity).frame(height: 22)
                    }
                    ForEach(monthGrid, id: \.self) { day in
                        dayCell(day)
                    }
                }
            }
            .padding(10)
            .framedSurface(radius: 9)
            dayDetails
        }
    }

    private var monthGrid: [Date] {
        let leading = (calendar.component(.weekday, from: month) + 5) % 7
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        let cells = max(35, (leading + count + 6) / 7 * 7)
        return (0..<cells).compactMap { calendar.date(byAdding: .day, value: $0 - leading, to: month) }
    }

    private func pendingEvents(on day: Date) -> [WorkspaceNode] {
        guard calendar.compare(day, to: today, toGranularity: .day) != .orderedDescending else { return [] }
        return data.pendingFocus(on: day).compactMap { data.node($0) }
    }

    private func dayCell(_ day: Date) -> some View {
        let isToday = calendar.isDate(day, inSameDayAs: today)
        let isSelected = calendar.isDate(day, inSameDayAs: selectedDate)
        let inMonth = calendar.isDate(day, equalTo: month, toGranularity: .month)
        let records = data.records(on: day)
        let pending = pendingEvents(on: day)
        let summary = daySummary(executed: records.count, pending: pending.count)
        return Button {
            if !inMonth {
                monthOffset += day < month ? -1 : 1
            }
            selectedDate = day
        } label: {
            VStack(spacing: 2) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.system(size: 12, weight: isSelected || isToday ? .semibold : .regular).monospacedDigit())
                HStack(spacing: 1.5) {
                    ForEach(records.prefix(3)) { item in
                        Circle()
                            .fill(isSelected ? Theme.white : data.node(item.eventID).map { data.color(for: $0).ink } ?? Theme.blue)
                            .frame(width: 4, height: 4)
                    }
                    ForEach(pending) { node in
                        Circle()
                            .strokeBorder(isSelected ? Theme.white : data.color(for: node).ink, lineWidth: 1)
                            .frame(width: 4, height: 4)
                    }
                }
                .frame(height: 4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 32)
            .foregroundStyle(isSelected ? Theme.white : isToday ? Theme.blue : inMonth ? Theme.ink : Theme.muted.opacity(0.68))
            .background(isSelected ? Theme.blue : isToday ? NodeColor.blue.tint : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(formattedDay(day))，\(summary)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help("\(formattedDay(day)) · \(summary)")
    }

    private func daySummary(executed: Int, pending: Int) -> String {
        let executionCount = "\(executed) 条执行"
        return pending == 0 ? executionCount : "\(executionCount) · \(pending) 件待记录"
    }

    private var dayDetails: some View {
        let records = data.records(on: selectedDate)
        let pending = pendingEvents(on: selectedDate)
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(formattedDay(selectedDate)).font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(daySummary(executed: records.count, pending: pending.count))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.muted)
            }
            if records.isEmpty && pending.isEmpty {
                HStack(spacing: 7) {
                    Image(systemName: "clock")
                    Text("当天暂无执行记录")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .font(.system(size: 11))
                .foregroundStyle(Theme.muted)
                .framedSurface(Theme.paper)
            }
            ForEach(records) { execution in
                if let event = data.node(execution.eventID) {
                    Button { openRecord(execution) } label: {
                        HStack(spacing: 9) {
                            KindBadge(icon: "checkmark", color: data.color(for: event), size: 25)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(event.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                                if !execution.detail.isEmpty {
                                    Text(execution.detail)
                                        .font(.system(size: 10))
                                        .foregroundStyle(Theme.muted)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            Text(execution.date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "zh_CN"))))
                                .font(.system(size: 10).monospacedDigit())
                                .foregroundStyle(Theme.muted)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(Theme.quiet)
                        }
                        .padding(8)
                        .framedSurface()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            ForEach(pending) { event in
                pendingRow(event, on: selectedDate)
            }
        }
    }

    private func pendingRow(_ event: WorkspaceNode, on day: Date) -> some View {
        Button { record(event.id, day) } label: {
            HStack(spacing: 9) {
                KindBadge(icon: "clock", color: .amber, size: 25)
                VStack(alignment: .leading, spacing: 3) {
                    Text(event.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    Text("待记录")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(NodeColor.amber.ink)
                }
                Spacer(minLength: 0)
                Image(systemName: "plus.square")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(NodeColor.amber.ink)
            }
            .padding(8)
            .framedSurface(Theme.white, border: NodeColor.amber.border)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(event.name)，待记录")
        .accessibilityHint("记录执行")
        .help("记录执行")
    }

    private func changeMonth(_ offset: Int) {
        monthOffset += offset
        selectedDate = monthOffset == 0 ? today : month
    }
}
