import XCTest
import SidebandCore
@testable import Sideband

@MainActor
final class CompanionModelTests: XCTestCase {
    private func fixture(delay: Bool = false) throws -> (URL, Preferences) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let executable = directory.appendingPathComponent("kitten")
        let script = """
        #!/bin/sh
        shift 5
        case "$1" in
          ls) echo '[{"tabs":[{"title":"test","windows":[{"id":4,"title":"one","is_focused":true},{"id":8,"title":"two"}]}]}]' ;;
          get-text) \(delay ? "sleep 0.3;" : "") echo "capture $3 $5" ;;
          *) exit 1 ;;
        esac
        """
        try script.write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let defaults = UserDefaults(suiteName: "net.ojas.sideband.tests.\(UUID().uuidString)")!
        let preferences = Preferences(defaults: defaults)
        preferences.kittenPath = executable.path
        preferences.socket = "unix:/test/kitty"
        return (directory, preferences)
    }

    func testFirstRefreshCapturesAndSelectsFocusedWindow() async throws {
        let (directory, preferences) = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = CompanionModel()
        await model.refresh(using: preferences)
        XCTAssertEqual(model.selectedID, 4)
        XCTAssertTrue(model.context.contains("capture id:4 screen"))
        XCTAssertNotNil(model.capturedAt)
        XCTAssertTrue(model.connected)
        XCTAssertFalse(model.watch)
        XCTAssertFalse(model.asking)
        XCTAssertNil(model.error)
    }

    func testCaptureRemainsPinnedAcrossFocus() async throws {
        let (directory, preferences) = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = CompanionModel()
        await model.refresh(using: preferences)
        model.selectedID = 8
        await model.refresh(using: preferences)
        XCTAssertEqual(model.selectedID, 8)
        XCTAssertTrue(model.context.contains("id:8"))
    }

    func testEditRejectsAnInFlightWatchCapture() async throws {
        let (directory, preferences) = try fixture(delay: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = CompanionModel()
        await model.refresh(using: preferences)
        model.setWatch(true, preferences: preferences)
        try await Task.sleep(for: .milliseconds(100))
        model.editContext("My reviewed context", preferences: preferences)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertFalse(model.watch)
        XCTAssertTrue(model.edited)
        XCTAssertEqual(model.context, "My reviewed context")
        XCTAssertFalse(model.asking)
    }

    func testForgetRejectsPendingCapture() async throws {
        let (directory, preferences) = try fixture(delay: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = CompanionModel()
        let pending = Task { await model.refresh(using: preferences) }
        try await Task.sleep(for: .milliseconds(100))
        model.forget(preferences: preferences)
        await pending.value
        XCTAssertEqual(model.context, "")
        XCTAssertNil(model.capturedAt)
        XCTAssertTrue(model.windows.isEmpty)
        XCTAssertFalse(model.watch)
    }

    func testClosedTerminalStopsWatchingWithoutFollowingAnotherWindow() async throws {
        let (directory, preferences) = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = CompanionModel()
        await model.refresh(using: preferences)
        model.selectedID = 999
        model.watch = true
        await model.refresh(using: preferences)
        XCTAssertFalse(model.watch)
        XCTAssertNil(model.selectedID)
        XCTAssertTrue(model.context.isEmpty)
        XCTAssertTrue(model.error?.contains("closed") ?? false)
    }

    func testChangingConnectionClearsPrivateSession() async throws {
        let (directory, preferences) = try fixture()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = CompanionModel()
        await model.refresh(using: preferences)
        preferences.socket = "unix:/different/kitty"
        model.connectionChanged(preferences: preferences)
        XCTAssertTrue(model.context.isEmpty)
        XCTAssertTrue(model.replies.isEmpty)
        XCTAssertFalse(model.watch)
    }
}
