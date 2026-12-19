import SwiftUI

struct RecordingView: View {
    let onFinished: (URL) -> Void
    let onCancel: () -> Void
    let onError: (String) -> Void

    @State private var recordingService = AudioRecordingService()
    @State private var didStart = false

    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()

            VStack(spacing: 8) {
                Spacer()

                Text("I'm listening")
                    .font(AppFonts.prompt)
                    .foregroundStyle(AppColors.textPrimary)

                Text("say whatever comes to mind")
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)

                WaveformView(state: .listening, audioLevel: recordingService.normalizedLevel)
                    .padding(.vertical, 12)

                Button {
                    recordingService.stopRecording()
                } label: {
                    Circle()
                        .fill(AppColors.accent)
                        .frame(width: 56, height: 56)
                        .overlay {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(AppColors.accentForeground)
                                .frame(width: 18, height: 18)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stop recording")

                Text(formatElapsed(recordingService.elapsedSeconds))
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
                    .monospacedDigit()

                Button("Cancel") {
                    recordingService.cancel()
                    onCancel()
                }
                .font(AppFonts.caption)
                .foregroundStyle(AppColors.textSecondary)
                .padding(.top, 8)

                Spacer()
            }
            .padding(.horizontal, 24)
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
