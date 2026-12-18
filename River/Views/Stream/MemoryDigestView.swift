#if DEBUG
import SwiftUI

struct MemoryDigestView: View {
    private let memory = StreamMemory.shared
    @State private var digest: MemoryDigest?

    var body: some View {
        List {
            Section {
                Text("A preview from your saved Stream excerpts. Open an earlier decision to check the connection. This doesn’t change your conversations or tasks.")
                    .foregroundStyle(.secondary).font(.subheadline)
            }
            if memory.generation == nil || memory.storageError {
                Text("Stream memory is unavailable.")
            } else if let digest, digest.revision == memory.revision, (digest.expires ?? .distantFuture) > Date.now {
                if digest.sections.isEmpty {
                    Text("No saved excerpts yet.").foregroundStyle(.secondary)
                }
                ForEach(digest.sections) { group in
                    Section {
                        if let id = group.focus { quote(id, "Focus") }
                        ForEach(group.decisions, id: \.self) { id in
                            quote(id, entry(id)?.kind == .discussion ? "Schedule" : "Decision")
                            let older = history(of: id, in: digest)
                            if !older.isEmpty {
                                DisclosureGroup("What changed") {
                                    ForEach(older, id: \.self) { prior in
                                        if let newer = digest.previous.first(where: { $0.value == prior })?.key,
                                           let bridge = digest.supporting[newer] {
                                            quote(bridge, "Connection")
                                        }
                                        quote(prior, "Possibly replaced")
                                    }
                                }
                            }
                        }
                        if let id = group.idea { quote(id, "Latest idea") }
                        ForEach(group.pending, id: \.self) { quote($0, "Unresolved") }
                        if let id = group.other.first { quote(id, "Latest note") }
                        if group.other.count > 1 {
                            DisclosureGroup("More excerpts") {
                                ForEach(group.other.dropFirst(), id: \.self) { quote($0, "Earlier note") }
                            }
                        }
                    } header: {
                        Text(verbatim: heading(group)).textCase(nil)
                    }
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Memory summary")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: memory.revision) {
            digest = nil
            guard let token = memory.generation, !memory.storageError else { return }
            let revision = memory.revision
            while !Task.isCancelled {
                let entries = memory.entries
                let next = await MemoryDigest.build(entries, revision: revision, now: .now)
                guard !Task.isCancelled, memory.generation == token, memory.revision == revision,
                      !memory.storageError else { return }
                digest = next
                guard let expiry = next.expires else { return }
                do { try await Task.sleep(for: .seconds(max(0.05, expiry.timeIntervalSinceNow))) }
                catch { return }
            }
        }
    }

    private func entry(_ id: UUID) -> StreamMemory.Entry? {
        memory.entries.first { $0.id == id && $0.expires > Date.now }
    }

    private func heading(_ group: MemoryDigest.Section) -> String {
        guard let id = group.titleSource, let source = entry(id), let range = group.titleRange,
              let slice = Range(range, in: source.words) else { return "Other excerpts" }
        return String(source.words[slice])
    }

    private func history(of id: UUID, in digest: MemoryDigest) -> [UUID] {
        var result = [UUID]()
        var cursor = id
        while let older = digest.previous[cursor], entry(older) != nil {
            result.append(older)
            cursor = older
        }
        return result
    }

    @ViewBuilder private func quote(_ id: UUID, _ label: String) -> some View {
        if let source = entry(id) {
            VStack(alignment: .leading, spacing: 5) {
                Text("\(label) · \(source.date.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption).foregroundStyle(.secondary)
                Text(verbatim: source.words)
            }
            .padding(.vertical, 4)
        }
    }
}
#endif
