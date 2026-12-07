#if os(iOS)
import AppIntents

struct RiverShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: DumpThoughtIntent(),
            phrases: [
                "Dump to \(.applicationName)",
                "\(.applicationName) thought"
            ],
            shortTitle: "Dump Thought",
            systemImageName: "bubble.left.fill"
        )
    }
}
#endif
