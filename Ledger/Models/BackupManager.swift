import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct LedgerBackup: Codable {
    let version: Int
    let exportedAt: Date
    let defaultCurrencyCode: String
    let categories: [BackupCategory]
    let expenses: [BackupExpense]

    struct BackupCategory: Codable {
        let id: UUID
        let name: String
        let colorHex: String
        let iconName: String
        let sortOrder: Int
        let isSystem: Bool
        let currencyCode: String?
        let parentID: UUID?
    }

    struct BackupExpense: Codable {
        let id: UUID
        let title: String
        let amount: Double
        let date: Date
        let createdAt: Date
        let categoryID: UUID?
    }

    var formattedDate: String {
        exportedAt.formatted(date: .abbreviated, time: .shortened)
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let fileData = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = fileData
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

@MainActor
enum BackupManager {
    static func defaultFilename() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let stamp = formatter.string(from: Date())
        return "Tallys-Backup-\(stamp)"
    }

    static func makeDocument(
        categories: [ExpenseCategory],
        expenses: [Expense],
        defaultCurrencyCode: String
    ) throws -> BackupDocument {
        let backupCategories = categories.map { cat in
            LedgerBackup.BackupCategory(
                id: cat.id,
                name: cat.name,
                colorHex: cat.colorHex,
                iconName: cat.iconName,
                sortOrder: cat.sortOrder,
                isSystem: cat.isSystem,
                currencyCode: cat.currencyCode,
                parentID: cat.parent?.id
            )
        }

        let backupExpenses = expenses.map { exp in
            LedgerBackup.BackupExpense(
                id: exp.id,
                title: exp.title,
                amount: exp.amount,
                date: exp.date,
                createdAt: exp.createdAt,
                categoryID: exp.category?.id
            )
        }

        let payload = LedgerBackup(
            version: 1,
            exportedAt: Date(),
            defaultCurrencyCode: defaultCurrencyCode,
            categories: backupCategories,
            expenses: backupExpenses
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(payload)
        return BackupDocument(data: data)
    }

    static func decode(from url: URL) throws -> LedgerBackup {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(LedgerBackup.self, from: data)
    }

    static func restore(
        _ backup: LedgerBackup,
        into context: ModelContext
    ) throws -> String {
        // Clear existing data cleanly so restored backup matches 1:1
        try context.delete(model: Expense.self)
        try context.delete(model: ExpenseCategory.self)
        try context.save()

        var categoryMap: [UUID: ExpenseCategory] = [:]

        // First insert top-level categories
        let topLevel = backup.categories.filter { $0.parentID == nil }
        for item in topLevel {
            let category = ExpenseCategory(
                id: item.id,
                name: item.name,
                colorHex: item.colorHex,
                iconName: item.iconName,
                sortOrder: item.sortOrder,
                isSystem: item.isSystem,
                currencyCode: item.currencyCode,
                parent: nil
            )
            context.insert(category)
            categoryMap[item.id] = category
        }

        // Next insert subcategories wired to their parent
        let subs = backup.categories.filter { $0.parentID != nil }
        for item in subs {
            let parent = item.parentID.flatMap { categoryMap[$0] }
            let category = ExpenseCategory(
                id: item.id,
                name: item.name,
                colorHex: item.colorHex,
                iconName: item.iconName,
                sortOrder: item.sortOrder,
                isSystem: item.isSystem,
                currencyCode: item.currencyCode,
                parent: parent
            )
            context.insert(category)
            categoryMap[item.id] = category
        }

        // Finally insert expenses linked to their category / subcategory
        for item in backup.expenses {
            let category = item.categoryID.flatMap { categoryMap[$0] }
            let expense = Expense(
                id: item.id,
                title: item.title,
                amount: item.amount,
                date: item.date,
                category: category,
                createdAt: item.createdAt
            )
            context.insert(expense)
        }

        try context.save()
        return backup.defaultCurrencyCode
    }
}
