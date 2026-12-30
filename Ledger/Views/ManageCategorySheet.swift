import SwiftUI
import SwiftData

struct ManageCategorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let category: ExpenseCategory
    let defaultCurrencyCode: String
    var onDeletedParent: (() -> Void)? = nil

    @State private var nameInput: String = ""
    @State private var selectedCurrency: String = "" // "" means inherit default
    @State private var newSubName: String = ""
    @State private var pendingDeleteSub: ExpenseCategory?
    @State private var showDeleteParentAlert = false
    @State private var showingCurrencyPicker = false

    private var subs: [ExpenseCategory] {
        category.sortedSubcategories
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button {
                    saveChanges()
                    dismiss()
                } label: {
                    NativeCloseIcon(tint: Palette.ink)
                }
                .accessibilityLabel("Close")

                Spacer()

                Text("MANAGE CATEGORY")
                    .font(AppFont.label(11, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(Palette.ink)

                Spacer()

                Button {
                    saveChanges()
                    dismiss()
                } label: {
                    Text("DONE")
                        .font(AppFont.label(11, weight: .semibold))
                        .tracking(1.0)
                        .foregroundStyle(Palette.ink)
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)

            List {
                // Name block
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("CATEGORY NAME")
                            .font(AppFont.label(10, weight: .medium))
                            .tracking(1.1)
                            .foregroundStyle(Palette.ink.opacity(0.65))

                        TextField("Category name", text: $nameInput)
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .onChange(of: nameInput) { _, newValue in
                                let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                                if !trimmed.isEmpty {
                                    category.name = trimmed
                                    try? modelContext.save()
                                }
                            }
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.butter)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Palette.butter)

                    // Searchable world currency picker block
                    Button {
                        showingCurrencyPicker = true
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("CURRENCY")
                                    .font(AppFont.label(10, weight: .medium))
                                    .tracking(1.1)
                                    .foregroundStyle(Palette.inkSecondary)

                                Text(currencyDisplayText)
                                    .font(AppFont.display(16, weight: .medium))
                                    .foregroundStyle(Palette.ink)

                                Text("Search all world currencies")
                                    .font(AppFont.display(12))
                                    .foregroundStyle(Palette.inkMuted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Palette.inkMuted)
                        }
                        .padding(.horizontal, 22)
                        .padding(.vertical, 18)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparatorTint(Palette.hairline)
                    .listRowBackground(Palette.canvas)

                    // Subcategories management (only for top-level categories)
                    if category.isTopLevel {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("SUBCATEGORIES")
                                .font(AppFont.label(10, weight: .medium))
                                .tracking(1.1)
                                .foregroundStyle(Palette.inkSecondary)

                            HStack(spacing: 10) {
                                TextField("e.g. Bills, Food, Stay", text: $newSubName)
                                    .font(AppFont.display(16))
                                    .foregroundStyle(Palette.ink)
                                    .padding(.vertical, 8)
                                    .overlay(alignment: .bottom) {
                                        Rectangle().fill(Palette.hairline).frame(height: 1)
                                    }
                                    .submitLabel(.done)
                                    .onSubmit {
                                        addSubcategory()
                                    }

                                let canAdd = !newSubName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                Button {
                                    addSubcategory()
                                } label: {
                                    Text("ADD")
                                        .font(AppFont.label(11, weight: .semibold))
                                        .tracking(1.0)
                                        .foregroundStyle(canAdd ? Palette.butter : Palette.inkMuted)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(canAdd ? Palette.ink : Palette.canvasSubtle)
                                }
                                .disabled(!canAdd)
                            }
                        }
                        .padding(.horizontal, 22)
                        .padding(.top, 20)
                        .padding(.bottom, 12)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(Palette.canvas)

                        if subs.isEmpty {
                            Text("No subcategories yet. Add one above to organize inside \(category.name).")
                                .font(AppFont.display(13))
                                .foregroundStyle(Palette.inkMuted)
                                .padding(.horizontal, 22)
                                .padding(.bottom, 16)
                                .listRowInsets(EdgeInsets())
                                .listRowSeparatorTint(Palette.hairline)
                                .listRowBackground(Palette.canvas)
                        } else {
                            ForEach(subs) { sub in
                                HStack(spacing: 10) {
                                    Image(systemName: sub.iconName)
                                        .font(.system(size: 13))
                                        .foregroundStyle(Palette.inkSecondary)
                                        .frame(width: 20)

                                    Text(sub.uppercaseName)
                                        .font(AppFont.label(12, weight: .medium))
                                        .tracking(1.0)
                                        .foregroundStyle(Palette.ink)

                                    Spacer()

                                    let count = sub.expenses.count
                                    Text(count == 1 ? "1 ENTRY" : "\(count) ENTRIES")
                                        .font(AppFont.label(10, weight: .medium))
                                        .tracking(0.8)
                                        .foregroundStyle(Palette.inkMuted)
                                }
                                .padding(.horizontal, 22)
                                .padding(.vertical, 13)
                                .listRowInsets(EdgeInsets())
                                .listRowSeparatorTint(Palette.hairline)
                                .listRowBackground(Palette.canvas)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        handleDeleteSubRequest(sub)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                    .tint(Palette.terracotta)
                                }
                            }
                        }
                    }

                    // Delete category button
                    Button {
                        showDeleteParentAlert = true
                    } label: {
                        HStack {
                            Text("Delete \"\(category.name)\"")
                                .font(AppFont.display(15, weight: .medium))
                            Spacer()
                            Image(systemName: "trash")
                                .font(.system(size: 13))
                        }
                        .foregroundStyle(Palette.terracotta)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 20)
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Palette.canvas)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .onAppear {
            nameInput = category.name
            selectedCurrency = category.currencyCode ?? ""
        }
        .sheet(isPresented: $showingCurrencyPicker) {
            CurrencyPickerView(
                title: "\(category.name) Currency",
                selectedCode: selectedCurrency,
                allowsInheritDefault: true,
                defaultCode: defaultCurrencyCode,
                isModal: true
            ) { code in
                selectedCurrency = code
                category.currencyCode = code.isEmpty ? nil : code
                try? modelContext.save()
            }
            .presentationDragIndicator(.visible)
        }
        .alert(
            "Delete \"\(pendingDeleteSub?.name ?? "")\"?",
            isPresented: Binding(
                get: { pendingDeleteSub != nil },
                set: { if !$0 { pendingDeleteSub = nil } }
            )
        ) {
            Button("Delete", role: .destructive) {
                if let sub = pendingDeleteSub {
                    sub.deleteWithContents(in: modelContext)
                    pendingDeleteSub = nil
                }
            }
            Button("Cancel", role: .cancel) {
                pendingDeleteSub = nil
            }
        } message: {
            if let sub = pendingDeleteSub {
                let count = sub.expenses.count
                Text(
                    count == 1
                    ? "1 entry inside this subcategory will also be deleted. This cannot be undone."
                    : "All \(count) entries inside this subcategory will also be deleted. This cannot be undone."
                )
            }
        }
        .alert("Delete \"\(category.name)\"?", isPresented: $showDeleteParentAlert) {
            Button("Delete", role: .destructive) {
                category.deleteWithContents(in: modelContext)
                dismiss()
                onDeletedParent?()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            let entryCount = category.totalRecursiveExpenseCount
            let subCount = category.subcategories.count
            if entryCount > 0 && subCount > 0 {
                Text("This will also delete \(entryCount) entries and \(subCount) subcategories inside \"\(category.name)\". This cannot be undone.")
            } else if entryCount > 0 {
                Text("This will also delete all \(entryCount) entries inside \"\(category.name)\". This cannot be undone.")
            } else if subCount > 0 {
                Text("This will also delete \(subCount) subcategories inside \"\(category.name)\". This cannot be undone.")
            } else {
                Text("This category is empty and will be removed.")
            }
        }
    }

    private var currencyDisplayText: String {
        if selectedCurrency.isEmpty {
            return "Default (\(defaultCurrencyCode))"
        }
        if let match = MoneyFormat.option(for: selectedCurrency) {
            return "\(match.code) · \(match.trimmedSymbol) \(match.name)"
        }
        return selectedCurrency
    }

    private func addSubcategory() {
        let trimmed = newSubName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let nextOrder = (subs.map(\.sortOrder).max() ?? -1) + 1
        let icon = SmartIconMatcher.iconName(for: trimmed, fallback: "circle.grid.2x2")
        let sub = ExpenseCategory(
            name: trimmed,
            colorHex: category.colorHex,
            iconName: icon,
            sortOrder: nextOrder,
            isSystem: false,
            currencyCode: nil, // inherits parent currency automatically!
            parent: nil
        )
        modelContext.insert(sub)
        sub.parent = category
        if !category.subcategories.contains(where: { $0.id == sub.id }) {
            category.subcategories.append(sub)
        }
        try? modelContext.save()
        newSubName = ""
    }

    private func handleDeleteSubRequest(_ sub: ExpenseCategory) {
        if sub.expenses.isEmpty {
            sub.deleteWithContents(in: modelContext)
        } else {
            pendingDeleteSub = sub
        }
    }

    private func saveChanges() {
        let trimmed = nameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            category.name = trimmed
        }
        category.currencyCode = selectedCurrency.isEmpty ? nil : selectedCurrency
        try? modelContext.save()
    }
}
