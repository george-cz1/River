import SwiftUI

struct DurationPickerSheet: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let presets: [Int]
    @Environment(\.dismiss) private var dismiss
    @State private var minutes: Int

    init(label: String, value: Binding<Int>, range: ClosedRange<Int>, presets: [Int]) {
        self.label = label
        self._value = value
        self.range = range
        self.presets = presets
        _minutes = State(initialValue: value.wrappedValue / 60)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Picker(label, selection: $minutes) {
                        ForEach(range, id: \.self) { minute in
                            Text("\(minute) min").tag(minute)
                        }
                    }
                    .pickerStyle(.wheel)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 62))]) {
                        ForEach(presets, id: \.self) { preset in
                            Button {
                                minutes = preset
                            } label: {
                                Text("\(preset)")
                                    .frame(minWidth: 52, minHeight: 44)
                                    .foregroundStyle(minutes == preset ? AppColors.accentForeground : AppColors.textPrimary)
                                    .background(minutes == preset ? AppColors.accent : Color.clear, in: Capsule())
                            }
                            .accessibilityLabel("\(preset) minutes")
                            .accessibilityAddTraits(minutes == preset ? .isSelected : [])
                        }
                    }
                }
                .padding(24)
            }
            .background(AppColors.background)
            .navigationTitle(label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { value = minutes * 60; dismiss() }
                }
            }
        }
        .tint(AppColors.accent)
        .presentationDetents([.medium, .large])
    }
}
