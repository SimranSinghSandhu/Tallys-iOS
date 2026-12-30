import SwiftUI

enum SettingsDestination: Hashable {
    case profile
    case categories
    case currency
    case recurring
}

/// Sleek minimalist side-drawer Settings menu styled with the app's full-bleed color bands.
/// Selecting any item closes the drawer and pushes that screen full-screen via native navigation.
struct SettingsDrawer: View {
    let currencyCode: String
    let topLevelCategoryCount: Int
    let activeRecurringCount: Int
    let onClose: () -> Void
    let onSelect: (SettingsDestination) -> Void

    @AppStorage(ProfileKeys.isSignedIn) private var isSignedIn = false
    @AppStorage(ProfileKeys.fullName) private var fullName = ""
    @AppStorage(ProfileKeys.countryCode) private var countryCode = ProfileKeys.defaultCountryCode
    @AppStorage(ProfileKeys.phoneNumber) private var phoneNumber = ""

    private var currentCurrencyOption: CurrencyOption? {
        MoneyFormat.option(for: currencyCode)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Minimal header (no duplicate user name or phone number here)
            HStack {
                Text("SETTINGS")
                    .font(AppFont.label(11, weight: .semibold))
                    .tracking(1.8)
                    .foregroundStyle(Palette.inkSecondary)

                Spacer()

                Button(action: onClose) {
                    NativeCloseIcon(tint: Palette.ink)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close menu")
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 18)
            .background(Palette.canvas)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    // 1. PROFILE band (only place user's name & phone are displayed)
                    Button {
                        onSelect(.profile)
                    } label: {
                        drawerBand(
                            eyebrow: isSignedIn ? "PROFILE" : "PROFILE · GUEST",
                            title: isSignedIn ? (fullName.isEmpty ? "Signed in" : fullName) : "Sign in",
                            subtitle: isSignedIn ? "\(countryCode) \(phoneNumber)" : "Login with phone number",
                            background: Palette.butter,
                            ink: Palette.ink,
                            mutedInk: Palette.ink.opacity(0.62),
                            showArrow: true,
                            badgeText: nil
                        )
                    }
                    .buttonStyle(.plain)

                    // 2. CATEGORIES band
                    Button {
                        onSelect(.categories)
                    } label: {
                        drawerBand(
                            eyebrow: "CATEGORIES",
                            title: "\(topLevelCategoryCount) Active",
                            subtitle: "Add, rename & customize",
                            background: Palette.slateDeep,
                            ink: Palette.lightInk,
                            mutedInk: Palette.lightInkMuted,
                            showArrow: true,
                            badgeText: nil
                        )
                    }
                    .buttonStyle(.plain)

                    // 3. CURRENCY band
                    Button {
                        onSelect(.currency)
                    } label: {
                        drawerBand(
                            eyebrow: "CURRENCY",
                            title: currentCurrencyOption.map { "\($0.code) · \($0.trimmedSymbol)" } ?? currencyCode,
                            subtitle: currentCurrencyOption?.name ?? "All world currencies",
                            background: Palette.slateMid,
                            ink: Palette.lightInk,
                            mutedInk: Palette.lightInkMuted,
                            showArrow: true,
                            badgeText: nil
                        )
                    }
                    .buttonStyle(.plain)

                    // 4. LOANS & BILLS (Live recurring payments!)
                    Button {
                        onSelect(.recurring)
                    } label: {
                        drawerBand(
                            eyebrow: "AUTO PAYMENTS",
                            title: "Loans & Bills",
                            subtitle: activeRecurringCount == 0
                                ? "Schedule monthly entries"
                                : (activeRecurringCount == 1 ? "1 active schedule" : "\(activeRecurringCount) active schedules"),
                            background: Palette.plum,
                            ink: Palette.lightInk,
                            mutedInk: Palette.lightInkMuted,
                            showArrow: true,
                            badgeText: nil
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(Palette.canvas)
        }
        .background(Palette.canvas.ignoresSafeArea())
    }

    private func drawerBand(
        eyebrow: String,
        title: String,
        subtitle: String,
        background: Color,
        ink: Color,
        mutedInk: Color,
        showArrow: Bool,
        badgeText: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(eyebrow)
                    .font(AppFont.label(10, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(mutedInk)
                Spacer()
                if showArrow {
                    CircleArrowBadge(color: ink, size: 30)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                Text(subtitle)
                    .font(AppFont.display(12))
                    .foregroundStyle(mutedInk)
                    .lineLimit(2)

                if let badgeText {
                    Text(badgeText)
                        .font(AppFont.label(9, weight: .semibold))
                        .tracking(0.9)
                        .foregroundStyle(ink)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .overlay(
                            Rectangle()
                                .strokeBorder(ink.opacity(0.38), lineWidth: 0.75)
                        )
                        .padding(.top, 6)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background)
        .contentShape(Rectangle())
    }
}
