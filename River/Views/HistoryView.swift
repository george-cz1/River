import SwiftUI

/// View displaying focus session history and statistics
struct HistoryView: View {
    @State private var historyService = SessionHistoryService.shared
    @State private var selectedRange: DateRange = .thisWeek

    var body: some View {
        let groups = groupedSessions
        let summary = stats
        return List {
            VStack(alignment: .leading, spacing: 10) {
                Picker("Time period", selection: $selectedRange) {
                    Text("Today").tag(DateRange.today)
                    Text("This week").tag(DateRange.thisWeek)
                    Text("This month").tag(DateRange.thisMonth)
                    Text("All time").tag(DateRange.allTime)
                }
                .pickerStyle(.menu)
                Text(summary.formattedFocusTime).font(.largeTitle.weight(.light))
                Text(summary.totalSessions == 1 ? "1 focus session" : "\(summary.totalSessions) focus sessions")
                    .foregroundStyle(.secondary)
                if !groups.isEmpty {
                    DisclosureGroup("Details") {
                        LabeledContent("Completion", value: "\(Int(summary.completionRate * 100))%")
                        LabeledContent("Current streak", value: "\(historyService.getCurrentStreak()) days")
                    }
                    .padding(.top, 8)
                }
            }
            .padding(.vertical, 12)
            .listRowSeparator(.hidden)
            ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                Section(formatDateHeader(day)) {
                    ForEach(groups[day] ?? []) { session in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(session.taskName.flatMap { $0.isEmpty ? nil : $0 } ?? "Focus session")
                            Text("\(session.date.formatted(date: .omitted, time: .shortened)) · \(session.workDuration) min · \(session.completedFully ? "Completed" : "Skipped")")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
        }
        .riverSettingsList()
        .navigationTitle("Session history")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var stats: SessionStats {
        historyService.getStats(for: selectedRange)
    }

    private var filteredSessions: [SessionRecord] {
        historyService.getSessions(for: selectedRange)
    }

    private var groupedSessions: [Date: [SessionRecord]] {
        Dictionary(grouping: filteredSessions) { session in
            Calendar.current.startOfDay(for: session.date)
        }
    }

    private func formatDateHeader(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "Today"
        } else if calendar.isDateInYesterday(date) {
            return "Yesterday"
        } else {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            return formatter.string(from: date)
        }
    }
}
