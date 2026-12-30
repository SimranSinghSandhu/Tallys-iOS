import SwiftUI

/// Searchable minimalist picker displaying every ISO 4217 world currency.
/// Can be pushed inside NavigationStack OR presented as a sheet.
struct CurrencyPickerView: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let selectedCode: String
    /// When true, adds a "Default (<defaultCode>)" option at the top (for per-category overrides).
    var allowsInheritDefault: Bool = false
    var defaultCode: String = "USD"
    /// When presented modally via `.sheet`, shows `X` close instead of `‹` back chevron.
    var isModal: Bool = false
    /// Hidden when embedded side-by-side in the right pane on iPad / foldable / M1 Mac.
    var showsBackButton: Bool = true
    let onSelect: (String) -> Void

    @State private var searchText: String = ""

    private var filteredCurrencies: [CurrencyOption] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return MoneyFormat.allCurrencies }
        return MoneyFormat.allCurrencies.filter { $0.searchText.contains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top colored band header
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    if isModal || showsBackButton {
                        Button {
                            dismiss()
                        } label: {
                            if isModal {
                                NativeCloseIcon(tint: Palette.lightInk)
                            } else {
                                NativeBackIcon(color: Palette.lightInk)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isModal ? "Close" : "Back")
                    }

                    Spacer()

                    Text("\(MoneyFormat.allCurrencies.count) CURRENCIES")
                        .font(AppFont.label(10, weight: .medium))
                        .tracking(1.0)
                        .foregroundStyle(Palette.lightInkMuted)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(title.uppercased())
                        .font(AppFont.label(10, weight: .medium))
                        .tracking(1.2)
                        .foregroundStyle(Palette.lightInkMuted)

                    Text(currentDisplayText)
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(Palette.lightInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.slateMid.ignoresSafeArea(edges: .top))

            // Minimal inline search bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.inkMuted)
                TextField("Search currency or code (e.g. IDR, Euro)", text: $searchText)
                    .font(AppFont.display(15))
                    .foregroundStyle(Palette.ink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(Palette.inkMuted)
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Palette.hairline).frame(height: 0.75)
            }

            // World currency list
            List {
                if allowsInheritDefault && searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                    let isSelected = selectedCode.isEmpty
                    Button {
                        onSelect("")
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("DEFAULT (\(defaultCode))")
                                    .font(AppFont.label(12, weight: .semibold))
                                    .tracking(1.0)
                                    .foregroundStyle(Palette.ink)
                                Text("Follow the app default currency")
                                    .font(AppFont.display(13))
                                    .foregroundStyle(Palette.inkMuted)
                            }
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Palette.ink)
                            }
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(isSelected ? Palette.butter.opacity(0.45) : Palette.canvas)
                    .listRowSeparatorTint(Palette.hairline)
                    .listRowInsets(EdgeInsets(top: 10, leading: 22, bottom: 10, trailing: 22))
                }

                ForEach(filteredCurrencies) { currency in
                    let isSelected = selectedCode == currency.code
                    Button {
                        onSelect(currency.code)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            Text(currency.code)
                                .font(AppFont.label(12, weight: .semibold))
                                .tracking(0.8)
                                .foregroundStyle(Palette.ink)
                                .frame(width: 44, alignment: .leading)

                            Text(currency.name)
                                .font(AppFont.display(15, weight: isSelected ? .medium : .regular))
                                .foregroundStyle(Palette.ink)
                                .lineLimit(1)

                            Spacer()

                            Text(currency.trimmedSymbol)
                                .font(AppFont.number(15, weight: .medium))
                                .foregroundStyle(Palette.inkSecondary)

                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Palette.ink)
                                    .frame(width: 18)
                            }
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(isSelected ? Palette.butter.opacity(0.45) : Palette.canvas)
                    .listRowSeparatorTint(Palette.hairline)
                    .listRowInsets(EdgeInsets(top: 10, leading: 22, bottom: 10, trailing: 22))
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Palette.canvas)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .background(Group { if !isModal && showsBackButton { SwipeBackEnabler() } })
    }

    private var currentDisplayText: String {
        if allowsInheritDefault && selectedCode.isEmpty {
            return "Default (\(defaultCode))"
        }
        if let option = MoneyFormat.option(for: selectedCode) {
            return "\(option.code) · \(option.trimmedSymbol) \(option.name)"
        }
        return selectedCode
    }
}
