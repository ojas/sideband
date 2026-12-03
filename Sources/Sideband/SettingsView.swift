import SwiftUI
import SidebandCore

@MainActor
struct SettingsView: View {
    @EnvironmentObject private var preferences: Preferences
    @State private var apiKey = ""
    @State private var sockets: [String] = []
    @State private var discoveryMessage = ""
    var body: some View {
        Form {
            Section("Kitty") {
                TextField("kitten executable", text: $preferences.kittenPath)
                HStack {
                    TextField("Unix socket", text: $preferences.socket)
                    Button("Discover") {
                        sockets = KittyClient.discoverSockets()
                        if sockets.count == 1 { preferences.socket = sockets[0] }
                        discoveryMessage = sockets.isEmpty ? "No sockets found. Follow the connection steps, then restart Kitty." : "\(sockets.count) socket(s) found."
                    }
                }
                if sockets.count > 1 {
                    Picker("Kitty instance", selection: $preferences.socket) {
                        Text("Choose…").tag("")
                        ForEach(sockets, id: \.self) { Text($0).tag($0) }
                    }
                }
                if !discoveryMessage.isEmpty { Text(discoveryMessage).font(.caption).foregroundStyle(.secondary) }
                Text("Uses only ls and get-text. The terminal picker stays on your chosen window.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Assistant") {
                Picker("Provider", selection: $preferences.provider) {
                    ForEach(AIProvider.allCases) { Text($0.rawValue).tag($0) }
                }
                if preferences.provider == .openAI {
                    TextField("Model", text: $preferences.openAIModel)
                    SecureField("OpenAI API key", text: $apiKey)
                    HStack {
                        Button("Save key") { preferences.saveKey(apiKey); apiKey = "" }.disabled(apiKey.isEmpty)
                        Button("Remove key") { preferences.removeKey() }
                        Spacer()
                    }
                    if !preferences.keyStatus.isEmpty { Text(preferences.keyStatus).font(.caption) }
                    Text("Key stored in macOS Keychain. API usage is billed separately from ChatGPT. Requests use store: false; provider retention policies still apply.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    TextField("Local server", text: $preferences.ollamaURL)
                    TextField("Model", text: $preferences.ollamaModel)
                    Text("Start Ollama and pull the named model first. Only loopback addresses are accepted.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Window & capture") {
                Toggle("Keep Sideband above other windows", isOn: $preferences.floatOnTop)
                Picker("Watch interval", selection: $preferences.interval) {
                    Text("1 second").tag(1.0); Text("2 seconds").tag(2.0); Text("5 seconds").tag(5.0); Text("10 seconds").tag(10.0)
                }
                Text("Watch is off on launch and makes no AI requests. Captures and conversations stay in memory. Secret filtering is best effort; review the preview before sending or copying.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped).padding(12).frame(width: 580, height: 620)
    }
}
