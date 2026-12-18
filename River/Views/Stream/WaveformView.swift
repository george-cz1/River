import SwiftUI

enum WaveformState {
    case idle, listening, processing
}

struct WaveformView: View {
    let state: WaveformState
    var audioLevel: CGFloat = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @GestureState private var contact: CGPoint?
    @State private var origin = Date()

    private var listening: Bool { state == .listening && !reduceMotion }
    private var active: Bool { state != .idle && scenePhase == .active }
    private var status: String {
        switch state {
        case .idle: ""
        case .listening: "Listening"
        case .processing: "Working on your thought"
        }
    }

    private var energy: CGFloat {
        guard state == .listening else { return 0 }
        return reduceMotion ? 0.45 : 0.08 + 0.92 * min(1, max(0, audioLevel))
    }

    var body: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width)
            let touch = listening ? contact : nil
            let position = min(1, max(0, (touch?.x ?? width / 2) / width))
            let lift = touch.map { min(26, max(-26, ($0.y - 60) * 0.55 - 12)) } ?? 0
            TimelineView(.animation(minimumInterval: listening ? 1 / 60.0 : 1 / 30.0,
                                    paused: reduceMotion || scenePhase != .active)) { timeline in
                let time = reduceMotion ? 0 : timeline.date.timeIntervalSince(origin)
                RiverRibbon(time: time, energy: energy, position: position, lift: lift,
                            activity: active ? 1 : 0)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: energy)
                    .animation(reduceMotion ? nil : .spring(duration: 0.36, bounce: 0.14), value: lift)
                    .animation(reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.2), value: active)
            }
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 0).updating($contact) { value, point, _ in
                if listening { point = value.location }
            })
        }
        .frame(height: 120)
        .allowsHitTesting(listening)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(status)
        .accessibilityHidden(!active)
    }
}

private struct RiverRibbon: View, Animatable {
    let time: Double
    var energy: CGFloat
    var position: CGFloat
    var lift: CGFloat
    var activity: CGFloat

    nonisolated var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(.init(activity, energy), .init(position, lift)) }
        set {
            activity = newValue.first.first
            energy = newValue.first.second
            position = newValue.second.first
            lift = newValue.second.second
        }
    }

    private static let spectrum = Gradient(colors: [
        .clear, Color(red: 0.13, green: 0.78, blue: 0.79),
        Color(red: 0.14, green: 0.56, blue: 1),
        Color(red: 0.35, green: 0.34, blue: 0.98),
        Color(red: 0.64, green: 0.40, blue: 0.95),
        Color(red: 0.97, green: 0.55, blue: 0.72), .clear
    ])

    var body: some View {
        Canvas { context, size in
            let ink = GraphicsContext.Shading.linearGradient(Self.spectrum, startPoint: .zero,
                                                            endPoint: CGPoint(x: size.width, y: 0))
            let phase = CGFloat(time) * 0.72
            // At rest the ribbon expands in place. Only the active wave travels.
            let breath = (1 - cos(phase * 1.35)) / 2
            let restingHeight = 3 + 6 * breath
            let restingSpread = 1.6 + 3 * breath
            let amplitude = 18 + 29 * energy + 2 * sin(phase * 0.83)
            for index in 0...24 {
                let strand = CGFloat(index - 12) / 12
                var path = Path()
                for step in 0...128 {
                    let progress = CGFloat(step) / 128
                    let angle = progress * .pi * 2
                    let envelope = sin(progress * .pi)
                    let resting = restingHeight * sin(angle * 1.35) + strand * restingSpread * sin(angle)
                    var offset = resting
                    if activity > 0 {
                        let distance = (progress - position) * 6
                        let bend = lift * exp(-distance * distance)
                        let crest = sin(angle * 1.35 - phase + strand * 0.98)
                        let fold = sin(angle * 2.15 + phase * 0.69 - strand * 0.72)
                        let ripple = sin(angle * 3.4 - phase * 2 + strand)
                        let wave = 0.69 * crest + 0.31 * fold + 0.16 * energy * ripple
                        let moving = amplitude * wave + bend * (1 + strand * 0.24)
                        offset += activity * (moving - resting)
                    }
                    let point = CGPoint(x: progress * size.width, y: size.height / 2 + envelope * offset)
                    if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
                var layer = context
                layer.opacity = Double(0.19 + 0.16 * abs(strand) + 0.1 * energy)
                layer.stroke(path, with: ink, lineWidth: 0.72)
            }
        }
    }
}
