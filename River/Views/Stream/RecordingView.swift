import SwiftUI

/// Voice capture surface: elapsed time, waveform, stop and cancel.
/// Starts recording on appear and reports the result via callbacks;
/// StreamView orchestrates the transcribe -> classify pipeline.
struct RecordingView: View {
    let onFinished: (URL) -> Void
    let onCancel: () -> Void
    let onError: (String) -> Void

    @State private var recordingService = AudioRecordingService()
    @State private var didStart = false

    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()

            VStack(spacing: 28) {
                Spacer()

                Text(formatElapsed(recordingService.elapsedSeconds))
                    .font(AppFonts.timerDisplay(size: 48))
                    .foregroundStyle(AppColors.sage)
                    .monospacedDigit()

                RecordingWaveformView(levels: recordingService.levels)
                    .frame(height: 60)
                    .padding(.horizontal, 28)

                Text("Tap to stop")
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)

                Button {
                    recordingService.stopRecording()
                } label: {
                    ZStack {
                        Circle()
                            .fill(AppColors.sageSoft)
                            .frame(width: 80, height: 80)
                        RoundedRectangle(cornerRadius: 8)
                            .fill(AppColors.sage)
                            .frame(width: 28, height: 28)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stop recording")

                Button("Cancel") {
                    recordingService.cancel()
                    onCancel()
                }
                .font(AppFonts.caption)
                .foregroundStyle(AppColors.textSecondary)

                Spacer()
            }
        }
        .task {
            guard !didStart else { return }
            didStart = true
            await start()
        }
        .onChange(of: finishedURL) { _, url in
            guard let url else { return }
            onFinished(url)
        }
        .onChange(of: failureMessage) { _, message in
            guard let message else { return }
            onError("Recording failed: \(message)")
        }
    }

    private var finishedURL: URL? {
        if case .finished(let url) = recordingService.state { return url }
        return nil
    }

    private var failureMessage: String? {
        if case .failed(let error) = recordingService.state { return error.localizedDescription }
        return nil
    }

    private func start() async {
        let granted = await recordingService.requestPermission()
        guard granted else {
            onError("Microphone access is required for voice capture. Enable it in Settings.")
            return
        }
        do {
            try recordingService.startRecording()
        } catch {
            onError("Could not start recording: \(error.localizedDescription)")
        }
    }

    private func formatElapsed(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Waveform

private struct RecordingWaveformView: View {
    let levels: [Float]

    var body: some View {
        Canvas { context, size in
            let count = levels.count
            guard count > 0 else { return }
            let spacing: CGFloat = 2
            let barWidth = (size.width - spacing * CGFloat(count - 1)) / CGFloat(count)

            for (i, level) in levels.enumerated() {
                let normalized = CGFloat(max(0.05, (level + 60) / 60))
                let barHeight = max(4, normalized * size.height)
                let x = CGFloat(i) * (barWidth + spacing)
                let y = (size.height - barHeight) / 2
                let rect = CGRect(x: x, y: y, width: barWidth, height: barHeight)
                context.fill(
                    Path(roundedRect: rect, cornerRadius: barWidth / 2),
                    with: .color(AppColors.sage.opacity(0.3 + Double(normalized) * 0.7))
                )
            }
        }
    }
}
