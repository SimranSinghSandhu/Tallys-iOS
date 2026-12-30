import Foundation
import SwiftData

@Model
final class Expense {
    var id: UUID
    var title: String
    var amount: Double
    var date: Date
    var category: ExpenseCategory?
    var createdAt: Date
    @Attribute(.externalStorage) var receiptImageData: Data?
    /// Set when this expense was automatically created by a RecurringPayment.
    var recurringPaymentID: UUID?

    init(
        id: UUID = UUID(),
        title: String,
        amount: Double,
        date: Date = Date(),
        category: ExpenseCategory? = nil,
        createdAt: Date = Date(),
        receiptImageData: Data? = nil,
        recurringPaymentID: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.amount = amount
        self.date = date
        self.category = category
        self.createdAt = createdAt
        self.receiptImageData = receiptImageData
        self.recurringPaymentID = recurringPaymentID
    }

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return category?.name ?? "Expense"
    }

    func effectiveCurrencyCode(defaultCode: String) -> String {
        category?.effectiveCurrencyCode(defaultCode: defaultCode) ?? defaultCode
    }
}

@MainActor
enum SampleData {
    static func insertSampleExpenses(into context: ModelContext, categories: [ExpenseCategory]) {
        let topLevel = categories.filter(\.isTopLevel)
        guard !topLevel.isEmpty else { return }
        func cat(_ name: String) -> ExpenseCategory? {
            topLevel.first { $0.name.lowercased() == name.lowercased() } ?? topLevel.first
        }

        let calendar = Calendar.current
        let now = Date()
        let items: [(title: String, amount: Double, daysAgo: Int, hour: Int, minute: Int, category: String)] = [
            ("Morning coffee", 5.50, 0, 9, 15, "Food"),
            ("Subway pass", 18.00, 0, 8, 40, "Transport"),
            ("Grocery run", 64.20, 1, 18, 25, "Food"),
            ("Running shoes", 95.00, 2, 14, 10, "Shopping"),
            ("Electricity bill", 72.40, 3, 11, 0, "Bills"),
            ("Pharmacy", 24.50, 4, 16, 45, "Health"),
            ("Swift book", 39.00, 5, 20, 10, "Education"),
            ("Cinema tickets", 28.00, 6, 19, 30, "Fun"),
        ]

        for item in items {
            let day = calendar.date(byAdding: .day, value: -item.daysAgo, to: now) ?? now
            let date = calendar.date(bySettingHour: item.hour, minute: item.minute, second: 0, of: day) ?? day
            let expense = Expense(
                title: item.title,
                amount: item.amount,
                date: date,
                category: cat(item.category)
            )
            context.insert(expense)
        }
        try? context.save()
    }
}
