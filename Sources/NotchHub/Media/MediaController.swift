import AppKit
import NotchHubCore
import os

/// Polls Spotify and YouTube-in-Chrome, picks the one to show, and sends play/pause/next/previous.
@MainActor
final class MediaController: ObservableObject {

    /// A made-up track instead of Spotify or Chrome (demo mode).
    func loadDemo(_ track: NowPlaying, artwork image: NSImage) {
        nowPlaying = track
        sampledAt = Date()
        artwork = image
    }
    @Published private(set) var nowPlaying: NowPlaying?
    /// When `nowPlaying` was read, so the view can advance the progress bar between polls.
    @Published private(set) var sampledAt = Date()
    @Published private(set) var artwork: NSImage? { didSet { artworkTint = artwork.flatMap(Self.tint(of:)) } }
    /// A colour from the album art for the card's wash, or nil for grey covers.
    @Published private(set) var artworkTint: ArtworkTint?
    /// YouTube tabs exist but Chrome blocks JavaScript from Apple Events.
    @Published private(set) var youtubeNeedsScriptAccess = false
    /// Sources the user has not allowed NotchHub to control (System Settings → Privacy → Automation).
    @Published private(set) var blockedSources: Set<PlaybackSource> = []

    private let runner = AppleScriptRunner()
    private let log = Logger(subsystem: "notchhub", category: "media")
    private var youtubeTab: ChromeTab?
    private var lastActive: PlaybackSource?
    private var pollTask: Task<Void, Never>?
    private var artworkURL: URL?
    private var spotifyObserver: NSObjectProtocol?

    func start() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
        // Spotify announces track and play-state changes; refresh at once instead of waiting.
        spotifyObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }

    func stop() {
        pollTask?.cancel()
        if let spotifyObserver { DistributedNotificationCenter.default().removeObserver(spotifyObserver) }
    }

    func send(_ command: MediaCommand) {
        guard let current = nowPlaying, current.source.supports(command) else { return }
        let script: String
        switch current.source {
        case .spotify:
            script = MediaScripts.spotifyCommand(command)
        case .youtube:
            guard let tab = youtubeTab else { return }
            script = MediaScripts.chromeCommand(command, tab: tab)
        }
        Task {
            if case .failure(let error) = await runner.run(script) {
                log.error("Media command failed: \(String(describing: error), privacy: .public)")
            }
            try? await Task.sleep(for: .milliseconds(300))
            await refresh()
        }
    }

    /// Brings the player to the front: Spotify itself, or the YouTube tab in Chrome.
    func openPlayer() {
        guard let current = nowPlaying else { return }
        switch current.source {
        case .spotify:
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: MediaScripts.spotifyBundleID) {
                NSWorkspace.shared.openApplication(at: url, configuration: .init())
            }
        case .youtube:
            guard let tab = youtubeTab else { return }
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
        var candidates: [NowPlaying] = []
        var blocked: Set<PlaybackSource> = []

        if isRunning(MediaScripts.spotifyBundleID) {
            switch await runner.run(MediaScripts.spotifyRead) {
            case .success(let raw): if let np = SpotifyParser.parse(raw) { candidates.append(np) }
            case .failure(.notAuthorized): blocked.insert(.spotify)
            case .failure: break
            }
        }

        var tabs: [ChromeMediaTab] = []
        if isRunning(MediaScripts.chromeBundleID) {
            switch await runner.run(MediaScripts.chromeRead) {
            case .success(let raw): tabs = ChromeMediaParser.parse(raw)
            case .failure(.notAuthorized): blocked.insert(.youtube)
            case .failure: break
            }
        }
        // Several YouTube tabs: show the playing one, else the first.
        let tab = tabs.first(where: \.nowPlaying.isPlaying) ?? tabs.first
        if let tab { candidates.append(tab.nowPlaying) }

        let picked = NowPlayingSelector.pick(candidates, lastActive: lastActive)
        if let picked, picked.isPlaying { lastActive = picked.source }

        youtubeTab = tab?.tab
        youtubeNeedsScriptAccess = tabs.contains { !$0.hasScriptAccess }
        if blockedSources != blocked { blockedSources = blocked }
        if picked != nowPlaying { nowPlaying = picked }
        sampledAt = Date()
        await loadArtwork(picked?.artworkURL)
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
            if artworkURL == url { artwork = NSImage(data: data) }
        } catch {
            log.error("Artwork download failed: \(error.localizedDescription, privacy: .public)")
            if artworkURL == url { artwork = nil }
        }
    }
}
