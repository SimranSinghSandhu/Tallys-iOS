import SwiftUI

struct MoneyText: View {
    let amount: Double
    let currencyCode: String
    let size: CGFloat
    var weight: Font.Weight = .medium
    var color: Color = Palette.ink
    var fractionOpacity: Double = 0.36

    var body: some View {
        let parts = MoneyFormat.splitParts(amount, currencyCode: currencyCode)
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(parts.prefix + parts.whole)
                .font(.system(size: size, weight: weight, design: .rounded).monospacedDigit())
                .foregroundStyle(color)
            if !parts.fraction.isEmpty {
                Text(parts.fraction)
                    .font(.system(size: size, weight: weight, design: .rounded).monospacedDigit())
                    .foregroundStyle(color.opacity(fractionOpacity))
            }
        }
        .minimumScaleFactor(0.55)
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MoneyFormat.compact(amount, currencyCode: currencyCode))
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 16) {
        MoneyText(amount: 1894.0, currencyCode: "USD", size: 52)
        MoneyText(amount: 151.0, currencyCode: "USD", size: 32, color: Palette.lightInk)
        MoneyText(amount: 1250.50, currencyCode: "INR", size: 22)
    }
    .padding()
    .background(Palette.canvas)
}
