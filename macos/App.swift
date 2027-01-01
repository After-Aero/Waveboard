import AppKit
import ServiceManagement
import OSLog

private let uiLog = Logger(subsystem: "io.github.after-aero.Waveboard", category: "Menu")

final class Header: NSView {
    let title = NSTextField(labelWithString: "Waveboard")
    let detail = NSTextField(labelWithString: "")
    let activity = NSTextField(labelWithString: "")
    let dot = NSView()
    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 265, height: 83))
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.frame = NSRect(x: 15, y: 54, width: 235, height: 19)
        detail.font = .systemFont(ofSize: 13, weight: .medium)
        detail.frame = NSRect(x: 30, y: 31, width: 220, height: 18)
        dot.frame = NSRect(x: 17, y: 36, width: 8, height: 8)
        dot.wantsLayer = true; dot.layer?.cornerRadius = 4
        activity.font = .systemFont(ofSize: 12)
        activity.textColor = .secondaryLabelColor
        activity.frame = NSRect(x: 15, y: 9, width: 239, height: 17)
        activity.lineBreakMode = .byTruncatingTail
        for v in [title, detail, dot, activity] { addSubview(v) }
    }
    required init?(coder: NSCoder) { fatalError() }
}

final class MenuApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let sync = Sync()
    let menu = NSMenu()
    let header = Header()
    let status = NSStatusBar.system.statusItem(withLength: 34)
    let badge = NSView()
    let devices = NSMenu()
    let deviceMenu = NSMenuItem()
    let pause = NSMenuItem()
    let login = NSMenuItem()
    let again = NSMenuItem()
    var pairing: Pairing?
    var profiles: [Tablet] = []
    var active = Tablet.unpaired
    var testing = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: "PairedTablets"),
           let saved = try? JSONDecoder().decode([Tablet].self, from: data), !saved.isEmpty {
            profiles = saved
        }
        active = profiles.first { $0.serial == defaults.string(forKey: "SelectedTablet") } ?? profiles.first ?? .unpaired
        if let button = status.button {
            button.image = symbol("clipboard", size: 16)
            button.setAccessibilityLabel("Waveboard")
            badge.wantsLayer = true
            badge.layer?.cornerRadius = 4
            badge.layer?.borderWidth = 0.6
            badge.layer?.borderColor = NSColor.black.withAlphaComponent(0.25).cgColor
            badge.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.widthAnchor.constraint(equalToConstant: 8),
                badge.heightAnchor.constraint(equalToConstant: 8),
                badge.centerXAnchor.constraint(equalTo: button.centerXAnchor, constant: 8),
                badge.centerYAnchor.constraint(equalTo: button.centerYAnchor, constant: 5)
            ])
        }
        status.menu = menu
        menu.autoenablesItems = false
        menu.delegate = self
        let info = NSMenuItem()
        info.view = header; menu.addItem(info)
        menu.addItem(.separator())
        add(pause, "Pause Syncing", "pause.circle", #selector(togglePause))
        add(again, "Reconnect", "arrow.clockwise", #selector(reconnect))
        menu.addItem(.separator())
        add(deviceMenu, "Device", "ipad", nil)
        deviceMenu.submenu = devices
        add(NSMenuItem(), "Pair This Device…", "plus.circle", #selector(openPairing))
        menu.addItem(.separator())
        add(login, "Launch at Login", nil, #selector(toggleLogin))
        add(NSMenuItem(), "Connection Help…", "questionmark.circle", #selector(help))
        menu.addItem(.separator())
        let quit = NSMenuItem()
        add(quit, "Quit Waveboard", nil, #selector(exitApp))
        quit.keyEquivalent = "q"
        updateDeviceMenu()
        refreshLogin()
        sync.onChange = { [weak self] in self?.refresh() }
        uiLog.info("Menu ready. Launch at Login: \(self.login.state == .on, privacy: .public)")
        if testing || profiles.isEmpty { refresh(); return }
        sync.start(active)
    }

    func symbol(_ name: String, size: CGFloat = 14) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: .medium))
    }

    func add(_ item: NSMenuItem, _ title: String, _ icon: String?, _ action: Selector?) {
        item.title = title; item.target = self; item.action = action
        if let icon { item.image = symbol(icon) }
        menu.addItem(item)
    }

    func refresh() {
        if profiles.isEmpty {
            header.dot.layer?.backgroundColor = NSColor.systemGray.cgColor
            badge.layer?.backgroundColor = NSColor.systemGray.cgColor
            status.button?.toolTip = "Waveboard · No device paired"
            header.detail.stringValue = "No device paired"
            header.activity.stringValue = "Choose Pair This Device to begin"
            pause.isEnabled = false
            again.isEnabled = false
            return
        }
        pause.isEnabled = true
        let color: NSColor
        switch sync.state {
        case .connected: color = .systemGreen
        case .finding: color = .systemOrange
        case .paused, .offline: color = .systemGray
        case .failure: color = .systemRed
        }
        header.dot.layer?.backgroundColor = color.cgColor
        badge.layer?.backgroundColor = color.cgColor
        let paused = sync.state == .paused
        status.button?.image = symbol(paused ? "pause.circle" : "clipboard", size: 16)
        status.button?.toolTip = "Waveboard · \(active.name) · \(sync.state.description)"
        status.button?.setAccessibilityValue(sync.state.description)
        header.detail.stringValue = sync.state.description
        if !sync.hint.isEmpty {
            header.activity.stringValue = sync.hint
        } else if let last = sync.lastCopy {
            let when = last.formatted(date: Calendar.current.isDateInToday(last) ? .omitted : .abbreviated,
                                      time: .standard)
            header.activity.stringValue = "Last copy · \(when)"
        } else {
            header.activity.stringValue = paused ? "Clipboard sharing is paused" : "Copy on Android, paste on Mac"
        }
        pause.title = paused ? "Resume Syncing" : "Pause Syncing"
        pause.image = symbol(paused ? "play.circle" : "pause.circle")
        again.isEnabled = !paused
    }

    func updateDeviceMenu() {
        devices.removeAllItems()
        deviceMenu.isHidden = profiles.isEmpty
        deviceMenu.title = active.name
        for profile in profiles {
            let name = profiles.filter { $0.name == profile.name }.count > 1 ?
                "\(profile.name) · \(profile.serial.suffix(5))" : profile.name
            let item = NSMenuItem(title: name, action: #selector(choose(_:)), keyEquivalent: "")
            item.representedObject = profile.serial; item.target = self
            item.state = profile == active ? .on : .off
            devices.addItem(item)
        }
    }

    func select(_ device: Tablet, address: String? = nil) {
        active = profiles.first { $0.serial == device.serial } ?? device
        if !profiles.contains(where: { $0.serial == device.serial }) { profiles.append(device) }
        UserDefaults.standard.set(try? JSONEncoder().encode(profiles), forKey: "PairedTablets")
        UserDefaults.standard.set(device.serial, forKey: "SelectedTablet")
        updateDeviceMenu()
        sync.start(active, address: address)
    }

    @objc func choose(_ sender: NSMenuItem) {
        guard let serial = sender.representedObject as? String,
              let selected = profiles.first(where: { $0.serial == serial }), selected != active else { return }
        select(selected)
    }

    func menuWillOpen(_ menu: NSMenu) { refreshLogin(); refresh() }
    func refreshLogin() {
        switch SMAppService.mainApp.status {
        case .enabled: login.state = .on
        case .requiresApproval: login.state = .mixed
        default: login.state = .off
        }
    }

    @objc func toggleLogin() {
        let service = SMAppService.mainApp
        defer { refreshLogin() }
        do {
            if service.status == .enabled { try service.unregister(); return }
            if service.status != .requiresApproval { try service.register() }
            if service.status == .requiresApproval { promptForApproval() }
        } catch {
            if service.status == .requiresApproval { promptForApproval(); return }
            let alert = NSAlert(error: error)
            alert.messageText = "Couldn’t change Launch at Login"
            alert.runModal()
        }
    }

    private func promptForApproval() {
        let alert = NSAlert()
        alert.messageText = "Check Login Items in System Settings"
        alert.informativeText = "macOS needs your approval before Waveboard can open at login."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { SMAppService.openSystemSettingsLoginItems() }
    }

    @objc func togglePause() {
        if sync.state == .paused { sync.start(active) } else { sync.pause() }
    }
    @objc func reconnect() { sync.start(active) }
    @objc func exitApp() { NSApp.terminate(nil) }

    @objc func openPairing() {
        if pairing == nil {
            let window = Pairing()
            window.completed = { [weak self] device, address in self?.select(device, address: address) }
            window.closed = { [weak self] in self?.pairing = nil }
            pairing = window
        }
        pairing?.open()
    }

    @objc func help() {
        let alert = NSAlert()
        alert.messageText = "Using Waveboard"
        alert.informativeText = """
        A green dot means the selected device is connected. Copy text on it, then use ⌘V on your Mac. Each copy replaces your Mac clipboard.

        Keep both devices on the same trusted Wi-Fi. Some guest networks block discovery. Wake your device and choose Reconnect. If wireless debugging is off, enable it on your device or connect USB and choose Pair This Device again.

        To add another device, choose Pair This Device. Switch sources in the menu named after your device.

        Pause or Quit stops clipboard syncing. Android debugging authorization is managed separately on the device.
        """
        alert.runModal()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let pairing { pairing.open() } else { status.button?.performClick(nil) }
        return true
    }
    func applicationWillTerminate(_ notification: Notification) { pairing?.panelClose(); sync.stop() }
}
