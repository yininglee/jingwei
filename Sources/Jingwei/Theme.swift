import SwiftUI

enum Theme {
    static let paper = Color(hex: 0xF7F8FA)
    static let panel = Color(hex: 0xFDFDFE)
    static let white = Color(hex: 0xFFFFFF)
    static let ink = Color(hex: 0x192134)
    static let muted = Color(hex: 0x626D80)
    static let quiet = Color(hex: 0x69768B)
    static let line = Color(hex: 0xE1E5EB)
    static let blue = Color(hex: 0x2858D6)
    static let green = Color(hex: 0x267856)
    static let red = Color(hex: 0xA52C37)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 255) / 255,
            green: Double((hex >> 8) & 255) / 255,
            blue: Double(hex & 255) / 255
        )
    }
}

extension NodeColor {
    var ink: Color {
        switch self {
        case .blue: Theme.blue
        case .green: Theme.green
        case .amber: Color(hex: 0x9B5C14)
        case .slate: Color(hex: 0x566983)
        }
    }

    var tint: Color {
        switch self {
        case .blue: Color(hex: 0xEBF0FF)
        case .green: Color(hex: 0xEAF5EF)
        case .amber: Color(hex: 0xFCF2E4)
        case .slate: Color(hex: 0xEDF0F5)
        }
    }

    var border: Color {
        switch self {
        case .blue: Color(hex: 0xC1CFF6)
        case .green: Color(hex: 0xC5E1D1)
        case .amber: Color(hex: 0xE9D4B6)
        case .slate: Color(hex: 0xD4DCE9)
        }
    }
}

extension View {
    func framedSurface(_ fill: Color = Theme.white, border: Color = Theme.line, radius: CGFloat = 8) -> some View {
        background(fill, in: RoundedRectangle(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(border, lineWidth: 1).allowsHitTesting(false) }
    }
}

struct ActionStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 12)
            .frame(height: 32)
            .foregroundStyle(prominent ? Theme.white : Theme.ink)
            .framedSurface(prominent ? Theme.blue : Theme.white, border: prominent ? Theme.blue : Theme.line)
            .opacity(configuration.isPressed ? 0.76 : 1)
    }
}

struct IconButton: View {
    var icon: String
    var label: String
    var active = false
    var size: CGFloat = 27
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: size, height: size)
                .background(active ? NodeColor.blue.tint : hovering ? Theme.paper : .clear, in: RoundedRectangle(cornerRadius: 6))
                .foregroundStyle(active ? Theme.blue : Theme.muted)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

struct KindBadge: View {
    var icon: String
    var color: NodeColor
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.49, weight: .semibold))
            .foregroundStyle(color.ink)
            .frame(width: size, height: size)
            .background(color.tint, in: RoundedRectangle(cornerRadius: size * 0.24))
            .accessibilityHidden(true)
    }
}

func formattedDay(_ date: Date) -> String {
    date.formatted(.dateTime.month(.defaultDigits).day().weekday(.wide).locale(Locale(identifier: "zh_CN")))
}

func formattedTimestamp(_ date: Date) -> String {
    date.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "zh_CN")))
}
