import Foundation
import SwiftData

/// Two-way offline-first sync between SwiftData and Supabase.
/// Ensures server-side `pg_cron` recurring loan/bill entries pull smoothly onto the device
/// and local edits/photos back up automatically once signed in.
@MainActor
enum SyncService {
    private static let lastSyncedKey = "supabase.lastSyncedAt"

    static var lastSyncedDate: Date? {
        get { UserDefaults.standard.object(forKey: lastSyncedKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: lastSyncedKey) }
    }

    // MARK: - DTOs

    private struct ProfileDTO: Codable {
        let id: UUID
        let phone: String?
        let full_name: String
        let email: String
        let default_currency: String
    }

    private struct CategoryDTO: Codable {
        let id: UUID
        let user_id: UUID
        let name: String
        let color_hex: String
        let icon_name: String
        let sort_order: Int
        let is_system: Bool
        let currency_code: String?
        let parent_id: UUID?
    }

    private struct RecurringDTO: Codable {
        let id: UUID
        let user_id: UUID
        let title: String
        let amount: Double
        let start_date: Date
        let end_date: Date
        let is_active: Bool
        let category_id: UUID?
        let processed_month_keys: [String]
        let created_at: Date
    }

    private struct ExpenseDTO: Codable {
        let id: UUID
        let user_id: UUID
        let title: String
        let amount: Double
        let date: Date
        let created_at: Date
        let category_id: UUID?
        let recurring_payment_id: UUID?
        let receipt_path: String?
    }

    // MARK: - Full Sync

    @discardableResult
    static func syncAll(
        context: ModelContext,
        defaultCurrencyCode: String,
        fullName: String,
        email: String
    ) async throws -> Int {
        let client = SupabaseClient.shared
        let session = try await client.validSession()
        let userID = session.userID

        // 1. Push profile
        let profile = ProfileDTO(
            id: userID,
            phone: session.phone,
            full_name: fullName,
            email: email,
            default_currency: defaultCurrencyCode
        )
        try await client.upsert(table: "profiles", rows: [profile])

        // 2. Push local categories (top-level first for FK safety, then subcategories)
        let localCategories = (try? context.fetch(FetchDescriptor<ExpenseCategory>())) ?? []
        let topDTOs = localCategories.filter(\.isTopLevel).map {
            CategoryDTO(
                id: $0.id, user_id: userID, name: $0.name, color_hex: $0.colorHex,
                icon_name: $0.iconName, sort_order: $0.sortOrder, is_system: $0.isSystem,
                currency_code: $0.currencyCode, parent_id: nil
            )
        }
        let subDTOs = localCategories.filter { !$0.isTopLevel }.map {
            CategoryDTO(
                id: $0.id, user_id: userID, name: $0.name, color_hex: $0.colorHex,
                icon_name: $0.iconName, sort_order: $0.sortOrder, is_system: $0.isSystem,
                currency_code: $0.currencyCode, parent_id: $0.parent?.id
            )
        }
        try await client.upsert(table: "categories", rows: topDTOs)
        try await client.upsert(table: "categories", rows: subDTOs)

        // 3. Push local recurring payments
        let localRecurring = (try? context.fetch(FetchDescriptor<RecurringPayment>())) ?? []
        let recDTOs = localRecurring.map {
            RecurringDTO(
                id: $0.id, user_id: userID, title: $0.title, amount: $0.amount,
                start_date: $0.startDate, end_date: $0.endDate, is_active: $0.isActive,
                category_id: $0.category?.id, processed_month_keys: $0.processedMonthKeys,
                created_at: $0.createdAt
            )
        }
        try await client.upsert(table: "recurring_payments", rows: recDTOs)

        // 4. Push local expenses + upload any new receipt photos
        let localExpenses = (try? context.fetch(FetchDescriptor<Expense>())) ?? []
        var expenseDTOs: [ExpenseDTO] = []
        for exp in localExpenses {
            var receiptPath: String?
            if let data = exp.receiptImageData {
                receiptPath = try? await client.uploadReceipt(expenseID: exp.id, data: data)
            }
            expenseDTOs.append(
                ExpenseDTO(
                    id: exp.id, user_id: userID, title: exp.title, amount: exp.amount,
                    date: exp.date, created_at: exp.createdAt,
                    category_id: exp.category?.id,
                    recurring_payment_id: exp.recurringPaymentID,
                    receipt_path: receiptPath
                )
            )
        }
        try await client.upsert(table: "expenses", rows: expenseDTOs)

        // 5. Pull remote categories, recurring payments, and expenses (captures pg_cron auto-entries!)
        let remoteCategories: [CategoryDTO] = try await client.get(
            table: "categories",
            queryItems: [URLQueryItem(name: "select", value: "*")]
        )
        let remoteRecurring: [RecurringDTO] = try await client.get(
            table: "recurring_payments",
            queryItems: [URLQueryItem(name: "select", value: "*")]
        )
        let remoteExpenses: [ExpenseDTO] = try await client.get(
            table: "expenses",
            queryItems: [URLQueryItem(name: "select", value: "*")]
        )

        var categoryByID: [UUID: ExpenseCategory] = Dictionary(uniqueKeysWithValues: localCategories.map { ($0.id, $0) })

        // Insert missing top-level categories
        for dto in remoteCategories where dto.parent_id == nil {
            if categoryByID[dto.id] == nil {
                let newCat = ExpenseCategory(
                    id: dto.id, name: dto.name, colorHex: dto.color_hex,
                    iconName: dto.icon_name, sortOrder: dto.sort_order,
                    isSystem: dto.is_system, currencyCode: dto.currency_code, parent: nil
                )
                context.insert(newCat)
                categoryByID[dto.id] = newCat
            }
        }

        // Insert missing subcategories
        for dto in remoteCategories where dto.parent_id != nil {
            if categoryByID[dto.id] == nil {
                let parent = dto.parent_id.flatMap { categoryByID[$0] }
                let newCat = ExpenseCategory(
                    id: dto.id, name: dto.name, colorHex: dto.color_hex,
                    iconName: dto.icon_name, sortOrder: dto.sort_order,
                    isSystem: dto.is_system, currencyCode: dto.currency_code, parent: parent
                )
                context.insert(newCat)
                categoryByID[dto.id] = newCat
            }
        }

        // Merge recurring payments (union processed_month_keys so neither side duplicates!)
        let recurringByID: [UUID: RecurringPayment] = Dictionary(uniqueKeysWithValues: localRecurring.map { ($0.id, $0) })
        for dto in remoteRecurring {
            if let existing = recurringByID[dto.id] {
                let mergedKeys = Array(Set(existing.processedMonthKeys).union(dto.processed_month_keys)).sorted()
                existing.processedMonthKeys = mergedKeys
            } else {
                let rec = RecurringPayment(
                    id: dto.id, title: dto.title, amount: dto.amount,
                    startDate: dto.start_date, endDate: dto.end_date,
                    isActive: dto.is_active,
                    category: dto.category_id.flatMap { categoryByID[$0] },
                    processedMonthKeys: dto.processed_month_keys,
                    createdAt: dto.created_at
                )
                context.insert(rec)
            }
        }

        // Insert any expenses created on the server (e.g. via pg_cron or another phone!)
        let existingExpenseIDs = Set(localExpenses.map(\.id))
        var newlyPulled = 0

        for dto in remoteExpenses where !existingExpenseIDs.contains(dto.id) {
            var downloadedImage: Data?
            if let path = dto.receipt_path {
                downloadedImage = try? await client.downloadReceipt(path: path)
            }
            let cat = dto.category_id.flatMap { categoryByID[$0] }
            let expense = Expense(
                id: dto.id, title: dto.title, amount: dto.amount,
                date: dto.date, category: cat, createdAt: dto.created_at,
                receiptImageData: downloadedImage,
                recurringPaymentID: dto.recurring_payment_id
            )
            context.insert(expense)
            newlyPulled += 1
        }

        try? context.save()
        lastSyncedDate = Date()
        return newlyPulled
    }

    static func pushProfileOnly(fullName: String, email: String, defaultCurrencyCode: String) async {
        let client = SupabaseClient.shared
        guard let session = try? await client.validSession() else { return }
        let profile = ProfileDTO(
            id: session.userID,
            phone: session.phone,
            full_name: fullName,
            email: email,
            default_currency: defaultCurrencyCode
        )
        try? await client.upsert(table: "profiles", rows: [profile])
    }

    static func deleteRemote(table: String, id: UUID) async {
        guard SupabaseClient.shared.isAuthenticated else { return }
        try? await SupabaseClient.shared.delete(table: table, id: id)
    }
}
