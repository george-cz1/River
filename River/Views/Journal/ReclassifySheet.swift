import SwiftUI
import SwiftData

struct ThoughtEditor: View {
    let entry: JournalEntry
    let current: ThoughtIndex.Placement
    let subjects: [String]
    let changed: (ThoughtEdit) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var selected = [String]()
    @State private var kind = ThoughtCategory.reflection
    @State private var fresh = ""
    @State private var reset = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                Text(verbatim: entry.text).lineLimit(4).foregroundStyle(.secondary)
                Section {
                    ForEach(available, id: \.self) { title in
                        Button {
                            reset = false
                            if selected.contains(title) { selected.removeAll { $0 == title } }
                            else { selected.append(title) }
                        } label: { line(title, selected.contains(title) && !reset) }
                    }
                    HStack {
                        TextField("New subject", text: $fresh).onSubmit(add)
                        Button("Add", action: add).disabled(clean.isEmpty)
                    }
                    Button { selected = []; reset = false } label: { line(ThoughtIndex.loose, selected.isEmpty && !reset) }
                    Button { reset = true; fresh = "" } label: { line("Let River group it", reset) }
                } header: { Text("Subjects") } footer: { Text("Saved subjects appear on linked tasks. Mention a subject in Stream to find that work when conversation memory is on.") }
                Section("Type") {
                    Picker("Type", selection: $kind) {
                        ForEach(ThoughtCategory.allCases.filter { $0 != .task || current.kind == .task }) { type in
                            Text(type.title).tag(type)
                        }
                    }.pickerStyle(.inline).labelsHidden()
                }
            }
            .navigationTitle("Where does this belong?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .onAppear { selected = current.subjects; kind = current.kind }
            .alert("Couldn’t save the change.", isPresented: $failed) {}
        }
    }
    private var available: [String] {
        Set(subjects + selected).subtracting([ThoughtIndex.loose]).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
    private var clean: String { String(fresh.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)) }
    private func line(_ label: String, _ checked: Bool) -> some View {
        HStack {
            Text(verbatim: label)
            Spacer()
            if checked { Image(systemName: "checkmark") }
        }.contentShape(Rectangle()).accessibilityAddTraits(checked ? .isSelected : [])
    }
    private func add() {
        guard !clean.isEmpty else { return }
        let name = available.first { ThoughtIndex.key($0) == ThoughtIndex.key(clean) } ?? clean
        if name != ThoughtIndex.loose && !selected.contains(name) { selected.append(name) }
        reset = false
        fresh = ""
    }
    private func save() {
        add()
        let old = ThoughtEdit(entry)
        var edit = old
        if reset { edit.subjects = nil }
        else if selected != current.subjects || (old.subjects == nil && kind == current.kind) {
            edit.subjects = selected
        }
        if kind != current.kind {
            edit.category = kind.rawValue
            edit.type = (ThoughtType(rawValue: kind.rawValue) ?? .reflection).rawValue
        }
        if edit.apply(to: entry, in: context) { changed(old); dismiss() }
        else { failed = true }
    }
}
