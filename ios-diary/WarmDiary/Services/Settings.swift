import Foundation
import Security
import LocalAuthentication
import Observation

/// 简单设置项，存放在 UserDefaults。
enum Settings {
    static let apiKeyAccount = "anthropic-api-key"

    static var aiEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "aiEnabled") }
        set { UserDefaults.standard.set(newValue, forKey: "aiEnabled") }
    }

    static var speechLocale: String {
        get { UserDefaults.standard.string(forKey: "speechLocale") ?? "zh-CN" }
        set { UserDefaults.standard.set(newValue, forKey: "speechLocale") }
    }

    /// 录音总结后自动把总结写进正文。
    static var autoInsertSummary: Bool {
        get { UserDefaults.standard.object(forKey: "autoInsertSummary") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "autoInsertSummary") }
    }
}

/// API Key 只存在本机钥匙串里。
enum Keychain {
    private static let service = "WarmDiary"

    static func save(_ value: String, account: String) {
        delete(account)
        guard !value.isEmpty else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: Data(value.utf8),
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func read(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// 面容 ID / 密码锁。
@Observable
final class AppLock {
    private(set) var enabled: Bool
    var isLocked: Bool

    init() {
        let on = UserDefaults.standard.bool(forKey: "lockEnabled")
        enabled = on
        isLocked = on
    }

    var canUseBiometrics: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func setEnabled(_ on: Bool) {
        enabled = on
        UserDefaults.standard.set(on, forKey: "lockEnabled")
    }

    func lockIfNeeded() {
        if enabled { isLocked = true }
    }

    private var authenticating = false

    func unlock() async {
        guard !authenticating else { return }
        authenticating = true
        defer { authenticating = false }
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            await MainActor.run { isLocked = false }
            return
        }
        let ok = (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "打开你的日记")) ?? false
        if ok {
            await MainActor.run { isLocked = false }
        }
    }
}
