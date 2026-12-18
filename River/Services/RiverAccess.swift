import SwiftUI
import Security

enum RiverAccess {
    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.george.river.ai",
            kSecAttrAccount as String: "beta",
            kSecUseDataProtectionKeychain as String: true
        ]
    }

    static func read() -> String? {
        var lookup = query
        lookup[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(lookup as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @MainActor private static func resetPreferences() {
        #if DEBUG && os(iOS)
        ConversationHistory.shared.setEnabled(false)
        #endif
        #if os(iOS)
        StreamMemory.shared.saveProfile("", facts: [])
        Personalization.reset()
        UserDefaults.standard.removeObject(forKey: ScheduleWindow.key)
        UserDefaults.standard.removeObject(forKey: FlowSchedule.key)
        UserDefaults.standard.removeObject(forKey: StreamOpening.enabledKey)
        UserDefaults.standard.removeObject(forKey: "river.stream.memory.invited")
        #endif
        LearningConsent.reset()
        UserDefaults.standard.removeObject(forKey: Introduction.handoffKey)
        UserDefaults.standard.removeObject(forKey: Introduction.offeredKey)
        UserDefaults.standard.removeObject(forKey: Introduction.previousKey)
        UserDefaults.standard.removeObject(forKey: Introduction.angleKey)
        if SmartReminderPolicy.consent != nil {
            UserDefaults.standard.removeObject(forKey: SmartReminderPolicy.key)
        }
        SmartReminderPolicy.initializeDefault()
    }

    @MainActor static func save(_ code: String) -> Bool {
        let previous = read()
        let values: [String: Any] = [
            kSecValueData as String: Data(code.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            let newItem = query.merging(values) { _, new in new }
            guard SecItemAdd(newItem as CFDictionary, nil) == errSecSuccess else { return false }
            resetPreferences()
            return true
        }
        if status == errSecSuccess && previous != code { resetPreferences() }
        return status == errSecSuccess
    }

    @MainActor static func remove() -> Bool {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { return false }
        resetPreferences()
        return true
    }
}

struct RiverAccessSettings: View {
    @State private var draft = ""
    @State private var saved = RiverAccess.read() != nil
    @State private var checking = false
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("AI access").font(.headline)
            SecureField(saved ? "Replacement access code" : "Private beta access code", text: $draft)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
            HStack {
                Button(checking ? "Checking…" : "Verify and save") {
                    checking = true
                    Task { await verify() }
                }
                .disabled(draft.isEmpty || checking)
                if saved {
                    Button("Remove from device", role: .destructive) {
                        if RiverAccess.remove() {
                            draft = ""
                            saved = false
                            message = nil
                        } else { message = "Couldn’t remove the code." }
                    }.disabled(checking)
                }
            }
            .buttonStyle(.borderless)
            Text(message ?? (saved ? "Access code saved in Keychain." : "Enter your River code to enable AI features."))
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func verify() async {
        defer { checking = false }
        let code = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard code.range(of: "^rv1_[0-9a-f]{64}$", options: .regularExpression) != nil else {
            message = "Check your River access code."
            return
        }
        do {
            try await AIPlanningService.shared.verifyAccess(code)
            guard RiverAccess.save(code) else {
                message = "Couldn’t save to Keychain. Unlock this device and try again."
                return
            }
            saved = true
            draft = ""
            message = "Verified. You can retry any paused captures in Stream."
        } catch {
            message = error.localizedDescription
        }
    }
}
