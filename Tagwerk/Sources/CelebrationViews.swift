import SwiftUI

struct CelebrationToast: View {
    @Environment(Store.self) private var store
    @State private var visible: Celebration? = nil

    var body: some View {
        ZStack {
            if let c = visible {
                HStack(spacing: 12) {
                    Text(c.big ? "🎉" : "✨").font(.title2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.title).font(.subheadline.weight(.bold))
                        if c.xp > 0 {
                            Text("+\(c.xp) XP").font(.caption.weight(.heavy)).foregroundStyle(Theme.mint)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(.thickMaterial, in: Capsule())
                .overlay(Capsule().stroke(Theme.violet.opacity(0.3), lineWidth: 1))
                .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
                .padding(.horizontal, 24)
                .transition(.move(edge: .top).combined(with: .opacity))
                .id(c.id)
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.75), value: visible)
        .onChange(of: store.celebration) { _, newValue in
            guard let newValue else { return }
            visible = newValue
            let id = newValue.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                if visible?.id == id {
                    visible = nil
                    store.celebration = nil
                }
            }
        }
    }
}

struct ConfettiView: View {
    let trigger: Int

    @State private var pieces: [Piece] = []
    @State private var animate = false

    struct Piece: Identifiable {
        let id = UUID()
        let x: CGFloat
        let delay: Double
        let color: Color
        let size: CGFloat
        let spin: Double
        let drift: CGFloat
        let isCircle: Bool
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(pieces) { p in
                    Group {
                        if p.isCircle {
                            Circle().fill(p.color)
                        } else {
                            RoundedRectangle(cornerRadius: 2).fill(p.color)
                        }
                    }
                    .frame(width: p.size, height: p.isCircle ? p.size : p.size * 0.45)
                    .rotationEffect(.degrees(animate ? p.spin : 0))
                    .rotation3DEffect(.degrees(animate ? p.spin * 1.5 : 0), axis: (x: 1, y: 0, z: 0))
                    .position(x: p.x * geo.size.width + (animate ? p.drift : 0),
                              y: animate ? geo.size.height + 40 : -30)
                    .animation(.easeIn(duration: 2.2).delay(p.delay), value: animate)
                }
            }
        }
        .ignoresSafeArea()
        .onChange(of: trigger) { _, _ in fire() }
    }

    private func fire() {
        let colors: [Color] = [Theme.violet, Theme.mint, Theme.coral, Theme.amber, Theme.sky, Theme.pink]
        animate = false
        pieces = (0..<70).map { _ in
            Piece(x: CGFloat.random(in: 0...1),
                  delay: Double.random(in: 0...0.5),
                  color: colors.randomElement()!,
                  size: CGFloat.random(in: 7...13),
                  spin: Double.random(in: 180...900),
                  drift: CGFloat.random(in: -80...80),
                  isCircle: Bool.random())
        }
        DispatchQueue.main.async {
            animate = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) {
            pieces = []
            animate = false
        }
    }
}

// MARK: - Visueller Timer (Time-Timer-Prinzip gegen "Zeitblindheit")

struct PieSlice: Shape {
    var fraction: Double

    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        guard fraction > 0 else { return p }
        p.move(to: center)
        p.addArc(center: center, radius: r,
                 startAngle: .degrees(-90),
                 endAngle: .degrees(-90 + 360 * min(1, fraction)),
                 clockwise: false)
        p.closeSubpath()
        return p
    }
}

struct VisualTimer: View {
    var fraction: Double
    var label: String
    var sublabel: String? = nil
    var color: Color = Theme.coral

    var body: some View {
        ZStack {
            Circle().fill(color.opacity(0.10))
            // Minutenstriche
            ForEach(0..<12, id: \.self) { i in
                Capsule()
                    .fill(Color.secondary.opacity(0.35))
                    .frame(width: 3, height: i % 3 == 0 ? 14 : 8)
                    .offset(y: -1)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .rotationEffect(.degrees(Double(i) * 30))
            }
            .padding(6)
            PieSlice(fraction: fraction)
                .fill(LinearGradient(colors: [color, color.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                .padding(22)
                .animation(.linear(duration: 1), value: fraction)
            Circle()
                .fill(.regularMaterial)
                .frame(width: 130, height: 130)
                .shadow(color: .black.opacity(0.1), radius: 8)
            VStack(spacing: 2) {
                Text(label)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .monospacedDigit()
                if let sublabel {
                    Text(sublabel).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

// MARK: - Fortschrittsring

struct ProgressRing: View {
    var progress: Double
    var color: Color = Theme.violet
    var lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.8), value: progress)
        }
    }
}
