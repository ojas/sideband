import SwiftUI
import SidebandCore

struct Reply: Identifiable {
    let id = UUID()
    let question: String
    let answer: String
    let capturedAt: Date
    let provider: String
}

@MainActor
final class CompanionModel: ObservableObject {
    @Published var windows: [TerminalWindow] = []
    @Published var selectedID: Int?
    @Published var scope: CaptureScope = .screen
    @Published var context = ""
    @Published var watch = false
    @Published var refreshing = false
    @Published var asking = false
    @Published var capturedAt: Date?
    @Published var redactions = 0
    @Published var truncated = false
    @Published var edited = false
    @Published var error: String?
    @Published var question = ""
    @Published var replies: [Reply] = []
    @Published var copyNotice = false
    @Published var isDemo = false
    @Published var connected = false
    private var watchTask: Task<Void, Never>?
    private var answerTask: Task<Void, Never>?
    private var generation = UUID()
    private var captureGeneration = UUID()
    private var activeSocket = ""
    private var connectionFingerprint = ""

    var selectedWindow: TerminalWindow? { windows.first { $0.id == selectedID } }
    var canAsk: Bool { !context.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !asking }

    func refresh(using preferences: Preferences) async {
        guard !refreshing, !isDemo else { return }
        refreshing = true
        defer { refreshing = false }
        let client = preferences.client
        if activeSocket != client.socket {
            clearCapture()
            selectedID = nil
            activeSocket = client.socket
        }
        let token = captureGeneration
        let fingerprint = client.executable + "\n" + client.socket
        do {
            let listed = try await client.listWindows()
            guard token == captureGeneration, fingerprint == preferences.kittenPath + "\n" + preferences.socket else { return }
            connectionFingerprint = fingerprint
            windows = listed
            guard !listed.isEmpty else { throw SidebandError.message("Kitty has no open terminal windows.") }
            if let selectedID, !listed.contains(where: { $0.id == selectedID }) {
                self.selectedID = nil
                setWatch(false, preferences: preferences)
                clearCapture()
                self.error = "The selected terminal closed. Choose another terminal, then refresh."
                return
            }
            if selectedID == nil { selectedID = (listed.first(where: \.focused) ?? listed[0]).id }
            guard let id = selectedID else { return }
            let captureScope = scope
            let text = try await client.capture(windowID: id, scope: captureScope)
            guard token == captureGeneration, id == selectedID, captureScope == scope,
                  fingerprint == preferences.kittenPath + "\n" + preferences.socket else { return }
            let filtered = PrivacyFilter.sanitize(text)
            context = filtered.text
            redactions = filtered.redactions
            truncated = filtered.truncated || text.hasPrefix("[Earlier terminal output omitted]")
            edited = false
            capturedAt = Date()
            connected = true
            error = nil
        } catch {
            guard token == captureGeneration else { return }
            self.error = error.localizedDescription
            connected = false
            watch = false
            watchTask?.cancel()
        }
    }

    func selectWindow(_ id: Int?, preferences: Preferences) {
        guard id != selectedID else { return }
        selectedID = id
        clearCapture()
        // A pending previous capture must finish before this one starts.
        Task {
            while refreshing { try? await Task.sleep(for: .milliseconds(30)) }
            await refresh(using: preferences)
        }
    }

    func setWatch(_ enabled: Bool, preferences: Preferences) {
        watchTask?.cancel()
        watch = enabled
        if !enabled { captureGeneration = UUID() }
        guard enabled, !isDemo else { return }
        edited = false
        watchTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refresh(using: preferences)
                guard self.watch else { return }
                do { try await Task.sleep(for: .seconds(max(1, preferences.interval))) }
                catch { return }
            }
        }
    }

    func editContext(_ value: String, preferences: Preferences) {
        setWatch(false, preferences: preferences)
        context = value
        edited = true
    }

    func changeScope(_ value: CaptureScope, preferences: Preferences) {
        guard scope != value else { return }
        scope = value
        clearCapture()
        Task {
            while refreshing { try? await Task.sleep(for: .milliseconds(30)) }
            await refresh(using: preferences)
        }
    }

    func ask(_ preset: String? = nil, preferences: Preferences) {
        guard canAsk else { return }
        let asked = (preset ?? question).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !asked.isEmpty else { return }
        // Freeze Watch while reviewing/sending this precise preview.
        setWatch(false, preferences: preferences)
        let filtered = PrivacyFilter.sanitize(context)
        context = filtered.text
        redactions += filtered.redactions
        let snapshot = context
        let time = capturedAt ?? Date()
        let token = generation
        let history = replies.map { ConversationTurn(question: $0.question, answer: $0.answer) }
        do {
            let configuration = try preferences.configuration()
            asking = true
            question = ""
            error = nil
            answerTask = Task {
                do {
                    let answer = try await Assistant.ask(configuration: configuration, context: snapshot, question: asked, history: history)
                    guard !Task.isCancelled, token == generation else { return }
                    replies.append(Reply(question: asked, answer: answer, capturedAt: time, provider: configuration.provider.rawValue))
                    asking = false
                } catch {
                    guard !Task.isCancelled, token == generation else { return }
                    self.error = error.localizedDescription
                    question = asked
                    asking = false
                }
            }
        } catch { self.error = error.localizedDescription }
    }

    func cancelAnswer() {
        answerTask?.cancel()
        answerTask = nil
        asking = false
    }

    func copyForChatGPT(preferences: Preferences) {
        guard !context.isEmpty else { return }
        setWatch(false, preferences: preferences)
        let filtered = PrivacyFilter.sanitize(context)
        context = filtered.text
        redactions += filtered.redactions
        let asked = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = Assistant.instructions + "\n\n" + Assistant.prompt(context: context,
            question: asked.isEmpty ? "Explain what is happening and suggest the next useful step." : asked,
            history: replies.map { .init(question: $0.question, answer: $0.answer) })
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copyNotice = true
    }

    func clearCapture() {
        generation = UUID()
        captureGeneration = UUID()
        cancelAnswer()
        context = ""; capturedAt = nil; redactions = 0; truncated = false; edited = false
        replies = []; error = nil; connected = false
    }

    func forget(preferences: Preferences) {
        setWatch(false, preferences: preferences)
        clearCapture()
        windows = []; selectedID = nil; question = ""
    }

    func connectionChanged(preferences: Preferences) {
        guard connectionFingerprint != preferences.kittenPath + "\n" + preferences.socket else { return }
        forget(preferences: preferences)
    }

    func loadDemo() {
        isDemo = true
        selectedID = 4
        windows = [.init(id: 4, title: "slideshow · zsh", tab: "Studio", cwd: "~/Workspace/OJ_Create", focused: true)]
        context = """
        ➜ OJ_Create slideshow film.yaml
        Selecting clips in capture-time order…
        Media: 02:41  ·  Music: 03:12
        12 clips selected, 3 clips omitted
        [ffmpeg] Output ready: film.mp4
        ➜ OJ_Create
        """
        capturedAt = Date()
        connected = true
    }
}
