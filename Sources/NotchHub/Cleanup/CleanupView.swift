import AppKit
import NotchHubCore
import SwiftUI

/// A small window: pick what to clear, see how much space it frees, confirm.
@MainActor
final class CleanupWindowController {
    private var window: NSWindow?
    private let cleaner: StorageCleaner

    init(cleaner: StorageCleaner) { self.cleaner = cleaner }

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 440),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "Clean Up Storage"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: CleanupView().environmentObject(cleaner))
            w.center()
            window = w
        }
        cleaner.scan()
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

struct CleanupView: View {
    @EnvironmentObject var cleaner: StorageCleaner

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Clears files that apps and developer tools rebuild on their own. Your documents, photos, projects and Xcode archives are never touched.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                ForEach(cleaner.categories) { c in
                    Toggle(isOn: binding(c.id)) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.title)
                                Text(c.detail).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(sizeText(c.id)).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.checkbox)
                    .padding(.vertical, 6)
                    .disabled(cleaner.cleaning)
                    if c.id != cleaner.categories.last?.id { Divider() }
                }
            }
            .padding(.horizontal, 12)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))

            if let r = cleaner.lastResult {
                Label(resultText(r), systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout)
            }

            HStack {
                Button("Rescan") { cleaner.scan() }.disabled(cleaner.scanning || cleaner.cleaning)
                if cleaner.scanning || cleaner.cleaning {
                    ProgressView().controlSize(.small)
                    Text(cleaner.cleaning ? "Cleaning…" : "Measuring…").foregroundStyle(.secondary)
                }
                Spacer()
                // No keyboard shortcut on purpose: deleting must always be a click.
                Button("Clean \(ByteText.format(cleaner.selectedTotal))") { confirmAndClean() }
                    .disabled(cleaner.scanning || cleaner.cleaning || cleaner.selectedTotal == 0)
            }
        }
        .padding(20)
        .frame(width: 460)
    }

    /// Asks first. Return and Escape both mean Cancel; Delete needs a click.
    private func confirmAndClean() {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Delete \(ByteText.format(cleaner.selectedTotal)) of caches?"
        alert.informativeText = "This permanently deletes the selected caches and can't be undone. Apps rebuild them when needed, so the next launch or build may be slower. Caches of open apps, and build folders while Xcode, Gradle or npm run, are skipped."
        let cancel = alert.addButton(withTitle: "Cancel")
        cancel.keyEquivalent = "\r"
        let delete = alert.addButton(withTitle: "Delete")
        delete.keyEquivalent = ""
        delete.hasDestructiveAction = true
        if alert.runModal() == .alertSecondButtonReturn { cleaner.clean() }
    }

    private func binding(_ id: String) -> Binding<Bool> {
        Binding(get: { cleaner.selected.contains(id) },
                set: { on in if on { cleaner.selected.insert(id) } else { cleaner.selected.remove(id) } })
    }

    private func sizeText(_ id: String) -> String {
        guard let size = cleaner.sizes[id] else { return cleaner.scanning ? "…" : "–" }
        return size == 0 ? "Empty" : ByteText.format(size)
    }

    private func resultText(_ r: StorageCleaner.Result) -> String {
        var text = "Freed \(ByteText.format(r.freed))."
        if r.skipped > 0 { text += " \(r.skipped) item\(r.skipped == 1 ? "" : "s") in use or protected were left." }
        if !r.inUse.isEmpty { text += " Left \(r.inUse.joined(separator: ", ")) alone while in use." }
        return text
    }
}
