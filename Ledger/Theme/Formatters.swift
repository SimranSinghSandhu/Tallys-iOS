import Foundation

struct CurrencyOption: Identifiable, Hashable {
    let code: String
    let symbol: String
    let name: String

    var id: String { code }

    var trimmedSymbol: String {
        symbol.trimmingCharacters(in: .whitespaces)
    }

    var searchText: String {
        "\(code) \(name) \(trimmedSymbol)".lowercased()
    }
}

enum MoneyFormat {
    private static let zeroDecimalCurrencies: Set<String> = [
        "JPY", "IDR", "VND", "KRW", "CLP", "ISK", "UGX", "RWF", "BIF", "DJF",
        "GNF", "KMF", "PYG", "VUV", "XAF", "XOF", "XPF",
    ]

    /// Common currencies pinned at the top of pickers for quick access, followed by all ISO 4217 currencies.
    private static let priorityCodes: [String] = [
        "USD", "INR", "EUR", "GBP", "IDR", "THB", "SGD", "AED", "JPY", "AUD", "CAD", "CHF", "MYR", "VND",
    ]

    private static let currencyCache: [CurrencyOption] = {
        let locale = Locale.current
        let isoCodes = Set(Locale.commonISOCurrencyCodes)

        var options: [CurrencyOption] = []
        options.reserveCapacity(isoCodes.count)

        for code in isoCodes {
            let name = locale.localizedString(forCurrencyCode: code) ?? code
            let symbol = resolvedSymbol(for: code, locale: locale)
            options.append(CurrencyOption(code: code, symbol: symbol, name: name))
        }

        return options.sorted { lhs, rhs in
            let li = priorityCodes.firstIndex(of: lhs.code)
            let ri = priorityCodes.firstIndex(of: rhs.code)
            switch (li, ri) {
            case let (l?, r?): return l < r
            case (_?, nil): return true
            case (nil, _?): return false
            default:
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        }
    }()

    private static let symbolMap: [String: String] = {
        var map: [String: String] = [:]
        for option in currencyCache {
            map[option.code] = option.symbol
        }
        return map
    }()

    static var allCurrencies: [CurrencyOption] {
        currencyCache
    }

    /// Backwards-compatible alias for quick references.
    static var supportedCurrencies: [CurrencyOption] {
        currencyCache
    }

    static func option(for code: String) -> CurrencyOption? {
        currencyCache.first { $0.code == code }
    }

    private static func resolvedSymbol(for code: String, locale: Locale) -> String {
        switch code {
        case "IDR": return "Rp"
        case "INR": return "₹"
        case "USD": return "$"
        case "EUR": return "€"
        case "GBP": return "£"
        case "JPY": return "¥"
        case "THB": return "฿"
        case "SGD": return "S$"
        case "MYR": return "RM"
        case "VND": return "₫"
        case "CAD": return "CA$"
        case "AUD": return "A$"
        case "AED": return "AED "
        case "CHF": return "CHF "
        default:
            let formatter = NumberFormatter()
            formatter.numberStyle = .currency
            formatter.currencyCode = code
            formatter.locale = locale
            if let sym = formatter.currencySymbol, !sym.isEmpty {
                return sym.count > 2 ? "\(sym) " : sym
            }
            return "\(code) "
        }
    }

    static func defaultCurrencyCode() -> String {
        let local = Locale.current.currency?.identifier ?? "USD"
        if symbolMap[local] != nil {
            return local
        }
        return "USD"
    }

    static func symbol(for code: String) -> String {
        symbolMap[code] ?? "\(code) "
    }

    static func isZeroDecimal(_ code: String) -> Bool {
        zeroDecimalCurrencies.contains(code)
    }

    static func splitParts(_ amount: Double, currencyCode: String) -> (prefix: String, whole: String, fraction: String) {
        let absAmount = abs(amount)
        let prefix = (amount < 0 ? "−" : "") + symbol(for: currencyCode)

        if isZeroDecimal(currencyCode) {
            let rounded = Int(absAmount.rounded())
            return (prefix, formattedInteger(rounded), "")
        }

        let totalCents = Int((absAmount * 100).rounded())
        let wholeValue = totalCents / 100
        let centsValue = totalCents % 100

        let fractionString = String(format: ".%02d", centsValue)
        return (prefix, formattedInteger(wholeValue), fractionString)
    }

    static func formattedInteger(_ value: Int) -> String {
        value.formatted(.number.grouping(.automatic))
    }

    static func compact(_ amount: Double, currencyCode: String) -> String {
        let parts = splitParts(amount, currencyCode: currencyCode)
        if parts.fraction == ".00" {
            return "\(parts.prefix)\(parts.whole)"
        }
        return "\(parts.prefix)\(parts.whole)\(parts.fraction)"
    }

    /// Groups expenses by their effective currency code, keeping primary currency first.
    static func groupedTotals(
        for expenses: [Expense],
        defaultCurrency: String
    ) -> [(code: String, total: Double)] {
        var totals: [String: Double] = [:]
        for expense in expenses {
            let code = expense.effectiveCurrencyCode(defaultCode: defaultCurrency)
            totals[code, default: 0] += expense.amount
        }
        return totals
            .map { (code: $0.key, total: $0.value) }
            .sorted { lhs, rhs in
                if lhs.code == defaultCurrency { return true }
                if rhs.code == defaultCurrency { return false }
                return lhs.code < rhs.code
            }
    }
}

enum DateFormatHelper {
    static func currentMonthTitle(for date: Date = Date()) -> String {
        date.formatted(.dateTime.month(.wide)).uppercased()
    }

    static func entrySummary(_ date: Date) -> String {
        let calendar = Calendar.current
        let timeString = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(date) {
            return "Today · \(timeString)"
        }
        if calendar.isDateInYesterday(date) {
            return "Yesterday · \(timeString)"
        }
        let dateString = date.formatted(.dateTime.month(.abbreviated).day())
        return "\(dateString) · \(timeString)"
    }

    static func daySectionTitle(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "TODAY"
        }
        if calendar.isDateInYesterday(date) {
            return "YESTERDAY"
        }
        if calendar.isDate(date, equalTo: Date(), toGranularity: .year) {
            return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()).uppercased()
        }
        return date.formatted(.dateTime.month(.abbreviated).day().year()).uppercased()
    }
}
