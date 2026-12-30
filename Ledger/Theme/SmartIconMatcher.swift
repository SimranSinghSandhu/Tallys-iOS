import Foundation

/// Offline keyword-to-SF-Symbol matcher using iOS built-in vector icons (zero internet, zero bloat).
enum SmartIconMatcher {
    private static let rules: [(keywords: [String], symbol: String)] = [
        // Food & Drinks
        (["coffee", "cafe", "latte", "espresso", "tea", "chai", "matcha", "starbucks"], "cup.and.saucer"),
        (["beer", "wine", "bar", "pub", "club", "alcohol", "cocktail", "drinks", "drink", "liquor"], "wineglass"),
        (["grocery", "groceries", "supermarket", "veggies", "vegetable", "fruit", "milk", "market", "mart", "blinkit", "zepto", "instamart"], "cart"),
        (["food", "meal", "dinner", "lunch", "breakfast", "brunch", "snack", "restaurant", "pizza", "burger", "biryani", "zomato", "swiggy", "uber eats", "eat", "bakery", "dessert", "ice cream", "cake"], "fork.knife"),

        // Bills & Utilities
        (["electricity", "electric", "power", "current", "energy"], "bolt"),
        (["water", "aqua"], "drop"),
        (["wifi", "internet", "broadband", "fiber", "data"], "wifi"),
        (["phone", "mobile", "recharge", "sim", "telecom", "airtel", "jio"], "iphone"),
        (["gas", "cylinder", "lpg"], "flame"),
        (["bill", "bills", "utility", "utilities", "invoice", "receipt", "paper"], "doc.text"),

        // Home & Stay
        (["hotel", "resort", "airbnb", "hostel", "stay", "lodge", "villa", "room", "booking"], "bed.double"),
        (["rent", "home", "house", "apartment", "flat", "mortgage", "furniture", "decor", "repair", "maintenance", "laundry", "maid", "clean"], "house"),

        // Travel & Places
        (["flight", "fly", "airline", "airport", "plane", "airfare"], "airplane"),
        (["beach", "goa", "bali", "phuket", "island", "maldives", "vacation", "holiday", "resort"], "sun.max"),
        (["trip", "travel", "tour", "luggage", "visa", "passport", "baggage"], "suitcase"),

        // Transport
        (["fuel", "petrol", "diesel", "ev", "charge", "charging"], "fuelpump"),
        (["train", "metro", "subway", "rail", "tram", "irctc"], "tram"),
        (["bus", "shuttle", "coach"], "bus"),
        (["bike", "bicycle", "cycle", "scooter", "scooty", "vespa", "motorcycle"], "bicycle"),
        (["cab", "uber", "ola", "taxi", "auto", "ride", "car", "parking", "toll", "drive", "transport", "commute"], "car"),

        // Shopping
        (["clothes", "clothing", "shirt", "dress", "fashion", "zara", "h&m", "apparel", "wear", "shoes", "sneaker", "nike"], "tshirt"),
        (["gift", "gifts", "present", "birthday", "wedding", "donation", "charity"], "gift"),
        (["tech", "laptop", "mac", "ipad", "charger", "headphone", "electronics", "gadget", "camera", "apple"], "laptopcomputer"),
        (["shopping", "shop", "amazon", "flipkart", "myntra", "mall", "store", "order", "purchase", "buy"], "bag"),

        // Health & Fitness
        (["medicine", "medicines", "meds", "pharmacy", "chemist", "tablet", "drug", "pill"], "pills"),
        (["doctor", "hospital", "clinic", "checkup", "dentist", "dental", "medical", "health", "therapy", "lab", "test"], "cross.case"),
        (["gym", "fitness", "workout", "yoga", "sport", "sports", "run", "running", "tennis", "swim", "pool"], "dumbbell"),

        // Entertainment & Lifestyle
        (["movie", "movies", "cinema", "film", "theatre", "netflix", "prime", "disney", "hotstar", "ott"], "film"),
        (["music", "spotify", "concert", "festival", "apple music", "song", "dj"], "music.note"),
        (["game", "games", "gaming", "ps5", "steam", "xbox", "fun", "party", "event", "ticket", "tickets"], "gamecontroller"),
        (["salon", "hair", "haircut", "barber", "spa", "massage", "skincare", "beauty", "cosmetic"], "scissors"),
        (["pet", "pets", "dog", "cat", "vet", "pup", "kitten"], "pawprint"),

        // Education & Work
        (["book", "books", "stationery", "pen", "notebook", "study", "course", "udemy", "tuition", "class", "school", "college", "education", "exam", "fee", "fees"], "book"),
        (["office", "work", "software", "saas", "app", "subscription", "cloud", "domain", "hosting", "server"], "briefcase"),

        // Finance
        (["loan", "emi", "debt", "credit", "card", "bank", "atm", "interest", "finance"], "creditcard"),
        (["tax", "taxes", "gst", "insurance", "policy", "premium"], "shield"),
        (["invest", "investment", "stock", "stocks", "mutual", "sip", "crypto", "saving", "savings"], "chart.line.uptrend.xyaxis"),
        (["cash", "wallet", "money", "tip", "tips", "other", "misc"], "banknote"),
    ]

    static func iconName(for rawName: String, fallback: String = "tag") -> String {
        let lower = rawName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return fallback }

        // Tokenize words cleanly
        let tokens = lower
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }

        // 1. Exact phrase / keyword match
        for rule in rules {
            for keyword in rule.keywords {
                if lower == keyword || tokens.contains(keyword) {
                    return rule.symbol
                }
            }
        }

        // 2. Singularized token check (e.g. "coffees" -> "coffee", "bills" -> "bill")
        let singularTokens = tokens.map { token -> String in
            if token.hasSuffix("ies") && token.count > 4 {
                return String(token.dropLast(3)) + "y"
            }
            if token.hasSuffix("s") && token.count > 3 {
                return String(token.dropLast())
            }
            return token
        }

        for rule in rules {
            for keyword in rule.keywords {
                if singularTokens.contains(keyword) {
                    return rule.symbol
                }
            }
        }

        // 3. Substring containment for compound words
        for rule in rules {
            for keyword in rule.keywords where keyword.count >= 4 {
                if lower.contains(keyword) {
                    return rule.symbol
                }
            }
        }

        return fallback
    }
}
