import Foundation

public enum CaptureScope: String, CaseIterable, Identifiable, Sendable {
    case screen, all, lastCommand = "last_cmd_output", selection
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .screen: return "Screen"
        case .all: return "Scrollback"
        case .lastCommand: return "Last command"
        case .selection: return "Selection"
        }
    }
}

public struct TerminalWindow: Identifiable, Equatable, Sendable {
    public let id: Int
    public let title: String
    public let tab: String
    public let cwd: String
    public let focused: Bool

    public init(id: Int, title: String, tab: String, cwd: String, focused: Bool) {
        self.id = id; self.title = title; self.tab = tab; self.cwd = cwd; self.focused = focused
    }

    public static func decode(_ data: Data) throws -> [TerminalWindow] {
        struct OSWindow: Decodable { let tabs: [Tab] }
        struct Tab: Decodable { let title: String?; let windows: [Window] }
        struct Window: Decodable {
            let id: Int; let title: String?; let cwd: String?; let is_focused: Bool?
            let foreground_processes: [Foreground]?
        }
        struct Foreground: Decodable { let cwd: String? }
        return try JSONDecoder().decode([OSWindow].self, from: data).flatMap { os in
            os.tabs.flatMap { tab in
                tab.windows.map { window in
                    TerminalWindow(id: window.id, title: window.title ?? "Window \(window.id)",
                                   tab: tab.title ?? "Kitty", cwd: window.foreground_processes?.first?.cwd ?? window.cwd ?? "",
                                   focused: window.is_focused ?? false)
                }
            }
        }
    }
}

public struct KittyClient: Sendable {
    public let executable: String
    public let socket: String

    public init(executable: String, socket: String) {
        self.executable = executable; self.socket = socket
    }

    // This type has no general-purpose remote-control entry point.
    public func listWindows() async throws -> [TerminalWindow] {
        let result = try await command(["ls"])
        return try TerminalWindow.decode(Data(result.utf8))
    }

    public func capture(windowID: Int, scope: CaptureScope) async throws -> String {
        try await command(["get-text", "--match", "id:\(windowID)", "--extent", scope.rawValue])
    }

    private func command(_ arguments: [String]) async throws -> String {
        guard socket.hasPrefix("unix:"), socket.count > 5 else {
            throw SidebandError.message("Choose a Kitty Unix socket in Settings. TCP connections are not supported.")
        }
        return try await Task.detached {
            try ProcessRunner.run(executable: executable,
                arguments: ["@", "--to", socket, "--use-password", "never"] + arguments)
        }.value
    }

    public static func findExecutable() -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = ["/Applications/kitty.app/Contents/MacOS/kitten",
                          home + "/Applications/kitty.app/Contents/MacOS/kitten",
                          "/opt/homebrew/bin/kitten", "/usr/local/bin/kitten", home + "/.local/bin/kitten"]
        return candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) ?? candidates[0]
    }

    public static func discoverSockets() -> [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let directory = home.appendingPathComponent(".local/state/sideband")
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix("kitty-") }
            .sorted { $0.path < $1.path }.map { "unix:" + $0.path }
    }
}

public enum SidebandError: LocalizedError {
    case message(String)
    public var errorDescription: String? { if case .message(let message) = self { return message }; return nil }
}
