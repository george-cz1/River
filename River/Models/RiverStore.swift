import SwiftData
import SwiftUI

// Written in the same save as a capture’s items. Independent of item deletion or undo.
@Model
final class CaptureImport {
    var id: UUID = UUID()
    init(id: UUID) { self.id = id }
}

@MainActor @Observable
final class RiverStore {
    private(set) var container: ModelContainer?

    init() { open() }

    func open() {
        guard container == nil else { return }
        let schema = Schema([FocusTask.self, DeletedTask.self, SessionRecord.self, JournalEntry.self, CaptureImport.self, Project.self])
        #if DEBUG
        if CloudSettingsManager.localTest {
            let test = ModelConfiguration("RiverLocalTest", schema: schema, groupContainer: .none, cloudKitDatabase: .none)
            container = try? ModelContainer(for: schema, configurations: [test])
            if let container { SessionHistoryService.shared.configure(with: container.mainContext) }
            return
        }
        #endif
        let cloud = ModelConfiguration(schema: schema, cloudKitDatabase: .private("iCloud.com.george.river"))
        do {
            container = try ModelContainer(for: schema, configurations: [cloud])
        } catch {
            let local = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
            container = try? ModelContainer(for: schema, configurations: [local])
        }
        if let container {
            SessionHistoryService.shared.configure(with: container.mainContext)
        }
    }
}

struct RiverStoreContent<Content: View>: View {
    let store: RiverStore
    @ViewBuilder let content: () -> Content

    var body: some View {
        if let container = store.container {
            content().modelContainer(container)
        } else {
            ContentUnavailableView {
                Label("River couldn’t open your data", systemImage: "externaldrive")
            } description: {
                Text("Check available storage, then try again. River needs access to your saved data before you can add more.")
            } actions: {
                Button("Try again") { store.open() }
            }
        }
    }
}
