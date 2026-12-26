import CardForgeCore
import Foundation
import IOKit
import Observation

/// Watches USB for iPhones using IOKit, then asks Apple's `devicectl` (part of
/// Xcode) or the open-source `ideviceinfo`, whichever is installed, for the
/// model and iOS version. It only reads; nothing is ever sent to the phone.
@MainActor @Observable
final class DeviceService {
    enum DetailSource: Equatable { case devicectl, ideviceinfo, none }

    private(set) var phones: [ConnectedPhone] = []
    private(set) var isRefreshing = false
    private(set) var detailSource: DetailSource = .none
    private(set) var hasChecked = false

    private var port: IONotificationPortRef?
    private var iterators: [io_iterator_t] = []
    private var refresh: Task<Void, Never>?

    func start() {
        guard port == nil, let p = IONotificationPortCreate(kIOMainPortDefault) else { return }
        port = p
        IONotificationPortSetDispatchQueue(p, .main)
        let me = Unmanaged.passUnretained(self).toOpaque()
        let changed: IOServiceMatchingCallback = { context, iterator in
            // Draining the iterator re-arms the notification.
            while case let s = IOIteratorNext(iterator), s != 0 { IOObjectRelease(s) }
            guard let context else { return }
            let service = Unmanaged<DeviceService>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { service.update() }
        }
        for kind in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var it: io_iterator_t = 0
            guard IOServiceAddMatchingNotification(p, kind, IOServiceMatching("IOUSBHostDevice"), changed, me, &it) == KERN_SUCCESS else { continue }
            while case let s = IOIteratorNext(it), s != 0 { IOObjectRelease(s) }
            iterators.append(it)
        }
        update()
    }

    func update() {
        refresh?.cancel()
        isRefreshing = true
        // Show the cable connection at once; details follow.
        let wired = Self.usbPhones()
        phones = wired.map { w in phones.first { $0.id == w.id } ?? w }
        refresh = Task {
            let (details, source) = await Task.detached { await Self.details() }.value
            guard !Task.isCancelled else { return }
            var merged = Self.usbPhones().map { usb in details.first { $0.id == usb.id }.map(usb.merging) ?? usb }
            merged += details.filter { d in d.link == .wireless && !merged.contains { $0.id == d.id } }
            phones = merged
            detailSource = source
            isRefreshing = false
            hasChecked = true
        }
    }

    // MARK: Sources

    /// iPhones on the USB bus right now.
    nonisolated static func usbPhones() -> [ConnectedPhone] {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostDevice"), &it) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(it) }
        var out: [ConnectedPhone] = []
        while case let device = IOIteratorNext(it), device != 0 {
            defer { IOObjectRelease(device) }
            func property(_ key: String) -> Any? { IORegistryEntryCreateCFProperty(device, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
            guard property("idVendor") as? Int == 0x05AC, property("USB Product Name") as? String == "iPhone",
                  let serial = property("USB Serial Number") as? String else { continue }
            out.append(ConnectedPhone(id: serial))
        }
        return out
    }

    nonisolated private static func details() async -> ([ConnectedPhone], DetailSource) {
        if let tool = devicectl() {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
            defer { try? FileManager.default.removeItem(at: file) }
            _ = try? await Shell.run(tool, ["list", "devices", "--timeout", "5", "--json-output", file.path], timeout: 20)
            if let data = try? Data(contentsOf: file), let phones = try? DeviceCtlParser.phones(from: data) { return (phones, .devicectl) }
        }
        for path in ["/opt/homebrew/bin/ideviceinfo", "/usr/local/bin/ideviceinfo"] where FileManager.default.isExecutableFile(atPath: path) {
            let text = try? await Shell.run(URL(fileURLWithPath: path), [], timeout: 8)
            return (text.flatMap(IDeviceInfoParser.phone).map { [$0] } ?? [], .ideviceinfo)
        }
        return ([], .none)
    }

    /// Looks inside the selected Xcode directly, because calling `xcrun` on a
    /// Mac without developer tools makes macOS offer to install them.
    nonisolated private static func devicectl() -> URL? {
        var roots = ["/Applications/Xcode.app/Contents/Developer"]
        if let link = try? FileManager.default.destinationOfSymbolicLink(atPath: "/var/db/xcode_select_link") { roots.insert(link, at: 0) }
        return roots.map { URL(fileURLWithPath: $0).appendingPathComponent("usr/bin/devicectl") }.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}

enum Shell {
    struct Failure: Error { var status: Int32 }

    // Separate queues, so rendering on the shared ones can't hold up a timeout.
    private static let timer = DispatchQueue(label: "app.cardforge.shell.timer", qos: .userInitiated)
    private static let reader = DispatchQueue(label: "app.cardforge.shell.reader", qos: .userInitiated, attributes: .concurrent)

    /// Runs a tool and returns its standard output, stopping it after `timeout` seconds.
    static func run(_ tool: URL, _ arguments: [String], timeout: Double) async throws -> String {
        let process = Process(), pipe = Pipe()
        process.executableURL = tool
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        try process.run()
        let watchdog = DispatchWorkItem { if process.isRunning { process.terminate() } }
        timer.asyncAfter(deadline: .now() + timeout, execute: watchdog)
        let data: Data = await withCheckedContinuation { c in
            reader.async { c.resume(returning: pipe.fileHandleForReading.readDataToEndOfFile()) }
        }
        process.waitUntilExit()
        watchdog.cancel()
        guard process.terminationStatus == 0 else { throw Failure(status: process.terminationStatus) }
        return String(decoding: data, as: UTF8.self)
    }
}
