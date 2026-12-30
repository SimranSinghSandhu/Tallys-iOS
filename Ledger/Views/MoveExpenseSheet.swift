import SwiftUI
import SwiftData

struct MoveExpenseSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let expense: Expense
    let categories: [ExpenseCategory]
    let defaultCurrencyCode: String
    /// Optional hook so caller can animate the row out before reassigning category.
    var onMoveSelected: ((Expense, ExpenseCategory) -> Void)? = nil

    @State private var movePulse = 0

    private var topLevelCategories: [ExpenseCategory] {
        categories.filter(\.isTopLevel)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Modal header (X only)
            HStack {
                Button {
                    dismiss()
                } label: {
                    NativeCloseIcon(tint: Palette.ink)
                }
                .accessibilityLabel("Close")

                Spacer()

                Text("MOVE ENTRY")
                    .font(AppFont.label(11, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(Palette.ink)

                Spacer()

                Color.clear.frame(width: 36, height: 36)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)

            // Entry summary butter banner
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(expense.displayTitle)
                        .font(AppFont.display(18, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    Text("CURRENTLY IN \(expense.category?.displayBreadcrumb ?? "NONE")")
                        .font(AppFont.label(10, weight: .medium))
                        .tracking(0.9)
                        .foregroundStyle(Palette.ink.opacity(0.6))
                }

                Spacer()

                MoneyText(
                    amount: expense.amount,
                    currencyCode: expense.effectiveCurrencyCode(defaultCode: defaultCurrencyCode),
                    size: 20,
                    weight: .medium,
                    color: Palette.ink,
                    fractionOpacity: 0.42
                )
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity)
            .background(Palette.butter)

            // Calm sage list with crisp category color icon tiles (no clashing full-row slabs)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(topLevelCategories) { parent in
                        categoryRow(parent, isSubcategory: false)

                        ForEach(parent.subcategoriesByUsage) { sub in
                            categoryRow(sub, isSubcategory: true)
                        }
                    }
                }
                .padding(.bottom, 24)
            }
            .background(Palette.canvas)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .sensoryFeedback(.success, trigger: movePulse)
    }

    private func categoryRow(_ target: ExpenseCategory, isSubcategory: Bool) -> some View {
        let isCurrent = expense.category?.id == target.id
        let targetCurrency = target.effectiveCurrencyCode(defaultCode: defaultCurrencyCode)
        let showsCurrencyNote = targetCurrency != defaultCurrencyCode || target.currencyCode != nil

        return Button {
            movePulse += 1
            if let onMoveSelected {
                dismiss()
                onMoveSelected(expense, target)
            } else {
                expense.category = target
                try? modelContext.save()
                dismiss()
            }
        } label: {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    if isSubcategory {
                        Rectangle()
                            .fill(Palette.hairline)
                            .frame(width: 14, height: 1)
                            .padding(.leading, 18)
                    }

                    ZStack {
                        Rectangle()
                            .fill(target.color)
                            .frame(width: isSubcategory ? 28 : 34, height: isSubcategory ? 28 : 34)
                        Image(systemName: target.iconName)
                            .font(.system(size: isSubcategory ? 12 : 14, weight: .regular))
                            .foregroundStyle(target.prefersLightInk ? Palette.lightInk : Palette.ink)
                    }

                    Text(target.name)
                        .font(AppFont.display(isSubcategory ? 15 : 16, weight: isCurrent ? .semibold : .medium))
                        .foregroundStyle(Palette.ink)

                    if showsCurrencyNote {
                        Text(targetCurrency)
                            .font(AppFont.label(9, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(Palette.inkSecondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .overlay(
                                Rectangle()
                                    .strokeBorder(Palette.hairline, lineWidth: 0.75)
                            )
                    }

                    Spacer()

                    if isCurrent {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Palette.ink)
                    } else {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 12, weight: .light))
                            .foregroundStyle(Palette.inkMuted)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, isSubcategory ? 12 : 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(isCurrent ? Palette.butter.opacity(0.38) : Palette.canvas)
                .contentShape(Rectangle())

                Rectangle()
                    .fill(Palette.hairline)
                    .frame(height: 0.75)
                    .padding(.leading, isSubcategory ? 78 : 68)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Move to \(target.displayBreadcrumb)")
    }
}
