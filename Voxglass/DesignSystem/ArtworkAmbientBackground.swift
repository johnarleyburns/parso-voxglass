import SwiftUI
import VoxglassCore

/// A quiet artwork-derived mesh used behind the Now Playing surface.
struct ArtworkAmbientBackground: View {
    let palette: ArtworkPalette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @State private var drift = false

    var body: some View {
        Group {
            if reduceTransparency {
                VoxglassTheme.paperRaised
            } else if colorScheme == .light {
                ZStack {
                    VoxglassTheme.paper
                    mesh.opacity(0.55)
                }
            } else {
                mesh
            }
        }
        .onChange(of: reduceMotion, initial: true) { _, _ in
            updateDriftAnimation()
        }
        .onChange(of: reduceTransparency, initial: true) { _, _ in
            updateDriftAnimation()
        }
    }

    private var mesh: some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: points,
            colors: colors
        )
    }

    private func updateDriftAnimation() {
        guard !reduceMotion, !reduceTransparency else {
            var transaction = Transaction()
            transaction.animation = nil
            withTransaction(transaction) {
                drift = false
            }
            return
        }

        guard !drift else { return }
        withAnimation(.easeInOut(duration: 12).repeatForever(autoreverses: true)) {
            drift = true
        }
    }

    private var points: [SIMD2<Float>] {
        let offset: Float = drift && !reduceMotion ? 0.04 : 0
        return [
            [0, 0], [0.5, offset], [1, 0],
            [0, 0.5], [0.5 + offset, 0.5], [1, 0.5 - offset],
            [0, 1], [0.5 - offset, 1], [1, 1]
        ]
    }

    private var colors: [Color] {
        let deep = color(for: palette.deep)
        let dominant = color(for: palette.dominant)
        let vivid = color(for: palette.vivid)
        return [deep, deep, deep, dominant, vivid, dominant, deep, deep, deep]
    }

    private func color(for rgb: PlateRGB) -> Color {
        // Keep the artwork mood, but clamp it away from the text. Dark mode
        // needs a much darker canvas for white type; light mode needs a much
        // lighter one for the ink palette. Without this, bright cover art can
        // wash out the Now Playing and Preview screens.
        let isLight = colorScheme == .light
        let mix = isLight ? 0.82 : 0.66
        let target = isLight ? 1.0 : 0.0
        return Color(
            .sRGB,
            red: rgb.red * (1 - mix) + target * mix,
            green: rgb.green * (1 - mix) + target * mix,
            blue: rgb.blue * (1 - mix) + target * mix
        )
    }
}
