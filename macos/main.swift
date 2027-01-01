import AppKit

let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let delegate = MenuApp()
application.delegate = delegate
application.run()
