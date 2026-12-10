import SwiftUI

enum WaveformState {
    case idle, listening, processing
}

struct WaveformView: View {
    let state: WaveformState
    var audioLevel: CGFloat = 0

    @State private var currentAmplitude: CGFloat = 12
    @State private var currentSpeed: CGFloat = 0.4
    @State private var currentSpread: CGFloat = 3.5
    @State private var currentLineWidth: CGFloat = 1.0
    @State private var currentOpacity: CGFloat = 0.40

    private static let strandCount = 7
    private static let seeds: [(freq1: CGFloat, freq2: CGFloat, freq3: CGFloat, phase: CGFloat)] = [
        (2.2, 1.1, 3.5, 0.0),
        (2.0, 1.3, 3.1, 0.9),
        (2.4, 0.9, 3.8, 1.7),
        (1.8, 1.5, 2.9, 2.6),
        (2.6, 1.0, 3.3, 3.4),
        (2.1, 1.4, 3.6, 4.3),
        (2.3, 1.2, 3.0, 5.1),
    ]

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let time = CGFloat(timeline.date.timeIntervalSinceReferenceDate)
                let midY = size.height / 2
                let w = size.width
                let speed = currentSpeed
                let amp = currentAmplitude
                let spread = currentSpread
                let steps = 120

                for i in 0..<Self.strandCount {
                    let fi = CGFloat(i)
                    let seed = Self.seeds[i]
                    let strandNorm = (fi / CGFloat(Self.strandCount - 1)) * 2 - 1

                    var path = Path()

                    for step in 0...steps {
                        let t = CGFloat(step) / CGFloat(steps)
                        let x = t * w

                        let wave1 = sin(t * .pi * seed.freq1 + time * speed + seed.phase) * amp
                        let wave2 = sin(t * .pi * seed.freq2 + time * speed * 0.7 - seed.phase * 0.5) * amp * 0.4
                        let wave3 = sin(t * .pi * seed.freq3 + time * speed * 1.3 + seed.phase * 1.2) * amp * 0.15

                        let warp = plasmaRandom(t * 5.0 + time * speed * 0.08 + fi * 2.0) * amp * 0.2

                        let waveY = wave1 + wave2 + wave3 + warp

                        let ribbonOffset = strandNorm * spread

                        let y = midY + waveY + ribbonOffset

                        if step == 0 {
                            path.move(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }

                    let strandOpacity = currentOpacity + 0.08 * sin(time * (0.5 + fi * 0.15))
                    let strandWidth = currentLineWidth * (0.9 + 0.2 * sin(time * (0.4 + fi * 0.1)))

                    let colorT = fi / CGFloat(Self.strandCount - 1)
                    let r = 0.22 + colorT * 0.20
                    let g = 0.50 - colorT * 0.10
                    let b = 0.88 - colorT * 0.06

                    let color = Color(red: r, green: g, blue: b).opacity(strandOpacity)
                    context.stroke(path, with: .color(color), lineWidth: strandWidth)
                }
            }
        }
        .frame(height: 120)
        .onChange(of: state) {
            updateTargets()
        }
        .onChange(of: audioLevel) {
            if state == .listening {
                let boost = audioLevel * 20
                withAnimation(.linear(duration: 0.05)) {
                    currentAmplitude = 30 + boost
                }
            }
        }
        .onAppear {
            applyTargetsImmediately()
        }
    }

    private func plasmaRandom(_ t: CGFloat) -> CGFloat {
        (cos(t) + cos(t * 1.3 + 1.3) + cos(t * 1.4 + 1.4)) / 3.0
    }

    private func updateTargets() {
        let (amp, speed, spread, lw, op) = targets(for: state)
        withAnimation(.easeInOut(duration: 0.6)) {
            currentAmplitude = amp
            currentSpeed = speed
            currentSpread = spread
            currentLineWidth = lw
            currentOpacity = op
        }
    }

    private func applyTargetsImmediately() {
        let (amp, speed, spread, lw, op) = targets(for: state)
        currentAmplitude = amp
        currentSpeed = speed
        currentSpread = spread
        currentLineWidth = lw
        currentOpacity = op
    }

    private func targets(for state: WaveformState) -> (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat) {
        switch state {
        case .idle:
            return (12, 0.4, 3.5, 1.0, 0.40)
        case .listening:
            return (35, 1.0, 8.0, 1.6, 0.55)
        case .processing:
            return (20, 0.6, 5.0, 1.2, 0.45)
        }
    }
}
