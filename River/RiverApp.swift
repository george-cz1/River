import SwiftUI
import SwiftData
import UserNotifications
#if DEBUG
import DebugBridgeCore
import DebugBridgeUI
#endif

@main
struct RiverApp: App {
    @State private var purchaseManager = PurchaseManager.shared
    @State private var cloudSettingsManager = CloudSettingsManager.shared

    @State private var store = RiverStore()

    init() {
        SmartReminderPolicy.initializeDefault()
        UNUserNotificationCenter.current().delegate = RiverNotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            RiverStoreContent(store: store) {
                ContentView()
                    .environment(purchaseManager)
                    .onAppear {
                        #if DEBUG
                        if ProcessInfo.processInfo.arguments.contains("-EnableDebugBridge") {
                            DebugBridgeUIWiring.installAll()
                            StateServer.shared.start()
                        }
                        #endif
                    }
            }
        }
    }
}
