import SwiftUI
import SwiftData

/// Calm, chronological stream of everything captured. No counts, no badges.
struct JournalStreamView: View {
    var onClose: (() -> Void)? = nil

    @Query(sort: \JournalEntry.createdAt, order: .reverse) private var entries: [JournalEntry]
    @State private var typeFilter: ThoughtType?
    @State private var searchText = ""

    private var presentTypes: [ThoughtType] {
        let present = Set(entries.map(\.resolvedType))
        return ThoughtType.allCases.filter { present.contains($0) }
    }

    private var filtered: [JournalEntry] {
        entries.filter { entry in
            (typeFilter == nil || entry.resolvedType == typeFilter)
                && (searchText.isEmpty || entry.text.localizedCaseInsensitiveContains(searchText))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if presentTypes.count > 1 {
                    filterDots
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
                ForEach(filtered) { entry in
                    JournalEntryRow(entry: entry)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(AppColors.background.ignoresSafeArea())
            .overlay {
                if filtered.isEmpty {
                    Text(entries.isEmpty ? "Nothing here yet." : "No matches.")
                        .font(AppFonts.body)
                        .foregroundStyle(AppColors.textSecondary)
                }
            }
            .searchable(text: $searchText, prompt: "Search")
            .navigationTitle("Your thoughts")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                if let onClose {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: onClose) {
                            Image(systemName: "chevron.down")
                                .foregroundStyle(AppColors.textSecondary)
                        }
                        .accessibilityLabel("Back")
                    }
                }
            }
        }
        .onChange(of: presentTypes) { _, newTypes in
            if let t = typeFilter, !newTypes.contains(t) { typeFilter = nil }
        }
    }

    private var filterDots: some View {
        HStack(spacing: 14) {
            ForEach(presentTypes, id: \.self) { type in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        typeFilter = (typeFilter == type) ? nil : type
                    }
                } label: {
                    Circle()
                        .fill(type.color)
                        .frame(width: 8, height: 8)
                        .opacity(typeFilter == nil || typeFilter == type ? 1 : 0.25)
                        .padding(6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(type.displayName)
            }
            Spacer()
        }
    }
}
