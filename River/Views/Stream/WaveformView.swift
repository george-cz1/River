import SwiftUI

enum WaveformState {
    case idle, listening, processing
}

struct WaveformView: View {
    let state: WaveformState
    var audioLevel: CGFloat = 0

    @State private var currentAmplitude: CGFloat = 5
    @State private var currentSpeed: CGFloat = 0.25
    @State private var currentOpacityLow: CGFloat = 0.12
    @State private var currentOpacityHigh: CGFloat = 0.30
    @State private var currentLineWidth: CGFloat = 0.7

    private static let strands: [(r: Double, g: Double, b: Double, seed: Double)] = [
        (45, 190, 170, 0.0),
        (70, 170, 200, 17.3),
        (90, 155, 215, 31.7),
        (130, 140, 200, 42.1),
        (170, 130, 180, 56.9),
        (200, 150, 140, 73.4),
        (55, 180, 185, 89.2),
    ]

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let midY = size.height / 2

                for (i, strand) in Self.strands.enumerated() {
                    let strandTime = time * currentSpeed + strand.seed
                    let fi = CGFloat(i)
                    let strandOpacity = currentOpacityLow + (currentOpacityHigh - currentOpacityLow) * (0.5 + 0.5 * sin(time * (0.7 + fi * 0.13)))
                    let strandWidth = currentLineWidth * (0.85 + 0.3 * sin(time * (0.5 + fi * 0.11)))
                    let verticalOffset = (fi - 3) * 2.5

                    var path = Path()
                    let steps = 60
                    for step in 0...steps {
                        let x = CGFloat(step) / CGFloat(steps) * size.width
                        let nx = x / size.width * 2 - 1
                        let envelope = exp(-nx * nx * 2.2)

                        let noiseVal = fbm(x: Double(x) * 0.008 + strandTime, octaves: 4)

                        var amp = currentAmplitude
                        if state == .listening {
                            let pulse = 1.0 + audioLevel * 0.6 * sin(CGFloat(time) * 4.2 + fi * 0.5)
                            amp *= pulse
                        }

                        let y = midY + (CGFloat(noiseVal) * amp * envelope) + verticalOffset

                        if step == 0 {
                            path.move(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }

                    let color = Color(
                        red: strand.r / 255,
                        green: strand.g / 255,
                        blue: strand.b / 255
                    ).opacity(strandOpacity)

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
                let boost = audioLevel * 25
                withAnimation(.linear(duration: 0.05)) {
                    currentAmplitude = 15 + boost
                }
            }
        }
        .onAppear {
            applyTargetsImmediately()
        }
    }

    private func updateTargets() {
        let (amp, speed, opLow, opHigh, lw) = targets(for: state)
        withAnimation(.linear(duration: 0.6)) {
            currentAmplitude = amp
            currentSpeed = speed
            currentOpacityLow = opLow
            currentOpacityHigh = opHigh
            currentLineWidth = lw
        }
    }

    private func applyTargetsImmediately() {
        let (amp, speed, opLow, opHigh, lw) = targets(for: state)
        currentAmplitude = amp
        currentSpeed = speed
        currentOpacityLow = opLow
        currentOpacityHigh = opHigh
        currentLineWidth = lw
    }

    private func targets(for state: WaveformState) -> (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat) {
        switch state {
        case .idle:
            return (5, 0.25, 0.12, 0.30, 0.7)
        case .listening:
            return (28, 1.4, 0.28, 0.60, 1.5)
        case .processing:
            return (11, 0.5, 0.18, 0.35, 0.9)
        }
    }
}

private func fbm(x: Double, octaves: Int) -> Double {
    var value = 0.0
    var amplitude = 1.0
    var frequency = 1.0
    for _ in 0..<octaves {
        value += amplitude * noise1D(x * frequency)
        amplitude *= 0.5
        frequency *= 2.0
    }
    return value
}

private func noise1D(_ x: Double) -> Double {
    let xi = Int(floor(x)) & 255
    let xf = x - floor(x)
    let u = xf * xf * (3 - 2 * xf)
    let a = hash(xi)
    let b = hash(xi + 1)
    return lerp(a, b, u)
}

private func hash(_ n: Int) -> Double {
    var x = UInt32(bitPattern: Int32(n &* 1_087_903 &+ 4_321))
    x ^= x >> 16
    x &*= 0x45d9f3b
    x ^= x >> 16
    return Double(x & 0x7FFF_FFFF) / Double(0x7FFF_FFFF) * 2 - 1
}

private func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
    a + (b - a) * t
}
