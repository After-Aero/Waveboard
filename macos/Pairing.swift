import AppKit

// USB is used once for Android's own authorization prompt. Verify the Wi-Fi
// transport before saving a profile or changing which clipboard is active.
final class Pairing: NSObject, NSWindowDelegate {
    private let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 440, height: 314),
                                styleMask: [.titled, .closable], backing: .buffered, defer: false)
    private let chooser = NSPopUpButton()
    private let note = NSTextField(wrappingLabelWithString: "")
    private let refresh = NSButton(title: "Refresh", target: nil, action: nil)
    private let pair = NSButton(title: "Pair", target: nil, action: nil)
    private var candidates: [Tablet] = []
    private var token = Cancellation()
    private var busy = false
    var completed: (Tablet, String) -> Void = { _, _ in }
    var closed: () -> Void = {}

    override init() {
        super.init()
        panel.title = "Pair This Device"
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        let box = panel.contentView!
        func add(_ v: NSView, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
            v.frame = NSRect(x: x, y: y, width: w, height: h)
            box.addSubview(v)
        }
        let title = NSTextField(labelWithString: "Add an Android device")
        title.font = .systemFont(ofSize: 19, weight: .semibold)
        add(title, 24, 261, 392, 29)
        let instructions = NSTextField(wrappingLabelWithString:
            "Connect an Android 11 or newer device by USB. Use the same trusted Wi-Fi as this Mac. Enable USB debugging, then choose “Always allow from this computer” on the device and tap Allow.")
        instructions.font = .systemFont(ofSize: 13)
        add(instructions, 24, 176, 392, 76)
        chooser.setAccessibilityLabel("USB device")
        add(chooser, 21, 143, 298, 30)
        refresh.target = self; refresh.action = #selector(scan)
        add(refresh, 321, 143, 98, 30)
        note.font = .systemFont(ofSize: 12)
        note.textColor = .secondaryLabelColor
        add(note, 24, 69, 392, 62)
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelPairing))
        cancel.keyEquivalent = "\u{1b}"
        add(cancel, 224, 18, 98, 32)
        pair.target = self; pair.action = #selector(pairDevice); pair.keyEquivalent = "\r"
        add(pair, 322, 18, 98, 32)
    }

    func open() {
        if !panel.isVisible { panel.center(); scan() }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func panelClose() { panel.close() }
    @objc private func cancelPairing() { panel.close() }
    func windowWillClose(_ notification: Notification) { token.cancel(); closed() }

    @objc private func scan() {
        guard !busy else { return }
        busy = true
        refresh.isEnabled = false; pair.isEnabled = false; chooser.isEnabled = false
        note.stringValue = "Looking for authorized USB devices…"
        let ticket = token
        DispatchQueue.global(qos: .userInitiated).async {
            let listing = Link.output(Link.adb, ["devices", "-l"])
            let found = Link.usbDevices(listing)
            DispatchQueue.main.async {
                guard !ticket.cancelled else { return }
                self.candidates = found
                self.chooser.removeAllItems()
                for device in found {
                    self.chooser.addItem(withTitle: "\(device.name)  ·  \(device.serial)")
                }
                self.busy = false
                self.refresh.isEnabled = true
                self.chooser.isEnabled = !found.isEmpty
                self.pair.isEnabled = !found.isEmpty
                if found.isEmpty {
                    self.chooser.addItem(withTitle: "No authorized USB device")
                    self.note.stringValue = listing.contains("unauthorized") ?
                        "Approve this Mac on the device, then click Refresh." :
                        "Connect with a USB data cable, unlock the device and click Refresh. Your current Wi-Fi session can stay connected."
                } else {
                    self.note.stringValue = "Pair requests wireless debugging. Approve only a trusted network. After the Wi-Fi check, this device will become your clipboard source."
                }
            }
        }
    }

    @objc private func pairDevice() {
        let index = chooser.indexOfSelectedItem
        guard !busy, candidates.indices.contains(index) else { return }
        let device = candidates[index], ticket = token
        busy = true
        refresh.isEnabled = false; pair.isEnabled = false; chooser.isEnabled = false
        note.stringValue = "Check your Android device for a wireless debugging prompt. Keep USB connected until pairing finishes."
        DispatchQueue.global(qos: .userInitiated).async {
            let link = Link(serial: device.serial)
            let prefix = ["-s", device.serial, "shell"]
            let matches = Link.output(Link.adb, prefix + ["getprop", "ro.serialno"]) == device.serial
            let capable = matches && Link.output(Link.adb, prefix + ["cmd", "adb", "is-wifi-supported"]) == "true"
            if capable {
                let end = Date().addingTimeInterval(60)
                var usbSeen = false
                while Date() < end && !ticket.cancelled {
                    let result = link.find(previous: nil, requestDebugging: !usbSeen, cancelled: { ticket.cancelled })
                    usbSeen = result.usbAttached
                    if let address = result.address {
                        DispatchQueue.main.async {
                            guard !ticket.cancelled else { return }
                            self.completed(device, address)
                            self.panel.close()
                        }
                        return
                    }
                    Thread.sleep(forTimeInterval: 1.5)
                }
            }
            DispatchQueue.main.async {
                guard !ticket.cancelled else { return }
                self.busy = false
                self.refresh.isEnabled = true; self.pair.isEnabled = true; self.chooser.isEnabled = true
                self.note.stringValue = !matches ? "Reconnect the USB cable and click Refresh." :
                    (capable ? "Wi-Fi verification timed out. Check the network and device authorization, then try again." :
                        "This device didn’t report support for Android wireless debugging.")
            }
        }
    }
}
