import SwiftUI
import HatcheryStore

// A purchase in the store, celebrated where it happened: the card pulses and its frame lights
// up, pixel sparkles burst from where the price was, "Owned" lands like a stamp, the phone
// gives a tap, and the star counters count down one star at a time. With Reduce Motion, it is
// just "Owned". The Android app does the same (ui/Celebrate.kt).

/// How long a purchase is celebrated, from the moment it was bought.
let celebrationSeconds = 0.9

extension AppModel {
    /// Whether `id` was bought only just now.
    func justBought(_ id: String) -> Bool {
        guard let bought, bought.id == id else { return false }
        return Date().timeIntervalSince(bought.at) < celebrationSeconds
    }
}

/// A store row's card: lit and pulsing for a moment once what it sells is bought.
struct CelebratedCard: ViewModifier {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false
    @State private var pulse = false
    @State private var taps = 0

    func body(content: Content) -> some View {
        content
            .pixelCard(on: lit, padding: 14)
            .scaleEffect(pulse ? 1.035 : 1)
            .sensoryFeedback(.success, trigger: taps)
            .task(id: model.bought?.at) {
                guard model.justBought(id) else { return }
                taps += 1
                lit = true
                if !reduceMotion {
                    withAnimation(.easeOut(duration: 0.15)) { pulse = true }
                    try? await Task.sleep(for: .seconds(0.15))
                    withAnimation(.easeIn(duration: 0.15)) { pulse = false }
                }
                try? await Task.sleep(for: .seconds(celebrationSeconds - 0.15))
                withAnimation(.easeOut(duration: 0.2)) { lit = false }
            }
    }
}

extension View {
    /// A store row's card, which celebrates when `id` is bought.
    func celebratedCard(_ id: String) -> some View { modifier(CelebratedCard(id: id)) }
}

/// "Owned": a stamp when it has just been bought, a quiet label after.
struct OwnedStamp: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stamp: CGFloat = 1
    @State private var burst: CGFloat = 1
    @State private var fresh = false

    var body: some View {
        Text(lang.t("game.owned"))
            .font(palette.pixel(12, weight: .semibold))
            .foregroundStyle(fresh ? palette.accent : palette.muted)
            .scaleEffect(1.8 - 0.8 * stamp)
            .opacity(Double(min(1, max(0, stamp))))
            .rotationEffect(.degrees(-10 * Double(1 - stamp)))
            .padding(.horizontal, 6)
            .background {
                SparkleBurst(t: burst)
                    .fill(palette.accent)
                    .opacity(Double(1 - burst))
                    .frame(width: 150, height: 90)
                    .allowsHitTesting(false)
            }
            // It appears at the moment of buying, in place of the price.
            .onAppear {
                guard model.justBought(id) else { return }
                fresh = true
                if !reduceMotion {
                    stamp = 0
                    burst = 0
                }
                Task { @MainActor in
                    if !reduceMotion {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.45)) { stamp = 1 }
                        withAnimation(.linear(duration: 0.7)) { burst = 1 }
                    }
                    try? await Task.sleep(for: .seconds(celebrationSeconds))
                    fresh = false
                }
            }
    }
}

/// Eight pixel sparkles flying out from the middle, in six held steps.
private struct SparkleBurst: Shape {
    var t: CGFloat

    var animatableData: CGFloat {
        get { t }
        set { t = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard t < 1 else { return path }
        let step = (t * 6).rounded(.down) / 6
        let u: CGFloat = 2
        let r = 14 + 22 * step
        for i in 0..<8 {
            let a = 2 * Double.pi * Double(i) / 8 + Double.pi / 8
            let cx = rect.midX + CGFloat(cos(a)) * r * 1.4
            let cy = rect.midY + CGFloat(sin(a)) * r * 0.8
            let arm: CGFloat = i % 2 == 0 ? 2.5 * u : 1.5 * u
            path.addRect(CGRect(x: cx - arm, y: cy - u / 2, width: arm * 2, height: u))
            path.addRect(CGRect(x: cx - u / 2, y: cy - arm, width: u, height: arm * 2))
        }
        return path
    }
}

/// A number of stars that counts to a new value one star at a time, rather than jumping.
struct CountedStars: View {
    let target: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Int?

    var body: some View {
        Text("\(shown ?? target)")
            .task(id: target) {
                var now = shown ?? target
                guard !reduceMotion else { shown = target; return }
                while now != target {
                    try? await Task.sleep(for: .milliseconds(90))
                    if Task.isCancelled { return }
                    now += target > now ? 1 : -1
                    shown = now
                }
            }
    }
}

/// Pixel sparkles bursting from a point, over and over: round a decoration just bought, on the
/// Pet tab. `reach` is how far out from the middle the thing it surrounds goes; `t` runs 0–1
/// through one burst, and moves in sixths, like the pixel art.
struct ArrivalSparkles: View {
    @Environment(\.palette) private var palette
    let reach: CGFloat
    let t: Double

    var body: some View {
        let side = (reach + 4 + 16 + 12) * 2
        Canvas { context, size in
            let step = (t * 6).rounded(.down) / 6
            let u: CGFloat = 3
            let e: CGFloat = 1
            let r = reach + 4 + 16 * step
            let alpha = 1 - step * 0.7
            let mid = CGPoint(x: size.width / 2, y: size.height / 2)
            for i in 0..<8 {
                let a = 2 * Double.pi * Double(i) / 8 + Double.pi / 8
                let x = mid.x + CGFloat(cos(a)) * r
                let y = mid.y + CGFloat(sin(a)) * r * 0.8
                let arm = i % 2 == 0 ? 2.5 * u : 1.5 * u
                let edge = Color.white.opacity(alpha)
                let fill = palette.accent.opacity(alpha)
                context.fill(Path(CGRect(x: x - arm - e, y: y - u / 2 - e, width: arm * 2 + 2 * e, height: u + 2 * e)), with: .color(edge))
                context.fill(Path(CGRect(x: x - u / 2 - e, y: y - arm - e, width: u + 2 * e, height: arm * 2 + 2 * e)), with: .color(edge))
                context.fill(Path(CGRect(x: x - arm, y: y - u / 2, width: arm * 2, height: u)), with: .color(fill))
                context.fill(Path(CGRect(x: x - u / 2, y: y - arm, width: u, height: arm * 2)), with: .color(fill))
            }
        }
        .frame(width: side, height: side)
    }
}
