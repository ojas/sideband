import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

public enum ProcessRunner {
    /// Run only an explicit executable and argument array. No shell interpolation.
    public static func run(executable: String, arguments: [String], timeout: TimeInterval = 8,
                           byteLimit: Int = 1_048_576) throws -> String {
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            throw SidebandError.message("Cannot find kitten at \(executable). Set its path in Settings.")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        let stdout = Pipe(), stderr = Pipe()
        process.standardOutput = stdout; process.standardError = stderr
        let out = BoundedBuffer(limit: byteLimit), err = BoundedBuffer(limit: 16_384)
        try process.run()
        let readers = DispatchGroup()
        for (pipe, buffer) in [(stdout, out), (stderr, err)] {
            readers.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                while let chunk = try? pipe.fileHandleForReading.read(upToCount: 8192), !chunk.isEmpty {
                    buffer.append(chunk)
                }
                readers.leave()
            }
        }
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        let timedOut = process.isRunning
        if timedOut {
            process.terminate()
            let grace = Date().addingTimeInterval(0.3)
            while process.isRunning && Date() < grace { Thread.sleep(forTimeInterval: 0.01) }
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
        process.waitUntilExit()
        // Avoid an inherited file descriptor in a child holding the caller forever.
        guard readers.wait(timeout: .now() + 2) == .success else {
            throw SidebandError.message("Kitty did not close its output stream. Try reconnecting.")
        }
        if timedOut { throw SidebandError.message("Kitty did not respond within \(Int(timeout)) seconds. Check its socket and restart Kitty after changing listen_on.") }
        guard process.terminationStatus == 0 else {
            let detail = PrivacyFilter.sanitize(err.text).text.trimmingCharacters(in: .whitespacesAndNewlines)
            throw SidebandError.message(detail.isEmpty ? "Kitty exited with status \(process.terminationStatus)." : detail)
        }
        return out.wasTruncated ? "[Earlier terminal output omitted]\n" + out.text : out.text
    }
}

private final class BoundedBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    private var truncated = false
    let limit: Int
    init(limit: Int) { self.limit = max(1, limit) }
    func append(_ chunk: Data) {
        lock.lock(); defer { lock.unlock() }
        data.append(chunk)
        if data.count > limit { data.removeFirst(data.count - limit); truncated = true }
    }
    var text: String { lock.lock(); defer { lock.unlock() }; return String(decoding: data, as: UTF8.self) }
    var wasTruncated: Bool { lock.lock(); defer { lock.unlock() }; return truncated }
}
