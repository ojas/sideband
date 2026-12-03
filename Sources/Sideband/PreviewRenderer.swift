import SwiftUI

/// Renders the actual SwiftUI view for CI review, using a local fixture only.
@MainActor
enum PreviewRenderer {
    static func render(to path: String) -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let model = CompanionModel()
        model.loadDemo()
        let defaults = UserDefaults(suiteName: "net.ojas.sideband.preview")!
        defaults.removePersistentDomain(forName: "net.ojas.sideband.preview")
        let preferences = Preferences(defaults: defaults)
        preferences.socket = ""
        let view = ContentView().environmentObject(model).environmentObject(preferences)
            .environment(\.colorScheme, .dark)
        let hosting = NSHostingView(rootView: view)
        let frame = NSRect(x: 0, y: 0, width: 540, height: 860)
        let window = NSWindow(contentRect: frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Sideband"
        window.contentView = hosting
        hosting.frame = frame
        window.orderFrontRegardless()
        // Let SwiftUI lay out before asking AppKit for an offscreen representation.
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        hosting.layoutSubtreeIfNeeded()
        guard let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            fputs("Could not render Sideband preview.\n", stderr); exit(1)
        }
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        do {
            guard let png = bitmap.representation(using: .png, properties: [:]) else { exit(1) }
            try png.write(to: URL(fileURLWithPath: path))
            exit(0)
        } catch { fputs("Could not write Sideband preview: \(error)\n", stderr); exit(1) }
    }
}
