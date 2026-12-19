import Foundation
import Security

public enum FlintSettings {
    // An iOS app group is itself a keychain access group. Explicitly select it
    // for every operation, since each extension has a different default group.
    static let group = "group.dev.aniruddhdubge.flint"
    private static let defaults = UserDefaults(suiteName: group)!
    public static let defaultModel = "claude-opus-5-5"

    public static var anthropicKey: String {
        get { read("anthropic") }
        set { save(newValue, account: "anthropic") }
    }

    public static var monidKey: String {
        get { read("monid") }
        set { save(newValue, account: "monid") }
    }

    public static var model: String {
        get {
            let value = defaults.string(forKey: "model") ?? ""
            return value.isEmpty ? defaultModel : value
        }
        set { defaults.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "model") }
    }

    public static var placeLabel: String {
        get { defaults.string(forKey: "placeLabel") ?? "" }
        set { defaults.set(newValue, forKey: "placeLabel") }
    }

    public static var replayMode: Bool {
        get { defaults.bool(forKey: "replayMode") }
        set { defaults.set(newValue, forKey: "replayMode") }
    }

    /// Optional examples supplied by the user. These are never sent to Monid.
    public static var textSamples: [String] {
        get { defaults.stringArray(forKey: "textSamples") ?? [] }
        set { defaults.set(newValue.prefix(3).map { String($0.prefix(200)) }, forKey: "textSamples") }
    }

    public static func seedFromInfoPlistIfNeeded() {
        #if DEBUG
        for (account, field) in [("anthropic", "FlintDevAnthropicKey"), ("monid", "FlintDevMonidKey")] {
            guard !defaults.bool(forKey: field + "Seeded"),
                  let raw = Bundle.main.object(forInfoDictionaryKey: field) as? String else { continue }
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, !value.hasPrefix("$(") else { continue }
            // Add only. Never overwrite a manually entered key, or restore a deleted seed.
            let status = add(value, account: account)
            if status == errSecSuccess || status == errSecDuplicateItem {
                defaults.set(true, forKey: field + "Seeded")
            }
        }
        #endif
    }

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "dev.aniruddhdubge.flint",
         kSecAttrAccessGroup as String: group,
         kSecAttrAccount as String: account,
         kSecUseDataProtectionKeychain as String: true]
    }

    private static func read(_ account: String) -> String {
        var request = query(account)
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    private static func add(_ value: String, account: String) -> OSStatus {
        var item = query(account)
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil)
    }

    private static func save(_ raw: String, account: String) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = query(account) as CFDictionary
        if value.isEmpty {
            SecItemDelete(request)
        } else if add(value, account: account) == errSecDuplicateItem {
            SecItemUpdate(request, [kSecValueData: Data(value.utf8)] as CFDictionary)
        }
    }
}
