import SwiftUI

/// Minimal 3x3 dot matrix button (matching top-right menu icon from inspiration image).
struct DotGridIcon: View {
    var color: Color = Palette.ink
    var dotSize: CGFloat = 2.6
    var spacing: CGFloat = 4.2

    var body: some View {
        VStack(spacing: spacing) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: spacing) {
                    ForEach(0..<3, id: \.self) { _ in
                        Circle()
                            .fill(color)
                            .frame(width: dotSize, height: dotSize)
                    }
                }
            }
        }
        .frame(width: 36, height: 36)
        .contentShape(Rectangle())
    }
}

/// Thin circular diagonal arrow badge (`↗`) from the reference bands.
struct CircleArrowBadge: View {
    var color: Color = Palette.lightInk
    var size: CGFloat = 38

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.14))
                .overlay(
                    Circle()
                        .strokeBorder(color.opacity(0.28), lineWidth: 0.75)
                )
            Image(systemName: "arrow.up.right")
                .font(.system(size: size * 0.36, weight: .light))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Iconic thin geometric hairline plus mark inspired by the butter-yellow band.
struct HairlinePlusMark: View {
    var size: CGFloat = 44
    var thickness: CGFloat = 1.4
    var color: Color = Palette.ink

    var body: some View {
        ZStack {
            Rectangle()
                .fill(color)
                .frame(width: size, height: thickness)
            Rectangle()
                .fill(color)
                .frame(width: thickness, height: size)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Borderless native iOS navigation back chevron with a comfortable tap target.
struct NativeBackIcon: View {
    var color: Color = Palette.lightInk

    var body: some View {
        Image(systemName: "chevron.left")
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 34, height: 34, alignment: .leading)
            .contentShape(Rectangle())
    }
}

/// Native iOS modal dismiss icon (soft filled circle with crisp 'xmark', matching Wallet/Notes/Reminders).
struct NativeCloseIcon: View {
    var tint: Color = Palette.ink

    var body: some View {
        Image(systemName: "xmark")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(tint.opacity(0.8))
            .frame(width: 30, height: 30)
            .background(tint.opacity(0.11))
            .clipShape(Circle())
            .frame(width: 36, height: 36)
            .contentShape(Rectangle())
    }
}

#Preview {
    HStack(spacing: 24) {
        DotGridIcon()
        CircleArrowBadge(color: Palette.ink)
        HairlinePlusMark()
    }
    .padding()
    .background(Palette.canvas)
}
