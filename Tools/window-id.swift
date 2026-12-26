import CoreGraphics
import Foundation

// Prints the number of the largest on-screen window belonging to a process.
// With --largest-display, switches the main display to its largest mode up to 1920 wide instead.
if CommandLine.arguments[1] == "--largest-display" {
    let modes = CGDisplayCopyAllDisplayModes(CGMainDisplayID(), nil) as? [CGDisplayMode] ?? []
    if let m = modes.filter({ $0.width <= 1920 }).max(by: { $0.width * $0.height < $1.width * $1.height }) {
        // A plain mode change would end with this process.
        var config: CGDisplayConfigRef?
        CGBeginDisplayConfiguration(&config)
        CGConfigureDisplayWithDisplayMode(config, CGMainDisplayID(), m, nil)
        CGCompleteDisplayConfiguration(config, .forSession)
        print("Display \(m.width) × \(m.height) of \(modes.count) modes")
    }
    exit(0)
}
let pid = Int(CommandLine.arguments[1])!
let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
func area(_ w: [String: Any]) -> Double {
    let b = w[kCGWindowBounds as String] as? [String: Double] ?? [:]
    return (b["Width"] ?? 0) * (b["Height"] ?? 0)
}
guard let w = all.filter({ $0[kCGWindowOwnerPID as String] as? Int == pid }).max(by: { area($0) < area($1) }) else { exit(1) }
print(w[kCGWindowNumber as String] as! Int)
