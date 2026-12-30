import Foundation
import SwiftData
import SwiftUI

@Model
final class ExpenseCategory {
    var id: UUID
    var name: String
    var colorHex: String
    var iconName: String
    var sortOrder: Int
    var isSystem: Bool
    var currencyCode: String?

    var parent: ExpenseCategory?

    @Relationship(deleteRule: .cascade, inverse: \ExpenseCategory.parent)
    var subcategories: [ExpenseCategory] = []

    @Relationship(deleteRule: .cascade, inverse: \Expense.category)
    var expenses: [Expense] = []

    init(
        id: UUID = UUID(),
        name: String,
        colorHex: String,
        iconName: String = "circle",
        sortOrder: Int = 0,
        isSystem: Bool = false,
        currencyCode: String? = nil,
        parent: ExpenseCategory? = nil
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.iconName = iconName
        self.sortOrder = sortOrder
        self.isSystem = isSystem
        self.currencyCode = currencyCode
        self.parent = parent
    }

    var isTopLevel: Bool {
        parent == nil
    }

    var topLevelCategory: ExpenseCategory {
        parent ?? self
    }

    var sortedSubcategories: [ExpenseCategory] {
        subcategories.sorted {
            if $0.sortOrder != $1.sortOrder {
                return $0.sortOrder < $1.sortOrder
            }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// Subcategories sorted by most used (highest entry count first).
    var subcategoriesByUsage: [ExpenseCategory] {
        subcategories.sorted {
            let leftCount = $0.expenses.count
            let rightCount = $1.expenses.count
            if leftCount != rightCount {
                return leftCount > rightCount
            }
            if $0.sortOrder != $1.sortOrder {
                return $0.sortOrder < $1.sortOrder
            }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// Returns self plus all direct subcategory IDs for roll-up totals and filtering.
    var selfAndSubcategoryIDs: Set<UUID> {
        var ids: Set<UUID> = [id]
        for sub in subcategories {
            ids.insert(sub.id)
        }
        return ids
    }

    var totalRecursiveExpenseCount: Int {
        expenses.count + subcategories.reduce(0) { $0 + $1.expenses.count }
    }

    var color: Color {
        Palette.color(forHex: colorHex)
    }

    var prefersLightInk: Bool {
        Palette.prefersLightInk(hex: colorHex)
    }

    var uppercaseName: String {
        name.uppercased()
    }

    var displayBreadcrumb: String {
        if let parent {
            return "\(parent.name.uppercased()) · \(name.uppercased())"
        }
        return name.uppercased()
    }

    func effectiveCurrencyCode(defaultCode: String) -> String {
        if let currencyCode, !currencyCode.isEmpty {
            return currencyCode
        }
        if let parentCode = parent?.currencyCode, !parentCode.isEmpty {
            return parentCode
        }
        return defaultCode
    }

    func deleteWithContents(in context: ModelContext) {
        let subsCopy = Array(subcategories)
        for sub in subsCopy {
            let subExpensesCopy = Array(sub.expenses)
            for expense in subExpensesCopy {
                context.delete(expense)
            }
            context.delete(sub)
        }
        let expensesCopy = Array(expenses)
        for expense in expensesCopy {
            context.delete(expense)
        }
        context.delete(self)
        try? context.save()
    }
}
