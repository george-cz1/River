import SwiftUI
import SwiftData

struct DeletedTasksView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var confirmingClear = false

    @Query(sort: [SortDescriptor(\DeletedTask.deletedAt, order: .reverse)])
    private var deletedTasks: [DeletedTask]

    var body: some View {
        taskList
            .overlay {
                if deletedTasks.isEmpty {
                    Text("No deleted tasks.").foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Deleted tasks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !deletedTasks.isEmpty {
                    Button("Clear all") { confirmingClear = true }
                }
            }
            .confirmationDialog("Permanently remove all deleted tasks?", isPresented: $confirmingClear, titleVisibility: .visible) {
                Button("Delete permanently", role: .destructive) { clearAll() }
            }
    }

    private var taskList: some View {
        List {
            ForEach(deletedTasks) { deletedTask in
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(deletedTask.title)
                        Text(deletedTask.deletedAt, style: .date)
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Restore") { restoreTask(deletedTask) }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Restore \(deletedTask.title)")
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        modelContext.delete(deletedTask)
                    } label: {
                        Label("Remove", systemImage: "xmark")
                    }
                }
            }
        }
        .riverSettingsList()
    }

    private func restoreTask(_ deletedTask: DeletedTask) {
        let newTask = FocusTask(title: deletedTask.title, sortOrder: 0)
        modelContext.insert(newTask)
        modelContext.delete(deletedTask)
    }

    private func clearAll() {
        for task in deletedTasks {
            modelContext.delete(task)
        }
    }
}
