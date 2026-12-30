import Foundation
import SwiftData

@Model
final class RecurringPayment {
    var id: UUID
    var title: String
    var amount: Double
    var startDate: Date
    var endDate: Date
    var isActive: Bool
    var category: ExpenseCategory?
    /// Tracks month keys ("YYYY-MM") already generated so deleted entries never respawn.
    var processedMonthKeys: [String]
    var createdAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        amount: Double,
        startDate: Date,
        endDate: Date,
        isActive: Bool = true,
        category: ExpenseCategory? = nil,
        processedMonthKeys: [String] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.amount = amount
        self.startDate = startDate
        self.endDate = max(endDate, startDate)
        self.isActive = isActive
        self.category = category
        self.processedMonthKeys = processedMonthKeys
        self.createdAt = createdAt
    }

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return category?.name ?? "Recurring Bill"
    }

    /// Day of the month anchored to `startDate` (1...31).
    var billingDay: Int {
        Calendar.current.component(.day, from: startDate)
    }

    var ordinalBillingDay: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        return formatter.string(from: NSNumber(value: billingDay)) ?? "\(billingDay)"
    }

    func effectiveCurrencyCode(defaultCode: String) -> String {
        category?.effectiveCurrencyCode(defaultCode: defaultCode) ?? defaultCode
    }

    var isEnded: Bool {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())
        let endStart = cal.startOfDay(for: endDate)
        return endStart < todayStart
    }

    /// Computes total number of monthly occurrences between startDate and endDate (inclusive).
    var totalScheduledPayments: Int {
        scheduledOccurrenceDates(upTo: endDate).count
    }

    /// Next upcoming occurrence date on or after today (if within range).
    var nextOccurrenceDate: Date? {
        guard isActive else { return nil }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let allDates = scheduledOccurrenceDates(upTo: endDate)
        return allDates.first { date in
            let key = Self.monthKey(for: date)
            return cal.startOfDay(for: date) >= today && !processedMonthKeys.contains(key)
        }
    }

    /// Generates all scheduled monthly occurrence dates between `startDate` and `limitDate` inclusive.
    func scheduledOccurrenceDates(upTo limitDate: Date) -> [Date] {
        let cal = Calendar.current
        let startDay = cal.startOfDay(for: startDate)
        let endCap = min(cal.startOfDay(for: endDate), cal.startOfDay(for: limitDate))
        guard startDay <= endCap else { return [] }

        let targetDay = cal.component(.day, from: startDate)
        let startYear = cal.component(.year, from: startDate)
        let startMonth = cal.component(.month, from: startDate)

        var dates: [Date] = []
        var offset = 0

        while offset < 1200 { // safety cap (100 years)
            guard let monthStart = cal.date(from: DateComponents(year: startYear, month: startMonth + offset, day: 1)),
                  let range = cal.range(of: .day, in: .month, for: monthStart) else {
                break
            }
            let clampedDay = min(targetDay, range.count)
            let year = cal.component(.year, from: monthStart)
            let month = cal.component(.month, from: monthStart)

            guard let occurrence = cal.date(from: DateComponents(year: year, month: month, day: clampedDay, hour: 9, minute: 0)) else {
                break
            }

            let occStart = cal.startOfDay(for: occurrence)
            if occStart > endCap {
                break
            }
            if occStart >= startDay {
                dates.append(occurrence)
            }
            offset += 1
        }
        return dates
    }

    static func monthKey(for date: Date) -> String {
        let cal = Calendar.current
        let y = cal.component(.year, from: date)
        let m = cal.component(.month, from: date)
        return String(format: "%04d-%02d", y, m)
    }
}

@MainActor
enum RecurringPaymentEngine {
    /// Checks all active recurring payments and inserts any due normal `Expense` entries.
    /// Returns the number of newly created entries and notifies the user locally.
    @discardableResult
    static func processDuePayments(
        in context: ModelContext,
        defaultCurrencyCode: String
    ) -> Int {
        let descriptor = FetchDescriptor<RecurringPayment>()
        guard let schedules = try? context.fetch(descriptor), !schedules.isEmpty else {
            return 0
        }

        let today = Date()
        var createdCount = 0

        for schedule in schedules where schedule.isActive {
            let dueDates = schedule.scheduledOccurrenceDates(upTo: today)
            var processed = Set(schedule.processedMonthKeys)

            for dueDate in dueDates {
                let key = RecurringPayment.monthKey(for: dueDate)
                if processed.contains(key) {
                    continue
                }

                let expense = Expense(
                    title: schedule.displayTitle,
                    amount: schedule.amount,
                    date: dueDate,
                    category: schedule.category,
                    createdAt: Date(),
                    receiptImageData: nil,
                    recurringPaymentID: schedule.id
                )
                context.insert(expense)
                processed.insert(key)
                createdCount += 1
            }

            if processed.count != schedule.processedMonthKeys.count {
                schedule.processedMonthKeys = Array(processed).sorted()
            }
        }

        if createdCount > 0 {
            try? context.save()
        }
        return createdCount
    }
}
