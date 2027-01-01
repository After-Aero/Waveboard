import Foundation
import Darwin

struct Tablet: Codable, Equatable {
    let serial: String
    let name: String
    static let unpaired = Tablet(serial: "", name: "No device")
}

struct Link {
    let serial: String
    static let adb = "/opt/homebrew/bin/adb"
    static let scrcpy = "/opt/homebrew/bin/scrcpy"
    static let service = "_adb-tls-connect._tcp"
    static let environment = ["PATH": "/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin",
                              "HOME": NSHomeDirectory(), "TMPDIR": NSTemporaryDirectory(),
                              "LANG": "en_US.UTF-8"]

    static func process(_ tool: String, _ arguments: [String]) -> Process {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = arguments
        p.environment = environment
        p.standardInput = FileHandle.nullDevice
        return p
    }

    // Only used off the main thread. Bonjour is a continuing browse, so take a bounded sample.
    static func output(_ tool: String, _ args: [String], seconds: Double = 7) -> String {
        let p = process(tool, args)
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return "" }
        let deadline = DispatchWorkItem {
            if p.isRunning { p.terminate() }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds, execute: deadline)
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        deadline.cancel()
        guard p.terminationStatus == 0 || tool == "/usr/bin/dns-sd" else { return "" }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func validService(_ name: String) -> Bool {
        let prefix = "adb-\(serial)-"
        return name.hasPrefix(prefix) && name.count > prefix.count &&
            name.dropFirst(prefix.count).allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
    }

    static func localAddress(_ host: String, _ port: String) -> String? {
        guard let n = UInt16(port), n > 0 else { return nil }
        var ipv4 = host
        if host.lowercased().hasSuffix(".local.") {
            var hints = addrinfo()
            hints.ai_family = AF_INET
            hints.ai_socktype = SOCK_STREAM
            var results: UnsafeMutablePointer<addrinfo>?
            guard getaddrinfo(host, nil, &hints, &results) == 0, let first = results else { return nil }
            defer { freeaddrinfo(first) }
            var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(first.pointee.ai_addr, first.pointee.ai_addrlen, &buf,
                              socklen_t(buf.count), nil, 0, NI_NUMERICHOST) == 0 else { return nil }
            ipv4 = String(cString: buf)
        }
        let parts = ipv4.components(separatedBy: ".")
        let bytes = parts.compactMap { UInt8($0) }
        guard parts.count == 4, bytes.count == 4,
              bytes[0] == 10 || (bytes[0] == 172 && (16...31).contains(bytes[1])) ||
              (bytes[0] == 192 && bytes[1] == 168) else { return nil }
        return bytes.map(String.init).joined(separator: ".") + ":\(n)"
    }

    func parse(_ records: String) -> String? {
        for line in records.split(whereSeparator: \.isNewline) {
            let item = line.split(whereSeparator: \.isWhitespace).map(String.init)
            if item.count >= 3, validService(item[0]), [Self.service, Self.service + "."].contains(item[1]) {
                let parts = item[2].components(separatedBy: ":")
                if parts.count == 2, let ip = Self.localAddress(parts[0], parts[1]) { return ip }
            }
            if item.count >= 6, item[1] == "SRV", item[0].hasSuffix("." + Self.service),
               validService(String(item[0].dropLast(Self.service.count + 1))),
               let ip = Self.localAddress(item[5], item[4]) { return ip }
        }
        return nil
    }

    func discover() -> String? {
        parse(Self.output(Self.adb, ["mdns", "services"])) ??
        parse(Self.output("/usr/bin/dns-sd", ["-Z", Self.service, "local."], seconds: 2))
    }

    func verified(_ address: String) -> Bool {
        Self.output(Self.adb, ["-s", address, "shell", "getprop", "ro.serialno"]) == serial &&
        Self.output(Self.adb, ["-s", address, "shell", "settings", "get", "global", "adb_wifi_enabled"]) == "1"
    }

    static func usbDevices(_ listing: String) -> [Tablet] {
        var devices: [Tablet] = []
        for line in listing.split(separator: "\n").dropFirst() {
            let item = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard item.count >= 2, item[1] == "device",
                  item.contains(where: { $0.hasPrefix("usb:") }),
                  !item[0].isEmpty, !item[0].hasPrefix("-") else { continue }
            let model = item.first { $0.hasPrefix("model:") }?.dropFirst(6) ?? "Android"
            devices.append(Tablet(serial: item[0], name: model.replacingOccurrences(of: "_", with: " ")))
        }
        return devices
    }

    struct Result {
        var address: String?
        var usbAttached = false
        var hint = "Wake your device on the same Wi-Fi"
    }

    func find(previous: String?, requestDebugging: Bool = false, cancelled: () -> Bool) -> Result {
        var result = Result()
        var devices: [String: String] = [:]
        let listing = Self.output(Self.adb, ["devices", "-l"])
        for line in listing.split(separator: "\n").dropFirst() {
            let item = line.split(whereSeparator: \.isWhitespace)
            if item.count > 1 { devices[String(item[0])] = String(item[1]) }
        }
        result.usbAttached = Self.usbDevices(listing).contains { $0.serial == serial }
        if let cached = previous, devices[cached] == "device", verified(cached) {
            result.address = cached
            return result
        }
        if !cancelled(), let address = discover(), !cancelled() {
            if devices[address] != "device" {
                if devices[address] == "offline" { _ = Self.output(Self.adb, ["disconnect", address]) }
                _ = Self.output(Self.adb, ["connect", address])
            }
            if verified(address) {
                result.address = address
                return result
            }
            result.hint = "Check your device for approval"
        }
        if devices[serial] == "unauthorized" { result.hint = "Allow this Mac on your device" }
        // Only the explicit Pair action may ask Android to switch debugging on.
        // Automatic reconnect and charging over USB must respect a manual switch-off.
        if requestDebugging && result.usbAttached && !cancelled() &&
            Self.output(Self.adb, ["-s", serial, "shell", "settings", "get", "global", "adb_wifi_enabled"]) == "0" &&
            !cancelled() {
            // Android presents its own network consent dialog when needed.
            _ = Self.output(Self.adb, ["-s", serial, "shell", "settings", "put", "global", "adb_wifi_enabled", "1"])
            result.hint = "Check your device for approval"
        } else if result.usbAttached && !requestDebugging && result.address == nil {
            result.hint = "Check wireless debugging or choose Pair This Device"
        }
        return result
    }
}
