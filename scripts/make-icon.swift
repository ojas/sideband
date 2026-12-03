import AppKit

let destination = URL(fileURLWithPath: CommandLine.arguments[1])
let iconset = destination.appendingPathComponent("Sideband.iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let image = NSImage(size: NSSize(width: pixels, height: pixels))
        image.lockFocus()
        let unit = CGFloat(pixels) / 1024
        let bounds = NSRect(x: 70 * unit, y: 70 * unit, width: 884 * unit, height: 884 * unit)
        NSColor(red: 0.12, green: 0.13, blue: 0.14, alpha: 1).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 180 * unit, yRadius: 180 * unit).fill()
        NSColor(red: 0.91, green: 0.46, blue: 0.25, alpha: 1).setStroke()
        let path = NSBezierPath()
        path.lineWidth = 46 * unit
        path.lineCapStyle = .round
        for (x, low, high) in [(300, 395, 630), (440, 270, 755), (580, 350, 675), (720, 425, 600)] {
            path.move(to: NSPoint(x: CGFloat(x) * unit, y: CGFloat(low) * unit))
            path.line(to: NSPoint(x: CGFloat(x) * unit, y: CGFloat(high) * unit))
        }
        path.stroke()
        image.unlockFocus()
        let representation = NSBitmapImageRep(data: image.tiffRepresentation!)!
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try representation.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
    }
}
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", destination.appendingPathComponent("Sideband.icns").path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else { exit(1) }
try FileManager.default.removeItem(at: iconset)
