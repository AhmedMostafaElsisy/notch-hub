import AppKit

// One NotchHub at a time: a second copy would take over the Claude hook socket and draw a second
// notch panel. Bring nothing up; the running copy stays as it is.
if let id = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier: id)
       .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
    exit(0)
}

DemoMode.prepareDataFolder()
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.run()
