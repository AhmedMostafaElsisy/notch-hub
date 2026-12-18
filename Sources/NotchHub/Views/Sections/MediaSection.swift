import NotchHubCore
import SwiftUI

/// What's playing in Spotify or YouTube, with controls and the Mac's volume.
struct MediaSection: View {
    @EnvironmentObject var media: MediaController

    var body: some View {
        if let np = media.nowPlaying, let art = media.artwork {
            CoverCard(nowPlaying: np, artwork: art, accent: accent, hint: AnyView(hint))
        } else {
            SectionCard(title: "Now Playing", symbol: "music.note", accent: accent) {
                if let np = media.nowPlaying {
                    Text(np.source.displayName).font(.system(size: 10))
                }
            } content: {
                VStack(alignment: .leading, spacing: 8) {
                    if let np = media.nowPlaying { info(np) } else { idle }
                    if let np = media.nowPlaying { Controls(nowPlaying: np, accent: accent) }
                    Spacer(minLength: 0)
                    VolumeRow()
                    hint
                }
            }
        }
    }

    /// The cover's colour when there is one, else the section's pink.
    private var accent: Color { Theme.color(media.artworkTint) ?? Theme.Accent.music }

    /// Title, artist and progress, for a track without a cover.
    private func info(_ np: NowPlaying) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(np.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text).lineLimit(1)
            Text(np.artist).font(.system(size: 11)).foregroundStyle(Theme.secondary).lineLimit(1)
            ProgressLine(nowPlaying: np, sampledAt: media.sampledAt, tint: accent) { media.send(.seek($0)) }
                .padding(.top, 3)
        }
    }

    private var idle: some View {
        HStack(spacing: 10) {
            ArtworkView(image: nil, size: 40, cornerRadius: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text("Nothing playing").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text)
                Text("Spotify or YouTube in Chrome").font(.system(size: 10)).foregroundStyle(Theme.tertiary)
            }
        }
    }

    @ViewBuilder private var hint: some View {
        if !media.blockedSources.isEmpty {
            WarningNote(text: "Allow NotchHub to control \(media.blockedSources.map(\.displayName).sorted().joined(separator: " and ")) in Privacy & Security → Automation.")
        } else if media.youtubeNeedsScriptAccess {
            Text("For YouTube controls: Chrome → View → Developer → Allow JavaScript from Apple Events.")
                .font(.system(size: 9)).foregroundStyle(Theme.tertiary).lineLimit(2)
        }
    }
}

/// The cover fills the whole card, sharp. Its bottom part melts into a blur of itself,
/// and the title, progress, controls and volume sit on that blur.
private struct CoverCard: View {
    @EnvironmentObject var media: MediaController
    let nowPlaying: NowPlaying
    let artwork: NSImage
    let accent: Color
    let hint: AnyView

    private let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    var body: some View {
        ZStack(alignment: .bottom) {
            cover
            // Tapping the picture opens the player.
            Color.clear.contentShape(Rectangle())
                .onTapGesture { media.openPlayer() }
                .help("Open \(nowPlaying.source.displayName)")
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(nowPlaying.title).font(.system(size: 14, weight: .bold)).lineLimit(1)
                    Text(nowPlaying.artist).font(.system(size: 11)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                }
                .foregroundStyle(.white)
                ProgressLine(nowPlaying: nowPlaying, sampledAt: media.sampledAt, tint: .white,
                             textColor: .white.opacity(0.7)) { media.send(.seek($0)) }
                Controls(nowPlaying: nowPlaying, accent: .white)
                VolumeRow()
                hint
            }
            .padding(.horizontal, 14).padding(.bottom, 10)
        }
        .overlay(alignment: .topTrailing) {
            Label(nowPlaying.source.displayName, systemImage: "music.note")
                .font(.system(size: 9, weight: .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(.black.opacity(0.45), in: Capsule())
                .padding(10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.06)))
        .animation(.easeInOut(duration: 0.5), value: artwork)
    }

    private var cover: some View {
        Color.clear.overlay {
            ZStack {
                Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                // The same picture, blurred, faded in towards the bottom.
                Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                    .blur(radius: 22, opaque: true)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0.25),
                                                 .init(color: .black, location: 0.55)],
                                         startPoint: .top, endPoint: .bottom))
                // Darken the bottom so white text and buttons always read.
                LinearGradient(stops: [.init(color: .clear, location: 0.2),
                                       .init(color: .black.opacity(0.55), location: 0.6),
                                       .init(color: .black.opacity(0.8), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .clipped()
    }
}

/// Shuffle · previous · play/pause · next · like.
private struct Controls: View {
    @EnvironmentObject var media: MediaController
    let nowPlaying: NowPlaying
    let accent: Color

    var body: some View {
        HStack(spacing: 18) {
            if nowPlaying.source.supports(.toggleShuffle) {
                control("shuffle", nowPlaying.shuffling == true ? "Shuffle on" : "Shuffle off", size: 11,
                        tint: nowPlaying.shuffling == true ? accent : Theme.tertiary) { media.send(.toggleShuffle) }
            } else {
                Color.clear.frame(width: 26, height: 24)
            }
            control("backward.fill", "Previous", size: 14) { media.send(.previous) }
            control(nowPlaying.isPlaying ? "pause.fill" : "play.fill", "Play or pause", size: 20) { media.send(.playPause) }
            control("forward.fill", "Next", size: 14) { media.send(.next) }
            if nowPlaying.source.supports(.like) {
                control("hand.thumbsup", "Like on YouTube", size: 12, tint: Theme.secondary) { media.send(.like) }
            } else {
                Color.clear.frame(width: 26, height: 24)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func control(_ symbol: String, _ label: String, size: CGFloat, tint: Color = Theme.text,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size)).foregroundStyle(tint)
                .shadow(color: .black.opacity(0.35), radius: 3)
                .frame(width: 26, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label).help(label)
    }
}

/// Elapsed · bar · length, advancing between polls while the track plays.
struct ProgressLine: View {
    let nowPlaying: NowPlaying
    let sampledAt: Date
    var tint: Color = Theme.bar
    var textColor: Color = Theme.tertiary
    /// Called with the new position when you click or drag on the bar.
    var onSeek: ((TimeInterval) -> Void)? = nil
    @State private var dragFraction: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = nowPlaying.isPlaying ? context.date.timeIntervalSince(sampledAt) : 0
            let position = (nowPlaying.position ?? 0) + elapsed
            let duration = nowPlaying.duration ?? 0
            let shown = dragFraction.map { $0 * duration } ?? position
            HStack(spacing: 6) {
                Text(Self.format(shown)).monospacedDigit()
                GeometryReader { geo in
                    ThinBar(fraction: duration > 0 ? shown / duration : 0, tint: tint, height: dragFraction == nil ? 3 : 5)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { dragFraction = min(max($0.location.x / geo.size.width, 0), 1) }
                            .onEnded { _ in
                                if let f = dragFraction, duration > 0 { onSeek?(f * duration) }
                                dragFraction = nil
                            })
                }
                .frame(height: 12)
                Text(Self.format(duration)).monospacedDigit()
            }
            .font(.system(size: 9)).foregroundStyle(textColor)
            .opacity(duration > 0 ? 1 : 0)
        }
    }

    static func format(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let s = Int(seconds)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }
}
