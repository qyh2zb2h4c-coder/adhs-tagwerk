import SwiftUI
import UIKit

/// Farben und Bausteine wie in der Design-Vorschau.
enum TW {
    static let ink = Color(hex: 0x14161C)
    static let ink2 = Color(hex: 0x1C1E24)
    static let muted = Color(hex: 0x5D6270)
    static let orange = Color(hex: 0xFF7A2A)
    static let orangeDark = Color(hex: 0xC2410C)
    static let orangeSoft = Color(hex: 0xFFF1E6)
    static let orangeTag = Color(hex: 0xFFE2CC)
    static let orangeTagText = Color(hex: 0x8A2C05)
    static let line = Color(hex: 0xEEF0F3)
    static let chip = Color(hex: 0xE3E6EB)
    static let bar = Color(hex: 0xD3D7DE)
    static let bg = Color(hex: 0xF4F5F7)
    static let card = Color.white
    static let blue = Color(hex: 0x5B7FE0)
    static let blueSoft = Color(hex: 0xDCE7FF)
    static let violet = Color(hex: 0x7C5CFF)
    static let green = Color(hex: 0x1F5E33)
    static let greenSoft = Color(hex: 0xE3F3E8)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

struct CardStyle: ViewModifier {
    var fill: Color = TW.card
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

extension View {
    func card(_ fill: Color = TW.card, padding: CGFloat = 16) -> some View {
        modifier(CardStyle(fill: fill, padding: padding))
    }
}

struct BigButton: View {
    var title: String
    var systemImage: String? = nil
    var fill: Color = TW.orange
    var fg: Color = TW.ink
    var action: () -> Void
    var body: some View {
        Button(action: {
            Haptics.tap()
            action()
        }) {
            HStack(spacing: 8) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(.system(size: 17, weight: .heavy))
            .foregroundStyle(fg)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct Pill: View {
    var text: String
    var bg: Color = TW.chip
    var fg: Color = TW.ink
    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(fg)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(bg, in: Capsule())
    }
}

struct SectionTitle: View {
    var text: String
    var trailing: String? = nil
    var body: some View {
        HStack {
            Text(text).font(.system(size: 13, weight: .heavy)).foregroundStyle(TW.muted).textCase(.uppercase)
            Spacer()
            if let trailing { Text(trailing).font(.system(size: 13, weight: .semibold)).foregroundStyle(TW.muted) }
        }
        .padding(.horizontal, 4)
    }
}

struct ScreenHeader: View {
    var kicker: String
    var title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(kicker).font(.system(size: 14, weight: .semibold)).foregroundStyle(TW.muted)
            Text(title).font(.system(size: 34, weight: .heavy)).foregroundStyle(TW.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Fortschrittsbalken in Segmenten, wie bei der Checkliste in der Vorschau.
struct SegmentBar: View {
    var total: Int
    var done: Int
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<max(total, 1), id: \.self) { i in
                Capsule().fill(i < done ? TW.orange : TW.bar).frame(height: 6)
            }
        }
    }
}

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func warn() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}

/// Kopfzeile der Pflicht-Planung mit „Später“, ohne die Überschrift zu verdecken.
struct PlanningTopBar: View {
    var title: String
    var onLater: () -> Void
    var body: some View {
        HStack {
            Button(action: onLater) {
                Text("Später").font(.subheadline.weight(.bold)).foregroundStyle(TW.ink)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(TW.card, in: Capsule())
            }
            .buttonStyle(.plain)
            Spacer()
            Text(title).font(.subheadline.weight(.bold)).foregroundStyle(TW.muted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(TW.bg)
    }
}

extension String {
    var lowercasedFirst: String {
        guard let f = first else { return self }
        return String(f).lowercased() + dropFirst()
    }
}
