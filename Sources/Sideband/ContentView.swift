import SwiftUI
import SidebandCore

@MainActor
struct ContentView: View {
    @EnvironmentObject private var model: CompanionModel
    @EnvironmentObject private var preferences: Preferences
    @State private var showContext = true
    private let accent = Color(red: 0.89, green: 0.43, blue: 0.22)

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if model.windows.isEmpty { setup }
            else {
                source
                Divider()
                contextPreview
                Divider()
                conversation
                Divider()
                composer
            }
            if let error = model.error {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.circle")
                    Text(error).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    Button { model.error = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain)
                }
                .font(.callout).padding(14).background(Color.orange.opacity(0.12))
                .accessibilityIdentifier("errorBanner")
            }
            footer
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(accent)
        .frame(minWidth: 440, minHeight: 620)
        .background(WindowReader(floating: preferences.floatOnTop))
        .task {
            if CommandLine.arguments.contains("--demo") { model.loadDemo() }
            else if !preferences.socket.isEmpty { await model.refresh(using: preferences) }
        }
        .onChange(of: preferences.socket) { _, _ in model.connectionChanged(preferences: preferences) }
        .onChange(of: preferences.kittenPath) { _, _ in model.connectionChanged(preferences: preferences) }
        .alert("Copied for ChatGPT", isPresented: $model.copyNotice) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Paste into your ChatGPT conversation. The clipboard contains the filtered preview, your question, and this session’s conversation.")
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "waveform.path").font(.title3).foregroundStyle(accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("SIDEBAND").font(.system(size: 12, weight: .semibold, design: .monospaced)).tracking(2.5)
                Text("A little perspective, beside your terminal.").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Toggle("Watch", isOn: Binding(get: { model.watch }, set: { model.setWatch($0, preferences: preferences) }))
                .toggleStyle(.switch).controlSize(.mini).fixedSize()
                .disabled(model.windows.isEmpty || model.isDemo)
                .help("Refresh the local preview. AI responds only when you ask.")
            Button { Task { await model.refresh(using: preferences) } } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless).disabled(model.refreshing || model.isDemo)
            .help("Refresh · ⌘R").accessibilityLabel("Refresh terminal")
            SettingsLink { Image(systemName: "gearshape") }.buttonStyle(.borderless).help("Settings · ⌘,")
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
    }

    private var source: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "terminal").foregroundStyle(.secondary)
                Picker("Terminal", selection: Binding(get: { model.selectedID }, set: { model.selectWindow($0, preferences: preferences) })) {
                    if model.selectedID == nil { Text("Choose terminal").tag(Optional<Int>.none) }
                    ForEach(model.windows) { window in
                        Text("\(window.tab) / \(window.title) · #\(window.id)").tag(Optional(window.id))
                    }
                }.labelsHidden().frame(maxWidth: .infinity)
            }
            if let window = model.selectedWindow, !window.cwd.isEmpty {
                Text(window.cwd).font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
            }
            Picker("Capture", selection: Binding(get: { model.scope }, set: { model.changeScope($0, preferences: preferences) })) {
                ForEach(CaptureScope.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            if model.scope == .lastCommand {
                Text("Requires Kitty shell integration.").font(.caption2).foregroundStyle(.secondary)
            }
        }.padding(16)
    }

    private var contextPreview: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { showContext.toggle() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: showContext ? "chevron.down" : "chevron.right").font(.caption2)
                        Text("CONTEXT").font(.system(size: 10, weight: .medium, design: .monospaced)).tracking(1.6)
                    }
                }.buttonStyle(.plain).foregroundStyle(.secondary)
                Spacer()
                if model.edited { Text("Edited · Watch paused").font(.caption2).foregroundStyle(accent) }
                Text("\(model.context.count.formatted()) characters").font(.caption2).foregroundStyle(.secondary)
            }
            if showContext {
                TextEditor(text: Binding(get: { model.context }, set: { model.editContext($0, preferences: preferences) }))
                    .font(.system(size: 11, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8).frame(height: 145)
                    .background(Color(nsColor: .textBackgroundColor).opacity(0.7))
                    .overlay(Rectangle().stroke(.primary.opacity(0.07), lineWidth: 1))
                    .accessibilityLabel("Editable terminal context")
                HStack(spacing: 5) {
                    Image(systemName: "eye")
                    Text("Review or edit before asking. Editing pauses Watch.")
                    Spacer(minLength: 0)
                }.font(.caption2).foregroundStyle(.secondary)
                if model.redactions > 0 || model.truncated {
                    Text([model.redactions > 0 ? "\(model.redactions) possible secrets filtered" : nil,
                          model.truncated ? "Earlier output omitted" : nil].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption2).foregroundStyle(accent)
                }
            }
        }.padding(16)
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if model.replies.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Here when you need a second look.").font(.system(size: 23, weight: .regular, design: .serif))
                            Text("Capture a moment in Kitty, then ask what’s happening. Watch keeps the preview current; explanations stay on demand.")
                                .font(.callout).foregroundStyle(.secondary).lineSpacing(3)
                            HStack(spacing: 8) {
                                quickAction("Explain", question: "Explain what is happening in this terminal.")
                                quickAction("Find the problem", question: "What, if anything, went wrong? Point to the evidence and suggest a small diagnostic step.")
                                quickAction("Next step", question: "What is the most useful next step, based on this terminal context?")
                            }.padding(.top, 4)
                        }.padding(.vertical, 12)
                    }
                    ForEach(model.replies) { reply in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(reply.question).font(.callout.weight(.semibold)).textSelection(.enabled)
                            MarkdownReply(text: reply.answer)
                            HStack {
                                Text("\(reply.provider) · capture \(reply.capturedAt.formatted(date: .omitted, time: .standard))")
                                Spacer()
                                Button("Copy answer", systemImage: "doc.on.doc") { copy(reply.answer) }.buttonStyle(.plain)
                            }.font(.caption2).foregroundStyle(.secondary)
                        }.id(reply.id)
                    }
                    if model.asking {
                        HStack(spacing: 9) {
                            ProgressView().controlSize(.small)
                            Text("Taking a look…").foregroundStyle(.secondary)
                            Spacer()
                            Button("Cancel") { model.cancelAnswer() }.buttonStyle(.plain)
                        }.font(.callout).id("thinking")
                    }
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: model.replies.count) { _, _ in
                if let id = model.replies.last?.id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } }
            }
            .onChange(of: model.asking) { _, asking in
                if asking { withAnimation { proxy.scrollTo("thinking", anchor: .bottom) } }
            }
        }.frame(minHeight: 150)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Ask about this terminal…", text: $model.question, axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(1...4).font(.callout)
                    .onSubmit { model.ask(preferences: preferences) }
                    .accessibilityLabel("Question for Sideband")
                Button { model.ask(preferences: preferences) } label: { Image(systemName: "arrow.up") }
                    .buttonStyle(.borderedProminent).controlSize(.small)
                    .disabled(!model.canAsk || model.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.return, modifiers: .command).help("Ask · ⌘Return")
                    .accessibilityLabel("Ask AI")
            }.padding(12).background(Color(nsColor: .textBackgroundColor))
                .overlay(Rectangle().stroke(.primary.opacity(0.1), lineWidth: 1))
            HStack {
                Text("Only the preview and conversation are sent when you ask.")
                Spacer(minLength: 4)
                Button("Copy for ChatGPT") { model.copyForChatGPT(preferences: preferences) }
                    .buttonStyle(.plain).foregroundStyle(accent).disabled(model.context.isEmpty)
            }.font(.system(size: 10)) .foregroundStyle(.secondary)
        }.padding(16)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Circle().fill(model.connected ? Color.green.opacity(0.8) : Color.secondary.opacity(0.5)).frame(width: 5, height: 5)
            Text(model.isDemo ? "Demo context" : model.watch ? "Watching locally" : "On demand")
            if model.refreshing { ProgressView().controlSize(.mini) }
            Spacer()
            if let time = model.capturedAt { Text("Captured \(time.formatted(date: .omitted, time: .standard))") }
            else { Text("No capture") }
        }.font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
            .padding(.horizontal, 16).padding(.vertical, 10)
    }

    private var setup: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Spacer(minLength: 25)
                Text("A companion for Kitty.").font(.system(size: 30, design: .serif))
                Text("A quiet window for understanding what just happened, and deciding what to do next.")
                    .font(.callout).foregroundStyle(.secondary).lineSpacing(4)
                Divider()
                setupStep("1", title: "Make a private socket directory", detail: "Run this once in Kitty.")
                code(SetupText.directoryCommand)
                setupStep("2", title: "Give Sideband read access", detail: "Add these lines to ~/.config/kitty/kitty.conf, then quit and reopen Kitty. Existing remote-control settings may need to be reconciled.")
                code(SetupText.kittyConfiguration)
                setupStep("3", title: "Connect", detail: "Open Settings, discover the socket, then return here and press ⌘R.")
                HStack {
                    SettingsLink { Text("Open Settings") }.buttonStyle(.borderedProminent)
                    Button("Refresh") { Task { await model.refresh(using: preferences) } }.disabled(model.refreshing)
                }
                Divider()
                Text("OpenAI API, local Ollama, or copy context into ChatGPT. Sideband has no command-execution controls.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 25)
            }.padding(26)
        }
    }

    private func setupStep(_ number: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(number). \(title)").font(.callout.weight(.semibold))
            Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func code(_ text: String) -> some View {
        HStack(alignment: .top) {
            Text(text).font(.system(size: 10, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            Button { copy(text) } label: { Image(systemName: "doc.on.doc") }.buttonStyle(.plain).help("Copy")
        }.padding(12).background(Color(nsColor: .textBackgroundColor))
    }
    private func quickAction(_ title: String, question: String) -> some View {
        Button(title) { model.ask(question, preferences: preferences) }
            .buttonStyle(.bordered).controlSize(.small).disabled(!model.canAsk)
    }
    private func copy(_ text: String) {
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
    }
}

enum SetupText {
    static let directoryCommand = "mkdir -p ~/.local/state/sideband\nchmod 700 ~/.local/state/sideband"
    static let kittyConfiguration = """
    allow_remote_control password
    remote_control_password "" ls get-text
    listen_on unix:${HOME}/.local/state/sideband/kitty-{kitty_pid}
    """
}

struct MarkdownReply: View {
    let text: String
    var body: some View {
        let blocks = text.components(separatedBy: "```")
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                if index.isMultiple(of: 2) {
                    Text(.init(block.trimmingCharacters(in: .whitespacesAndNewlines)))
                        .font(.callout).lineSpacing(4).textSelection(.enabled)
                        .environment(\.openURL, OpenURLAction { _ in .discarded })
                } else {
                    let code = block.components(separatedBy: "\n").dropFirst().joined(separator: "\n").trimmingCharacters(in: .newlines)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("SUGGESTION").tracking(1.2)
                            Spacer()
                            Button("Copy", systemImage: "doc.on.doc") {
                                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(code, forType: .string)
                            }.buttonStyle(.plain)
                        }.font(.system(size: 9, design: .monospaced)).foregroundStyle(.secondary)
                        ScrollView(.horizontal) {
                            Text(code).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                        }
                    }.padding(12).background(Color(nsColor: .textBackgroundColor))
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct WindowReader: NSViewRepresentable {
    let floating: Bool
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { nsView.window?.level = floating ? .floating : .normal }
    }
}
