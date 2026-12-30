import SwiftUI

/// Minimalist native launch screen matching Tallys's sage, terracotta, butter-yellow,
/// and deep-slate architectural aesthetic. Plays briefly on launch and dissolves seamlessly
/// into HomeView with zero white flash.
struct LaunchScreenView: View {
    @State private var barsSettled = false
    @State private var wordmarkVisible = false

    var body: some View {
        ZStack {
            Palette.canvas
                .ignoresSafeArea()

            VStack(spacing: 30) {
                // Iconic 3-band stacked ledger emblem + delicate ruler ticks
                HStack(alignment: .center, spacing: 10) {
                    // Stepped flat color bars (mirrors Home screen's Today -> Add -> Categories)
                    VStack(alignment: .leading, spacing: 5) {
                        Rectangle()
                            .fill(Palette.terracotta)
                            .frame(width: 58, height: 14)
                            .offset(x: barsSettled ? 0 : -14)
                            .opacity(barsSettled ? 1 : 0)

                        Rectangle()
                            .fill(Palette.butter)
                            .frame(width: 78, height: 14)
                            .offset(x: barsSettled ? 0 : 14)
                            .opacity(barsSettled ? 1 : 0)

                        Rectangle()
                            .fill(Palette.slateDeep)
                            .frame(width: 66, height: 14)
                            .offset(x: barsSettled ? 0 : -10)
                            .opacity(barsSettled ? 1 : 0)
                    }

                    // Delicate vertical hairline tick marks echoing a minimalist ledger meter
                    VStack(spacing: 4) {
                        ForEach(0..<8, id: \.self) { index in
                            Rectangle()
                                .fill(Palette.ink.opacity(index.isMultiple(of: 2) ? 0.34 : 0.16))
                                .frame(width: index.isMultiple(of: 2) ? 10 : 6, height: 1)
                        }
                    }
                    .opacity(wordmarkVisible ? 1 : 0)
                }

                // Crisp tracked wordmark
                VStack(spacing: 8) {
                    Text("TALLYS")
                        .font(.system(size: 26, weight: .semibold))
                        .tracking(8)
                        .foregroundStyle(Palette.ink)
                        .padding(.leading, 8) // optical centering for trailing letter-spacing

                    Rectangle()
                        .fill(Palette.hairline)
                        .frame(width: wordmarkVisible ? 64 : 0, height: 1)
                }
                .opacity(wordmarkVisible ? 1 : 0)
                .offset(y: wordmarkVisible ? 0 : 8)
            }

            // Quiet bottom tagline
            VStack {
                Spacer()
                Text("QUIETLY TRACKED")
                    .font(AppFont.label(10, weight: .medium))
                    .tracking(2.2)
                    .foregroundStyle(Palette.inkSecondary.opacity(0.75))
                    .padding(.bottom, 36)
                    .opacity(wordmarkVisible ? 1 : 0)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.52, dampingFraction: 0.86)) {
                barsSettled = true
            }
            withAnimation(.easeOut(duration: 0.42).delay(0.18)) {
                wordmarkVisible = true
            }
        }
    }
}

#Preview {
    LaunchScreenView()
}
