import SwiftUI

@main
@MainActor
struct SidebandApp: App {
    @StateObject private var model = CompanionModel()
    @StateObject private var preferences = Preferences()

    init() {
        if let index = CommandLine.arguments.firstIndex(of: "--render-preview"),
           CommandLine.arguments.indices.contains(index + 1) {
            PreviewRenderer.render(to: CommandLine.arguments[index + 1])
        }
    }

    var body: some Scene {
        Window("Sideband", id: "companion") {
            ContentView().environmentObject(model).environmentObject(preferences)
        }
        .defaultSize(width: 540, height: 860)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Refresh Terminal") { Task { await model.refresh(using: preferences) } }
                    .keyboardShortcut("r", modifiers: .command).disabled(model.refreshing || model.isDemo)
                Toggle("Watch Terminal", isOn: Binding(get: { model.watch }, set: { model.setWatch($0, preferences: preferences) }))
                    .keyboardShortcut("w", modifiers: [.command, .shift]).disabled(model.windows.isEmpty || model.isDemo)
                Divider()
                Button("Copy for ChatGPT") { model.copyForChatGPT(preferences: preferences) }
                    .keyboardShortcut("c", modifiers: [.command, .shift]).disabled(model.context.isEmpty)
                Button("Forget Capture & Conversation") { model.forget(preferences: preferences) }
            }
        }
        Settings { SettingsView().environmentObject(preferences) }
        MenuBarExtra("Sideband", systemImage: "waveform.path") {
            MenuContent().environmentObject(model).environmentObject(preferences)
        }
    }
}

@MainActor
private struct MenuContent: View {
    @Environment(\.openWindow) private var openWindow
    @EnvironmentObject private var model: CompanionModel
    @EnvironmentObject private var preferences: Preferences
    var body: some View {
        Button("Show Sideband") { openWindow(id: "companion"); NSApp.activate(ignoringOtherApps: true) }
        Button("Refresh Terminal") { Task { await model.refresh(using: preferences) } }.disabled(model.refreshing || model.isDemo)
        Toggle("Watch Terminal", isOn: Binding(get: { model.watch }, set: { model.setWatch($0, preferences: preferences) }))
            .disabled(model.windows.isEmpty || model.isDemo)
        Divider()
        SettingsLink()
        Button("Quit Sideband") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
