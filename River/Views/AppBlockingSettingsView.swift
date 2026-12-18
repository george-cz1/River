import SwiftUI
import FamilyControls

struct AppBlockingSettingsView: View {
    @State private var authService = AppBlockingAuthorizationService.shared
    @State private var blockingService = AppBlockingService.shared
    @State private var isPickerPresented = false
    @State private var showingTestSheet = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            if !authService.isAuthorized {
                VStack(alignment: .leading, spacing: 20) {
                    Text("A quieter focus session")
                        .font(.title2.weight(.light))
                    Text("Allow Screen Time access to choose which apps River blocks during focus.")
                        .foregroundStyle(.secondary)
                    Button("Allow Screen Time access") {
                        Task {
                            do { try await authService.requestAuthorization() }
                            catch { errorMessage = error.localizedDescription }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                }
                .padding(.vertical, 24)
                .listRowSeparator(.hidden)
            } else {
                Section {
                    Button {
                        isPickerPresented = true
                    } label: {
                        LabeledContent("Choose apps", value: "\(blockingService.selectedAppsCount) selected")
                    }
                    .disabled(showingTestSheet)
                    if blockingService.hasSelectedApps {
                        Button("Clear selection", role: .destructive) {
                            blockingService.selectedApps = FamilyActivitySelection()
                        }
                        .disabled(showingTestSheet)
                    }
                } footer: {
                    Text("Selected apps and categories are blocked while the focus timer runs.")
                }
                if blockingService.hasSelectedApps {
                    Section {
                        Button(showingTestSheet ? "Stop preview" : "Preview blocking") {
                            if showingTestSheet { stopPreview() }
                            else {
                                blockingService.enableBlocking()
                                showingTestSheet = blockingService.isBlocking
                            }
                        }
                        .disabled(blockingService.isBlocking && !showingTestSheet)
                    } footer: {
                        if showingTestSheet { Text("Try opening a selected app. Leaving this screen ends the preview.") }
                    }
                }
            }
        }
        .riverSettingsList()
        .navigationTitle("App blocking")
        .navigationBarTitleDisplayMode(.inline)
        .familyActivityPicker(isPresented: $isPickerPresented, selection: $blockingService.selectedApps)
        .onDisappear { stopPreview() }
        .alert("Screen Time access", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private func stopPreview() {
        guard showingTestSheet else { return }
        if !FocusTimerService.shared.isTimerRunning { blockingService.disableBlocking() }
        showingTestSheet = false
    }
}
