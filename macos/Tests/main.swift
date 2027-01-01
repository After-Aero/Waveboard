import AppKit
import ServiceManagement

let link = Link(serial: "VALID")
// All device identifiers and addresses in these tests are fictional.
let row = "adb-VALID-abc123  _adb-tls-connect._tcp  192.168.10.11:33120"
precondition(link.parse(row) == "192.168.10.11:33120")
precondition(link.parse(row.replacingOccurrences(of: "VALID", with: "OTHER")) == nil)
precondition(link.parse(row.replacingOccurrences(of: "192.168.10.11", with:"203.0.113.1")) == nil)
precondition(link.parse(row.replacingOccurrences(of: "-tls-connect", with: "-tls-pairing")) == nil)
precondition(link.parse("adb-VALID-abc123._adb-tls-connect._tcp SRV 0 0 38671 10.1.1.1") == "10.1.1.1:38671")
precondition(link.parse("adb-VALID-abc123.other._adb-tls-connect._tcp SRV 0 0 38671 10.1.1.1") == nil)
precondition(link.parse("adb-VALID-abc123 _adb-tls-connect._tcp 127.0.0.1:1234") == nil)
precondition(link.parse("adb-VALID-abc123 _adb-tls-connect._tcp 192.168.10.11:65536") == nil)
let listing = """
List of devices attached
TEST123 device usb:abc model:Example_Device
192.168.2.3:38912 device model:Example_Device
NEW123 device usb:def model:Other_Tablet
NO123 unauthorized usb:123
"""
let devices = Link.usbDevices(listing)
precondition(devices == [Tablet(serial: "TEST123", name: "Example Device"), Tablet(serial: "NEW123", name: "Other Tablet")])
print("Targeting, network and USB list tests passed")

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let ui = MenuApp()
ui.testing = true
ui.profiles = [devices[0]]
ui.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
let titles = ui.menu.items.map(\.title)
print("Menu:",titles.filter { !$0.isEmpty }.joined(separator:" / "))
for item in ["Launch at Login","Pair This Device…","Reconnect","Pause Syncing","Quit Waveboard"] {
    guard let button = ui.menu.item(withTitle:item),button.action != nil,button.isEnabled else { fatalError(item) }
}
precondition(ui.status.button?.image != nil)
precondition(ui.login.state != .on && ui.deviceMenu.submenu?.items.first?.state == .on)
ui.sync.pause()
precondition(ui.pause.title == "Resume Syncing" && !ui.again.isEnabled)
precondition(ui.status.button?.image != nil)
let testPanel = Pairing()
testPanel.panelClose()
print("Menu, Pause, signed-out launch preference and pairing panel initialized")
if CommandLine.arguments.contains("--simulate") {
    let setup = Link(serial: "CABLED")
    let marker = FileManager.default.currentDirectoryPath + "/build/check/requested"
    precondition(setup.find(previous: nil, cancelled: { false }).usbAttached)
    precondition(!FileManager.default.fileExists(atPath: marker))
    _ = setup.find(previous: nil, requestDebugging: true, cancelled: { false })
    precondition(FileManager.default.fileExists(atPath: marker))
    print("Only explicit pairing can request wireless debugging over USB")
    ui.togglePause()
    func spin(_ seconds: TimeInterval) {
        let until = Date().addingTimeInterval(seconds)
        while Date() < until { _ = RunLoop.main.run(mode:.default, before:Date().addingTimeInterval(0.03)) }
    }
    spin(0.9)
    precondition(ui.sync.state == .connected && ui.sync.lastCopy != nil)
    ui.togglePause()
    spin(0.2)
    precondition(ui.sync.state == .paused)
    ui.togglePause()
    spin(0.6)
    precondition(ui.sync.state == .connected)
    ui.reconnect()
    spin(0.6)
    precondition(ui.sync.state == .connected)
    ui.sync.stop()
    print("Mocked start, copy signal, pause, resume, reconnect and quit passed")
}
NSStatusBar.system.removeStatusItem(ui.status)

// Render app-owned views into local bitmaps without showing a window.
func render(_ view: NSView, name: String) {
    view.layoutSubtreeIfNeeded()
    let area = view.bounds
    let image = view.bitmapImageRepForCachingDisplay(in: area)!
    view.cacheDisplay(in: area, to: image)
    let url = URL(fileURLWithPath: "build/check/" + name + ".png")
    try! image.representation(using: .png, properties: [:])!.write(to: url)
}
let h = NSView(frame:ui.header.bounds)
h.wantsLayer = true
h.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
h.addSubview(ui.header)
render(h,name:"header")
let pairingPreview = Pairing()
pairingPreview.preview()
render(pairingPreview.previewContent,name:"pairing")
if CommandLine.arguments.contains("--simulate") {
    let mock = Pairing()
    var paired: Tablet?
    mock.completed = { tablet, address in
        precondition(address == "192.168.2.4:38823")
        paired = tablet
    }
    mock.startMockScan()
    let deadline = Date().addingTimeInterval(6)
    while !mock.ready && Date() < deadline {
        _ = RunLoop.main.run(mode:.default, before:Date().addingTimeInterval(0.03))
    }
    precondition(mock.ready)
    mock.selectMock()
    while paired == nil && Date() < deadline {
        _ = RunLoop.main.run(mode:.default, before:Date().addingTimeInterval(0.03))
    }
    precondition(paired == Tablet(serial: "NEW123", name: "Other Tablet"))
    print("Pairing simulation passed with a second authorized tablet and two wireless services")
}
