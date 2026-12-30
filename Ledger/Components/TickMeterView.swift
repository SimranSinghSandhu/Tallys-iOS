import SwiftUI

/// Compact vertical tick stripe accent used inside the terracotta summary band.
struct MiniTickStripe: View {
    var count: Int = 14
    var color: Color = Palette.lightInk.opacity(0.42)
    var height: CGFloat = 34

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { _ in
                Rectangle()
                    .fill(color)
                    .frame(width: 1, height: height)
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    MiniTickStripe()
        .padding()
        .background(Palette.terracotta)
}
