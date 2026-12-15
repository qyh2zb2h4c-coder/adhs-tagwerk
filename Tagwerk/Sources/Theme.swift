import SwiftUI
import UIKit

enum Theme {
    static let violet = Color(red: 0.42, green: 0.36, blue: 0.95)
    static let indigo = Color(red: 0.29, green: 0.25, blue: 0.78)
    static let mint = Color(red: 0.20, green: 0.78, blue: 0.62)
    static let coral = Color(red: 1.00, green: 0.42, blue: 0.42)
    static let amber = Color(red: 1.00, green: 0.71, blue: 0.24)
    static let sky = Color(red: 0.25, green: 0.66, blue: 0.98)
    static let pink = Color(red: 0.98, green: 0.45, blue: 0.72)

    static let routineColors: [Color] = [amber, indigo, mint, pink, sky, coral]

    static let heroGradient = LinearGradient(
        colors: [violet, Color(red: 0.62, green: 0.38, blue: 0.95)],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    static let successGradient = LinearGradient(
        colors: [mint, Color(red: 0.16, green: 0.68, blue: 0.84)],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    static let warmGradient = LinearGradient(
        colors: [amber, coral],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    static func background(_ scheme: ColorScheme) -> LinearGradient {
        if scheme == .dark {
            return LinearGradient(colors: [Color(red: 0.07, green: 0.06, blue: 0.14),
                                           Color(red: 0.11, green: 0.08, blue: 0.20)],
                                  startPoint: .top, endPoint: .bottom)
        }
        return LinearGradient(colors: [Color(red: 0.96, green: 0.95, blue: 1.0),
                                       Color(red: 1.0, green: 0.97, blue: 0.95)],
                              startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - Hintergrund

struct AppBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Theme.background(scheme)
            Circle()
                .fill(Theme.violet.opacity(scheme == .dark ? 0.25 : 0.12))
                .frame(width: 320, height: 320)
                .blur(radius: 60)
                .offset(x: -140, y: -300)
            Circle()
                .fill(Theme.pink.opacity(scheme == .dark ? 0.18 : 0.10))
                .frame(width: 280, height: 280)
                .blur(radius: 60)
                .offset(x: 160, y: 260)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Karte

struct CardModifier: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.white.opacity(0.15), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: 4)
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View { modifier(CardModifier(padding: padding)) }
}

// MARK: - Buttons

struct BigButtonStyle: ButtonStyle {
    var gradient: LinearGradient = Theme.heroGradient

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(gradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Theme.violet.opacity(0.35), radius: configuration.isPressed ? 4 : 10, x: 0, y: configuration.isPressed ? 2 : 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct SoftButtonStyle: ButtonStyle {
    var tint: Color = Theme.violet

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct Chip: View {
    let text: String
    var symbol: String? = nil
    var selected: Bool
    var tint: Color = Theme.violet
    var action: () -> Void

    var body: some View {
        Button(action: {
            Haptics.tap()
            action()
        }) {
            HStack(spacing: 4) {
                if let symbol { Image(systemName: symbol) }
                Text(text)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(selected ? Color.white : tint)
            .background(selected ? tint : tint.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct SectionHeader: View {
    let title: String
    var symbol: String? = nil
    var trailing: String? = nil

    var body: some View {
        HStack {
            if let symbol {
                Image(systemName: symbol).foregroundStyle(Theme.violet)
            }
            Text(title).font(.title3.bold())
            Spacer()
            if let trailing {
                Text(trailing).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Haptik

enum Haptics {
    @MainActor static var enabled: Bool { Store.shared.data.settings.hapticsOn }

    @MainActor static func tap() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    @MainActor static func success() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    @MainActor static func heavy() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }
}

// MARK: - Verzögert auf dem Main Actor ausführen

@MainActor
func runAfter(_ seconds: Double, _ action: @escaping @MainActor () -> Void) {
    Task { @MainActor in
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        action()
    }
}
