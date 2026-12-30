import SwiftUI
import SwiftData

/// Clean inline chip-style category / subcategory creator with offline smart icon preview.
struct AddCategorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let categories: [ExpenseCategory]
    let defaultCurrencyCode: String
    /// Optional hook so callers (like AddExpenseSheet) can auto-select the newly created category.
    var onCreated: ((ExpenseCategory) -> Void)? = nil

    @State private var name: String = ""
    @State private var selectedHex: String = "4B5248"
    @State private var selectedCurrency: String = "" // "" = default
    @State private var selectedParentID: UUID? = nil // nil = top-level
    @State private var showingAllCurrencies = false

    @FocusState private var nameFocused: Bool

    private var topLevelCategories: [ExpenseCategory] {
        categories.filter(\.isTopLevel)
    }

    private var selectedParent: ExpenseCategory? {
        guard let selectedParentID else { return nil }
        return topLevelCategories.first { $0.id == selectedParentID }
    }

    private var previewIcon: String {
        SmartIconMatcher.iconName(for: name, fallback: selectedParent == nil ? "tag" : "circle.grid.2x2")
    }

    private var quickCurrencies: [CurrencyOption] {
        var list: [CurrencyOption] = []
        // Include USD alongside Default (when Default isn't already USD)
        if defaultCurrencyCode != "USD", let usd = MoneyFormat.option(for: "USD") {
            list.append(usd)
        }
        // Show the picked custom currency once the user selects one from MORE…
        if !selectedCurrency.isEmpty,
           selectedCurrency != defaultCurrencyCode,
           !list.contains(where: { $0.code == selectedCurrency }),
           let custom = MoneyFormat.option(for: selectedCurrency) {
            list.append(custom)
        }
        return list
    }

    private var canCreate: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            // Modal header: X close only (no back arrow)
            HStack {
                Button {
                    dismiss()
                } label: {
                    NativeCloseIcon(tint: Palette.ink)
                }
                .accessibilityLabel("Close")

                Spacer()

                Text("NEW CATEGORY")
                    .font(AppFont.label(11, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(Palette.ink)

                Spacer()

                Color.clear.frame(width: 34, height: 34)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    // Inline name field with live auto-matched icon badge
                    HStack(spacing: 12) {
                        ZStack {
                            Rectangle()
                                .fill(selectedParent?.color ?? Palette.color(forHex: selectedHex))
                                .frame(width: 44, height: 44)
                            Image(systemName: previewIcon)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(Palette.lightInk)
                        }

                        TextField(
                            selectedParent == nil ? "e.g. Bali Expenses, Goa" : "e.g. Bills, Food",
                            text: $name
                        )
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(Palette.ink)
                        .focused($nameFocused)
                        .padding(.vertical, 8)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Palette.hairline).frame(height: 1)
                        }
                    }

                    // Place inside horizontal chip strip
                    VStack(alignment: .leading, spacing: 8) {
                        Text("PLACE INSIDE")
                            .font(AppFont.label(9, weight: .medium))
                            .tracking(1.0)
                            .foregroundStyle(Palette.inkMuted)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                smallChip(label: "TOP LEVEL", isSelected: selectedParentID == nil) {
                                    selectedParentID = nil
                                }
                                ForEach(topLevelCategories) { parent in
                                    smallChip(
                                        label: parent.uppercaseName,
                                        isSelected: selectedParentID == parent.id
                                    ) {
                                        selectedParentID = parent.id
                                    }
                                }
                            }
                        }
                    }

                    if selectedParent == nil {
                        // Horizontal currency chip bar + MORE... for all world currencies
                        VStack(alignment: .leading, spacing: 8) {
                            Text("CATEGORY CURRENCY")
                                .font(AppFont.label(9, weight: .medium))
                                .tracking(1.0)
                                .foregroundStyle(Palette.inkMuted)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    smallChip(
                                        label: "DEFAULT (\(defaultCurrencyCode))",
                                        isSelected: selectedCurrency.isEmpty
                                    ) {
                                        selectedCurrency = ""
                                    }
                                    ForEach(quickCurrencies) { item in
                                        smallChip(
                                            label: "\(item.trimmedSymbol) \(item.code)",
                                            isSelected: selectedCurrency == item.code
                                        ) {
                                            selectedCurrency = item.code
                                        }
                                    }
                                    Button {
                                        nameFocused = false
                                        showingAllCurrencies = true
                                    } label: {
                                        Text("MORE…")
                                            .font(AppFont.label(10, weight: .semibold))
                                            .tracking(0.8)
                                            .foregroundStyle(Palette.ink)
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 7)
                                            .overlay(
                                                Rectangle()
                                                    .strokeBorder(Palette.hairline, style: StrokeStyle(lineWidth: 0.85, dash: [3, 2]))
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // Muted color swatch circles (no yellow/red)
                        VStack(alignment: .leading, spacing: 10) {
                            Text("COLOR")
                                .font(AppFont.label(9, weight: .medium))
                                .tracking(1.0)
                                .foregroundStyle(Palette.inkMuted)

                            HStack(spacing: 10) {
                                ForEach(Palette.bandOptions, id: \.hex) { option in
                                    let isSelected = selectedHex == option.hex
                                    Button {
                                        selectedHex = option.hex
                                    } label: {
                                        Circle()
                                            .fill(Palette.color(forHex: option.hex))
                                            .frame(width: 28, height: 28)
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(Palette.ink, lineWidth: isSelected ? 2 : 0)
                                                    .padding(-3)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(option.name)
                                }
                            }
                        }
                    } else if let parent = selectedParent {
                        Text("Inherits \(parent.name)'s color and currency (\(parent.effectiveCurrencyCode(defaultCode: defaultCurrencyCode))).")
                            .font(AppFont.display(12))
                            .foregroundStyle(Palette.inkMuted)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 6)
                .padding(.bottom, 20)
            }

            // Bottom create button
            VStack(spacing: 0) {
                Rectangle().fill(Palette.hairline).frame(height: 0.75)

                Button {
                    createCategory()
                } label: {
                    Text(selectedParent == nil ? "CREATE CATEGORY" : "CREATE SUBCATEGORY")
                        .font(AppFont.label(13, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(canCreate ? Palette.butter : Palette.inkMuted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(canCreate ? Palette.ink : Palette.canvasSubtle)
                }
                .disabled(!canCreate)
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
        }
        .background(Palette.canvas.ignoresSafeArea())
        .sheet(isPresented: $showingAllCurrencies) {
            CurrencyPickerView(
                title: "Category Currency",
                selectedCode: selectedCurrency,
                allowsInheritDefault: true,
                defaultCode: defaultCurrencyCode,
                isModal: true
            ) { code in
                selectedCurrency = code
            }
            .presentationDragIndicator(.visible)
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                nameFocused = true
            }
        }
    }

    private func smallChip(label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(AppFont.label(10, weight: isSelected ? .semibold : .medium))
                .tracking(0.8)
                .foregroundStyle(isSelected ? Palette.butter : Palette.ink)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(isSelected ? Palette.ink : Color.clear)
                .overlay(
                    Rectangle()
                        .strokeBorder(isSelected ? Palette.ink : Palette.hairline, lineWidth: 0.75)
                )
        }
        .buttonStyle(.plain)
    }

    private func createCategory() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let icon = SmartIconMatcher.iconName(for: trimmed, fallback: selectedParent == nil ? "tag" : "circle.grid.2x2")
        let created: ExpenseCategory

        if let parent = selectedParent {
            let nextOrder = (parent.subcategories.map(\.sortOrder).max() ?? -1) + 1
            created = ExpenseCategory(
                name: trimmed,
                colorHex: parent.colorHex,
                iconName: icon,
                sortOrder: nextOrder,
                isSystem: false,
                currencyCode: nil,
                parent: nil
            )
            modelContext.insert(created)
            created.parent = parent
            if !parent.subcategories.contains(where: { $0.id == created.id }) {
                parent.subcategories.append(created)
            }
        } else {
            let nextOrder = (topLevelCategories.map(\.sortOrder).max() ?? -1) + 1
            created = ExpenseCategory(
                name: trimmed,
                colorHex: selectedHex,
                iconName: icon,
                sortOrder: nextOrder,
                isSystem: false,
                currencyCode: selectedCurrency.isEmpty ? nil : selectedCurrency,
                parent: nil
            )
            modelContext.insert(created)
        }

        try? modelContext.save()
        onCreated?(created)
        dismiss()
    }
}
