import SwiftUI

struct ContentView: View {
    @State private var selectedTab: AppTab = .stream

    enum AppTab: String, CaseIterable {
        case stream, journal, flow

        var label: String {
            switch self {
            case .stream: "Stream"
            case .journal: "Journal"
            case .flow: "Flow"
            }
        }

        var icon: String {
            switch self {
            case .stream: "waveform"
            case .journal: "book"
            case .flow: "list.bullet"
            }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .stream:
                    StreamView()
                case .journal:
                    JournalStreamView()
                case .flow:
                    FlowTabView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            tabBar
        }
    }

    private var tabBar: some View {
        HStack {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 18, weight: .regular))
                        Text(tab.label)
                            .font(AppFonts.caption)
                    }
                    .foregroundStyle(selectedTab == tab ? AppColors.accent : AppColors.textMuted)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 4)
        .background(
            AppColors.surface
                .shadow(color: .black.opacity(0.05), radius: 8, y: -4)
                .ignoresSafeArea(edges: .bottom)
        )
    }
}
