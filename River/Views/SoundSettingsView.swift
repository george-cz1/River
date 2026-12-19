import SwiftUI

/// View for configuring transition sounds and haptics
struct SoundSettingsView: View {
    @State private var soundService = SoundService.shared
    @State private var selectedSound: TransitionSound
    @State private var hapticsEnabled: Bool

    init() {
        let service = SoundService.shared
        _selectedSound = State(initialValue: service.selectedSound)
        _hapticsEnabled = State(initialValue: service.hapticsEnabled)
    }

    var body: some View {
        List {
            Section("When a session ends") {
                ForEach(TransitionSound.allCases, id: \.self) { sound in
                    HStack {
                        Button {
                            selectedSound = sound
                            soundService.selectedSound = sound
                            soundService.play(sound)
                        } label: {
                            HStack {
                                Text(sound.displayName)
                                Spacer()
                                if selectedSound == sound {
                                    Image(systemName: "checkmark").font(.subheadline)
                                }
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(selectedSound == sound ? .isSelected : [])
                        if sound != .none {
                            Button { soundService.play(sound) } label: {
                                Image(systemName: "play").frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Preview \(sound.displayName)")
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Section {
                Toggle("Haptic feedback", isOn: $hapticsEnabled)
                    .onChange(of: hapticsEnabled) { _, enabled in
                        soundService.hapticsEnabled = enabled
                        if enabled { soundService.playHaptic() }
                    }
            }
        }
        .riverSettingsList()
        .navigationTitle("Sounds & haptics")
        .navigationBarTitleDisplayMode(.inline)
    }
}
