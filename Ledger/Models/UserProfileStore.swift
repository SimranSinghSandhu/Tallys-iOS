import Foundation

/// Lightweight local profile keys ready to wire to real phone-OTP auth & server sync later.
enum ProfileKeys {
    static let isSignedIn = "profile.isSignedIn"
    static let countryCode = "profile.countryCode"
    static let phoneNumber = "profile.phoneNumber"
    static let fullName = "profile.fullName"
    static let email = "profile.email"

    /// Demo OTP used while testing before Sign in with Apple / paid SMS auth is connected.
    static let demoOTP = "123456"

    static let defaultCountryCode: String = {
        let region = Locale.current.region?.identifier ?? "US"
        switch region {
        case "IN": return "+91"
        case "ID": return "+62"
        case "GB": return "+44"
        case "AU": return "+61"
        case "SG": return "+65"
        case "AE": return "+971"
        case "TH": return "+66"
        default: return "+1"
        }
    }()

    static let countryCodes: [(code: String, label: String)] = [
        ("+91", "India (+91)"),
        ("+1", "US / Canada (+1)"),
        ("+44", "United Kingdom (+44)"),
        ("+62", "Indonesia (+62)"),
        ("+65", "Singapore (+65)"),
        ("+66", "Thailand (+66)"),
        ("+971", "UAE (+971)"),
        ("+61", "Australia (+61)"),
        ("+49", "Germany (+49)"),
        ("+33", "France (+33)"),
        ("+81", "Japan (+81)"),
    ]
}
