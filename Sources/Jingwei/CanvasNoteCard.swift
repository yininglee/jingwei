import SwiftUI

enum CanvasNotesLayout {
    static let cardSize = CGSize(width: 204, height: 154)
    static let collapsedHeight: CGFloat = 34
    static let spacing: CGFloat = 10
    static let top: CGFloat = 76
    static let trailing: CGFloat = 25

    static func inspectorTrailing(hasNotes: Bool) -> CGFloat {
        hasNotes ? trailing + cardSize.width + 12 : 18
    }

    static func height(isCollapsed: Bool) -> CGFloat {
        isCollapsed ? collapsedHeight : cardSize.height
    }

    static func frame(notes: [CanvasNote], in viewport: CGSize) -> CGRect {
        let contentHeight = notes.reduce(CGFloat.zero) { $0 + height(isCollapsed: $1.isCollapsed) }
            + CGFloat(max(0, notes.count - 1)) * spacing
        let availableHeight = max(0, viewport.height - top - 124)
        return CGRect(x: viewport.width - trailing - cardSize.width, y: top,
                      width: cardSize.width, height: min(contentHeight, availableHeight))
    }
}

struct CanvasNoteCard: View {
    let id: UUID
    @Binding var text: String
    let isCollapsed: Bool
    let focus: FocusState<UUID?>.Binding
    let toggleCollapsed: () -> Void
    let remove: () -> Void
    @State private var confirmingRemoval = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if !isCollapsed {
                TextEditor(text: $text)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink)
                    .scrollContentBackground(.hidden)
                    .focused(focus, equals: id)
                    .accessibilityLabel("便签内容")
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("写点什么…")
                                .font(.system(size: 13))
                                .foregroundStyle(NodeColor.amber.ink)
                                .padding(.leading, 5)
                                .padding(.top, 1)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.bottom, 9)
            }
        }
        .frame(width: CanvasNotesLayout.cardSize.width, height: CanvasNotesLayout.height(isCollapsed: isCollapsed))
        .framedSurface(Color(hex: 0xFFF4D4), border: focus.wrappedValue == id ? NodeColor.amber.ink : NodeColor.amber.border)
        .shadow(color: Theme.ink.opacity(0.10), radius: 6, y: 3)
        .confirmationDialog("删除这张便签？", isPresented: $confirmingRemoval, titleVisibility: .visible) {
            Button("删除便签", role: .destructive, action: remove)
        }
    }

    private var preview: String {
        text.split(whereSeparator: \.isNewline).lazy
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "空白便签"
    }

    private var header: some View {
        let label = isCollapsed ? "展开便签" : "收起便签"
        let height = isCollapsed ? CanvasNotesLayout.collapsedHeight : 30
        return HStack(spacing: 4) {
            Button {
                if !isCollapsed && focus.wrappedValue == id { focus.wrappedValue = nil }
                toggleCollapsed()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(NodeColor.amber.ink)
                        .frame(width: 10)
                    if isCollapsed {
                        Text(preview)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                    } else {
                        Image(systemName: "note.text")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(NodeColor.amber.ink)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 10)
                .frame(height: height)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(label)
            .accessibilityLabel(label)
            .accessibilityValue(isCollapsed ? preview : "")

            Menu {
                Button("删除便签…", role: .destructive) { confirmingRemoval = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 22, height: 23)
                    .foregroundStyle(NodeColor.amber.ink)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .padding(.trailing, 6)
            .accessibilityLabel("便签选项")
        }
        .frame(height: height)
    }
}
