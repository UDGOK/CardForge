import CoreGraphics
import Foundation

// Prints the number of the largest on-screen window belonging to a process.
let pid = Int(CommandLine.arguments[1])!
let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
func area(_ w: [String: Any]) -> Double {
    let b = w[kCGWindowBounds as String] as? [String: Double] ?? [:]
    return (b["Width"] ?? 0) * (b["Height"] ?? 0)
}
guard let w = all.filter({ $0[kCGWindowOwnerPID as String] as? Int == pid }).max(by: { area($0) < area($1) }) else { exit(1) }
print(w[kCGWindowNumber as String] as! Int)
