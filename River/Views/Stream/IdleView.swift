import SwiftUI

/// One composer stays mounted as Stream moves between a thought, a receipt and a question.
struct StreamComposer: View {
    @Binding var text: String
    @Binding var focused: Bool
    let answering: Bool
    let canSend: Bool
    let busy: Bool
    let recording: Bool
    let elapsed: TimeInterval
    let onSend: () -> Void
    let onRecord: () -> Void
    let onCancel: () -> Void
    let unblock: () -> Void
    @FocusState private var keyboard: Bool
    @State private var held = false

    var body: some View {
        VStack(spacing: 12) {
            Button {
                if held { held = false; return }
                onRecord()
            } label: {
                Circle().fill(AppColors.accent).frame(width: 56, height: 56)
                    .overlay {
                        Image(systemName: recording ? "stop.fill" : "mic.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(AppColors.accentForeground)
                    }
            }
            .buttonStyle(.plain)
            .disabled(!recording && (busy || !canSend || !text.isEmpty))
            .opacity(recording || (!busy && canSend && text.isEmpty) ? 1 : 0.4)
            .accessibilityLabel(recording ? "Stop recording" : "Start recording")
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.55).onEnded { _ in
                guard !recording, !busy, !answering, text.isEmpty else { return }
                held = true
                unblock()
                Task { try? await Task.sleep(for: .milliseconds(600)); held = false }
            })
            .onAppear { held = false }
            if recording {
                HStack {
                    Text(String(format: "%d:%02d", Int(elapsed) / 60, Int(elapsed) % 60))
                        .monospacedDigit()
                    Spacer()
                    Button("Cancel", action: onCancel).frame(minHeight: 44)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .frame(height: 50)
            } else {
                HStack(spacing: 8) {
                    TextField(answering ? "Type your answer" : "Type a thought", text: $text, axis: .vertical)
                        .accessibilityLabel(answering ? "Type your answer" : "Type a thought")
                        .focused($keyboard)
                        .font(AppFonts.body)
                        .lineLimit(1...3)
                        .disabled(busy)
                    if keyboard {
                        Button { keyboard = false } label: {
                            Image(systemName: "keyboard.chevron.compact.down")
                                .foregroundStyle(.secondary)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Hide keyboard")
                    }
                    if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button(action: onSend) {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: 29))
                                .frame(width: 44, height: 44)
                        }
                        .disabled(!canSend || busy)
                        .accessibilityLabel(answering ? "Send answer" : "Send thought")
                    }
                }
                .padding(.leading, 17)
                .padding(.trailing, 6)
                .padding(.vertical, 3)
                .frame(minHeight: 50)
                .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 25))
            }
        }
        .onChange(of: keyboard) { _, value in focused = value }
        .onChange(of: focused) { _, value in keyboard = value }
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
    }
}
