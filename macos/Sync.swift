import Foundation
import OSLog

private let log = Logger(subsystem: "io.github.after-aero.Waveboard", category: "Sync")

enum SyncState: Equatable {
    case finding, connected, paused, offline, failure

    var description: String {
        switch self {
        case .finding: return "Connecting…"
        case .connected: return "Connected over Wi-Fi"
        case .paused: return "Sync paused"
        case .offline: return "Waiting for Wi-Fi"
        case .failure: return "Unable to sync"
        }
    }
}

final class Cancellation {
    private let lock = NSLock()
    private var stopped = false
    var cancelled: Bool { lock.lock(); defer { lock.unlock() }; return stopped }
    func cancel() { lock.lock(); stopped = true; lock.unlock() }
}

// All state and child-process ownership live on the main queue. ADB calls run off it.
final class Sync {
    var onChange: () -> Void = {}
    private(set) var tablet: Tablet = .unpaired
    private(set) var state: SyncState = .finding
    private(set) var hint = ""
    private(set) var lastCopy: Date?
    private var token = Cancellation()
    private var session: Process?
    private var previous: String?
    private var failures = 0

    private func show(_ new: SyncState, _ message: String = "") {
        if new != state { log.info("Clipboard state: \(new.description, privacy: .public)") }
        state = new
        hint = message
        onChange()
    }

    func stop() {
        token.cancel()
        if let p = session, p.isRunning { p.terminate() }
        session = nil
    }
    func pause() {
        stop()
        show(.paused)
    }
    func start(_ device: Tablet, address: String? = nil) {
        stop()
        if device != tablet { lastCopy = nil; previous = nil }
        tablet = device
        if let address = address { previous = address }
        failures = 0
        token = Cancellation()
        show(.finding)
        if !FileManager.default.isExecutableFile(atPath: Link.adb) ||
            !FileManager.default.isExecutableFile(atPath: Link.scrcpy) {
            show(.failure, "Check the adb and scrcpy installation")
            return
        }
        find(token)
    }

    private func find(_ ticket: Cancellation) {
        guard !ticket.cancelled else { return }
        let link = Link(serial: tablet.serial)
        let old = previous
        DispatchQueue.global(qos: .utility).async {
            let result = link.find(previous: old, cancelled: { ticket.cancelled })
            DispatchQueue.main.async {
                guard !ticket.cancelled else { return }
                if let address = result.address {
                    self.launch(address, ticket)
                } else {
                    self.retry(ticket, hint: result.hint)
                }
            }
        }
    }

    private func retry(_ ticket: Cancellation, hint: String) {
        guard !ticket.cancelled else { return }
        failures += 1
        show(.offline, hint)
        let delay = failures < 3 ? 3.0 : (failures < 10 ? 6.0 : 14.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self.find(ticket) }
    }

    private func launch(_ address: String, _ ticket: Cancellation) {
        guard !ticket.cancelled else { return }
        previous = address
        show(.finding)
        let p = Link.process(Link.scrcpy, ["-s", address, "--no-audio", "--no-video",
                                          "--no-window", "--no-power-on"])
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch {
            show(.failure, "Couldn’t open scrcpy")
            return
        }
        session = p
        // scrcpy logs successful transfers without logging the clipboard contents.
        DispatchQueue.global(qos: .utility).async {
            let output = pipe.fileHandleForReading
            var buffer = ""
            while true {
                let chunk = output.availableData
                if chunk.isEmpty { break }
                buffer += String(decoding: chunk, as: UTF8.self)
                while let end = buffer.firstIndex(of: "\n") {
                    let line = String(buffer[..<end])
                    buffer.removeSubrange(...end)
                    if line.contains("Device clipboard copied") || line.contains("INFO: Device:") ||
                       line.contains("Could not set clipboard") {
                        DispatchQueue.main.async {
                            guard !ticket.cancelled, self.session === p else { return }
                            if line.contains("Could not set clipboard") {
                                self.show(.failure, "Mac clipboard unavailable")
                            } else {
                                self.failures = 0
                                if line.contains("Device clipboard copied") { self.lastCopy = Date() }
                                self.show(.connected)
                            }
                        }
                    }
                }
                if buffer.count > 4096 { buffer = "" }
            }
            p.waitUntilExit()
            DispatchQueue.main.async {
                guard !ticket.cancelled, self.session === p else { return }
                self.session = nil
                self.retry(ticket, hint: "Waiting for your device to reconnect")
            }
        }
    }
}
