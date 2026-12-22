import SwiftUI

/// A sharp-edged Swiss architectural volume fader with full drag, click-to-seek,
/// and native VoiceOver/keyboard accessibility support.
struct SwissVolumeSlider: View {
    @Binding var value: Double
    let palette: OrfeusPalette
    let label: String
    let isMuted: Bool

    @State private var isDragging = false

    private let trackHeight: CGFloat = 5
    private let thumbWidth: CGFloat = 8
    private let thumbHeight: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let clamped = min(max(value, 0), 1)
            let usableWidth = max(1, geo.size.width - thumbWidth)
            let fillWidth = usableWidth * clamped + thumbWidth / 2
            let thumbX = usableWidth * clamped

            ZStack(alignment: .leading) {
                // Background track
                Rectangle()
                    .fill(palette.surfaceLinen)
                    .frame(height: trackHeight)

                // Subtle 25 / 50 / 75 % studio tick marks
                ForEach([0.25, 0.5, 0.75], id: \.self) { mark in
                    Rectangle()
                        .fill(palette.borderWarm)
                        .frame(width: 1, height: 4)
                        .offset(x: thumbWidth / 2 + usableWidth * mark, y: 7)
                }

                // Active level fill
                Rectangle()
                    .fill(isMuted ? palette.textSubtle.opacity(0.45) : palette.sageAccent)
                    .frame(width: max(0, min(geo.size.width, fillWidth)), height: trackHeight)

                // Sharp rectangular fader thumb
                ZStack {
                    Rectangle()
                        .fill(isDragging ? palette.sageAccent : palette.cardIvory)
                        .overlay(
                            Rectangle()
                                .stroke(isDragging ? palette.sageAccent : palette.gridStrong, lineWidth: 1.5)
                        )
                    Rectangle()
                        .fill(isDragging ? palette.sageAccentFg : palette.sageAccent)
                        .frame(width: 1.5, height: 8)
                }
                .frame(width: thumbWidth, height: thumbHeight)
                .offset(x: thumbX)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        isDragging = true
                        let normalized = (drag.location.x - thumbWidth / 2) / usableWidth
                        value = min(max(Double(normalized), 0), 1)
                    }
                    .onEnded { drag in
                        let normalized = (drag.location.x - thumbWidth / 2) / usableWidth
                        value = min(max(Double(normalized), 0), 1)
                        isDragging = false
                    }
            )
        }
        .frame(height: 18)
        .accessibilityRepresentation {
            Slider(value: $value, in: 0...1) {
                Text(verbatim: label)
            }
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
            .accessibilityHint(Text("Adjusts this app’s volume. Zero is muted.", bundle: .module))
        }
    }
}
