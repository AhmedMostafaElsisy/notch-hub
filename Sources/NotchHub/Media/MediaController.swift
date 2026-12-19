import AppKit
import ImageIO
import NotchHubCore
import os

/// Polls Spotify and the YouTube / Spotify Web tabs in Chrome, picks the one to show (or the one
/// the user pinned), and sends play/pause/next/previous to it.
@MainActor
final class MediaController: ObservableObject {

    /// A made-up track instead of Spotify or Chrome (demo mode).
    func loadDemo(_ track: NowPlaying, artwork image: NSImage) {
        nowPlaying = track
        currentID = .spotifyApp
        sources = [MediaCandidate(id: .spotifyApp, nowPlaying: track)]
        sampledAt = Date()
        artwork = image
    }
    @Published private(set) var nowPlaying: NowPlaying?
    /// When `nowPlaying` was read, so the view can advance the progress bar between polls.
    @Published private(set) var sampledAt = Date()
    @Published private(set) var artwork: NSImage? { didSet { artworkTint = artwork.flatMap(Self.tint(of:)) } }
    /// A colour from the album art for the card's wash, or nil for grey covers.
    @Published private(set) var artworkTint: ArtworkTint?
    /// Browser tabs exist but Chrome blocks JavaScript from Apple Events.
    @Published private(set) var browserNeedsScriptAccess = false
    /// Apps the user has not allowed NotchHub to control (System Settings → Privacy → Automation).
    @Published private(set) var blockedApps: [String] = []
    /// Every player found on the last poll, playing ones first, for the source menu.
    @Published private(set) var sources: [MediaCandidate] = []
    /// The player the user picked from the menu; nil means "whatever is playing".
    @Published private(set) var pinned: MediaSourceID?
    /// The player shown now.
    @Published private(set) var currentID: MediaSourceID?

    private let runner = AppleScriptRunner()
    private let log = Logger(subsystem: "notchhub", category: "media")
    private var lastActive: MediaSourceID?
    private var pollTask: Task<Void, Never>?
    private var artworkURL: URL?
    private var spotifyObserver: NSObjectProtocol?

    /// Whether the notch panel is open; reads are slower while it is closed.
    private var panelOpen = false

    func start() {
        startPolling()
        // Spotify announces track and play-state changes; refresh at once instead of waiting.
        spotifyObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }

    /// Called when the panel opens or closes. Opening reads at once, so the card is current.
    func setPanelOpen(_ open: Bool) {
        guard open != panelOpen else { return }
        panelOpen = open
        if open { startPolling() }
    }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refresh()
                let wait = MediaPoll.interval(panelOpen: self.panelOpen, playing: self.nowPlaying?.isPlaying ?? false)
                try? await Task.sleep(for: .seconds(wait))
            }
        }
    }

    func stop() {
        pollTask?.cancel()
        if let spotifyObserver { DistributedNotificationCenter.default().removeObserver(spotifyObserver) }
    }

    /// Shows one player from now on, or nil to go back to "whatever is playing".
    func choose(_ id: MediaSourceID?) {
        pinned = id
        Task { await refresh() }
    }

    func send(_ command: MediaCommand) {
        guard let current = nowPlaying, let id = currentID, current.source.supports(command) else { return }
        let script: String
        switch id {
        case .spotifyApp:
            script = MediaScripts.spotifyCommand(command)
        case .chromeTab(let tab):
            script = MediaScripts.chromeCommand(command, tab: tab, source: current.source)
        }
        Task {
            if case .failure(let error) = await runner.run(script) {
                log.error("Media command failed: \(String(describing: error), privacy: .public)")
            }
            try? await Task.sleep(for: .milliseconds(300))
            await refresh()
        }
    }

    /// Brings the player to the front: Spotify itself, or its tab in Chrome.
    func openPlayer() {
        guard let id = currentID else { return }
        switch id {
        case .spotifyApp:
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: MediaScripts.spotifyBundleID) {
                NSWorkspace.shared.openApplication(at: url, configuration: .init())
            }
        case .chromeTab(let tab):
            let script = """
            tell application id "com.google.Chrome"
                set w to window id \(tab.windowID)
                set active tab index of w to (get index of tab id \(tab.tabID) of w)
                set index of w to 1
                activate
            end tell
            """
            Task { _ = await runner.run(script) }
        }
    }

    private func refresh() async {
        var candidates: [MediaCandidate] = []
        var blocked: [String] = []

        if isRunning(MediaScripts.spotifyBundleID) {
            switch await runner.run(MediaScripts.spotifyRead, reuse: true) {
            case .success(let raw):
                if let np = SpotifyParser.parse(raw) { candidates.append(MediaCandidate(id: .spotifyApp, nowPlaying: np)) }
            case .failure(.notAuthorized): blocked.append("Spotify")
            case .failure(let error):
                log.error("Reading Spotify failed: \(String(describing: error), privacy: .public)")
            }
        }

        var tabs: [ChromeMediaTab] = []
        if isRunning(MediaScripts.chromeBundleID) {
            switch await runner.run(MediaScripts.chromeRead, reuse: true) {
            case .success(let raw): tabs = ChromeMediaParser.parse(raw)
            case .failure(.notAuthorized): blocked.append("Google Chrome")
            case .failure(let error):
                log.error("Reading Chrome tabs failed: \(String(describing: error), privacy: .public)")
            }
        }
        candidates += tabs.map { MediaCandidate(id: .chromeTab($0.tab), nowPlaying: $0.nowPlaying) }

        // A pinned tab that was closed (or an app that quit) goes back to automatic.
        if let pin = pinned, !candidates.contains(where: { $0.id == pin }) { pinned = nil }
        let picked = NowPlayingSelector.pick(candidates, pinned: pinned, lastActive: lastActive)
        if let picked, picked.nowPlaying.isPlaying { lastActive = picked.id }

        let ordered = NowPlayingSelector.menuOrder(candidates)
        if sources != ordered { sources = ordered }
        if currentID != picked?.id { currentID = picked?.id }
        let needsAccess = tabs.contains { !$0.hasScriptAccess }
        if browserNeedsScriptAccess != needsAccess { browserNeedsScriptAccess = needsAccess }
        if blockedApps != blocked { blockedApps = blocked }
        // Publish only real changes: the closed notch re-renders on every one.
        if picked?.nowPlaying != nowPlaying {
            nowPlaying = picked?.nowPlaying
            sampledAt = Date()
        }
        await loadArtwork(picked?.nowPlaying.artworkURL)
    }

    nonisolated private static func thumbnail(_ data: Data, maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// The average colour of the cover, from a 1×1 redraw.
    private static func tint(of image: NSImage) -> ArtworkTint? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1, pixelsHigh: 1, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 4, bitsPerPixel: 32) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: 1, height: 1), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        guard let c = rep.colorAt(x: 0, y: 0)?.usingColorSpace(.deviceRGB) else { return nil }
        return ArtworkTint.forDarkBackground(red: c.redComponent, green: c.greenComponent, blue: c.blueComponent)
    }

    private func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    private func loadArtwork(_ url: URL?) async {
        guard url != artworkURL else { return }
        artworkURL = url
        guard let url, url.scheme == "https" else { artwork = nil; return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            // Decode straight to the size the card shows, off the main thread: a full YouTube
            // thumbnail decodes to several MB that the card would only scale down.
            let small = await Task.detached(priority: .utility) { Self.thumbnail(data, maxPixels: 600) }.value
            if artworkURL == url { artwork = small.map { NSImage(cgImage: $0, size: .zero) } }
        } catch {
            log.error("Artwork download failed: \(error.localizedDescription, privacy: .public)")
            if artworkURL == url { artwork = nil }
        }
    }
}
