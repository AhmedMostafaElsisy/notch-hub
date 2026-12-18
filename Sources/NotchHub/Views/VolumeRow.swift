import NotchHubCore
import SwiftUI

/// Mute button plus a thin slider for the Mac's output volume. Scroll over it to nudge.
struct VolumeRow: View {
    @EnvironmentObject var volume: SystemVolume

    var body: some View {
        HStack(spacing: 8) {
            Button { volume.toggleMute() } label: {
                Image(systemName: VolumeLevel.symbol(volume: volume.volume, muted: volume.isMuted))
                    .font(.system(size: 11))
                    .frame(width: 18, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(volume.isMuted ? "Unmute" : "Mute")

            ThinSlider(value: volume.isMuted ? 0 : volume.volume) { volume.setVolume($0) }
        }
        .foregroundStyle(.secondary)
        .disabled(!volume.isAvailable)
        .opacity(volume.isAvailable ? 1 : 0.4)
        .help(volume.isAvailable ? "Volume" : "This output's volume can't be changed from the Mac")
    }
}

/// A minimal capsule slider: click or drag anywhere on it to set the value.
struct ThinSlider: View {
    let value: Float
    let onChange: (Float) -> Void
    @State private var dragging = false

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.15))
                Capsule().fill(Color.primary.opacity(0.8))
                    .frame(width: width * CGFloat(VolumeLevel.clamp(value)))
            }
            .frame(height: dragging ? 6 : 4)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        dragging = true
                        onChange(Float(g.location.x / max(width, 1)))
                    }
                    .onEnded { _ in dragging = false }
            )
            .animation(.easeOut(duration: 0.12), value: dragging)
        }
        .frame(height: 14)
        .accessibilityElement()
        .accessibilityLabel("Volume")
        .accessibilityValue("\(Int(VolumeLevel.clamp(value) * 100)) percent")
        .accessibilityAdjustableAction { direction in
            onChange(VolumeLevel.step(value, by: direction == .increment ? 0.0625 : -0.0625))
        }
    }
}
