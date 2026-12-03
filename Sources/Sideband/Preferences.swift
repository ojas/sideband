import SwiftUI
import Security
import SidebandCore

@MainActor
final class Preferences: ObservableObject {
    @Published var kittenPath: String { didSet { defaults.set(kittenPath, forKey: "kittenPath") } }
    @Published var socket: String { didSet { defaults.set(socket, forKey: "socket") } }
    @Published var provider: AIProvider { didSet { defaults.set(provider.rawValue, forKey: "provider") } }
    @Published var openAIModel: String { didSet { defaults.set(openAIModel, forKey: "openAIModel") } }
    @Published var ollamaModel: String { didSet { defaults.set(ollamaModel, forKey: "ollamaModel") } }
    @Published var ollamaURL: String { didSet { defaults.set(ollamaURL, forKey: "ollamaURL") } }
    @Published var interval: Double { didSet { defaults.set(interval, forKey: "interval") } }
    @Published var floatOnTop: Bool { didSet { defaults.set(floatOnTop, forKey: "floatOnTop") } }
    @Published var keyStatus = ""
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        kittenPath = defaults.string(forKey: "kittenPath") ?? KittyClient.findExecutable()
        socket = defaults.string(forKey: "socket") ?? KittyClient.discoverSockets().first ?? ""
        provider = AIProvider(rawValue: defaults.string(forKey: "provider") ?? "") ?? .openAI
        openAIModel = defaults.string(forKey: "openAIModel") ?? "gpt-5-mini"
        ollamaModel = defaults.string(forKey: "ollamaModel") ?? "qwen3:8b"
        ollamaURL = defaults.string(forKey: "ollamaURL") ?? "http://localhost:11434"
        interval = defaults.object(forKey: "interval") as? Double ?? 2
        floatOnTop = defaults.bool(forKey: "floatOnTop")
    }

    var client: KittyClient { KittyClient(executable: kittenPath, socket: socket) }
    func configuration() throws -> AssistantConfiguration {
        AssistantConfiguration(provider: provider, model: provider == .openAI ? openAIModel : ollamaModel,
                               apiKey: provider == .openAI ? try Keychain.read() : "", ollamaURL: ollamaURL)
    }

    func saveKey(_ value: String) {
        do {
            try Keychain.save(value.trimmingCharacters(in: .whitespacesAndNewlines))
            keyStatus = "Saved in Keychain."
        } catch { keyStatus = error.localizedDescription }
    }

    func removeKey() {
        do { try Keychain.delete(); keyStatus = "API key removed." }
        catch { keyStatus = error.localizedDescription }
    }
}

enum Keychain {
    private static var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "net.ojas.sideband", kSecAttrAccount as String: "openai-api-key"] }
    static func read() throws -> String {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return "" }
        guard status == errSecSuccess, let data = result as? Data else { throw keychainError(status) }
        return String(decoding: data, as: UTF8.self)
    }
    static func save(_ value: String) throws {
        guard !value.isEmpty else { throw SidebandError.message("Enter an API key first.") }
        let attributes = [kSecValueData as String: Data(value.utf8)] as [String: Any]
        var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var item = query.merging(attributes) { _, new in new }
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw keychainError(status) }
    }
    static func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw keychainError(status) }
    }
    private static func keychainError(_ status: OSStatus) -> SidebandError {
        .message("Keychain: " + (SecCopyErrorMessageString(status, nil) as String? ?? "error \(status)"))
    }
}
