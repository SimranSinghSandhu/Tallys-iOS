import SwiftUI
import SwiftData

struct CategoriesSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ExpenseCategory.sortOrder) private var categories: [ExpenseCategory]

    let defaultCurrencyCode: String
    var showsBackButton: Bool = true

    @State private var showingAddCategory = false
    @State private var editingCategory: ExpenseCategory?
    @State private var pendingDeleteCategory: ExpenseCategory?

    private var topLevelCategories: [ExpenseCategory] {
        categories.filter(\.isTopLevel)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Clean Deep Slate header
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    if showsBackButton {
                        Button {
                            dismiss()
                        } label: {
                            NativeBackIcon(color: Palette.lightInk)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Back")
                    }

                    Spacer()

                    Text("\(topLevelCategories.count) TOTAL")
                        .font(AppFont.label(10, weight: .medium))
                        .tracking(1.0)
                        .foregroundStyle(Palette.lightInkMuted)
                }

                Text("Categories")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Palette.lightInk)
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.slateDeep.ignoresSafeArea(edges: .top))

            List {
                // Clean New Category row on subtle elevated canvas
                Button {
                    showingAddCategory = true
                } label: {
                    VStack(spacing: 0) {
                        HStack(spacing: 14) {
                            ZStack {
                                Rectangle()
                                    .fill(Palette.butter)
                                    .frame(width: 38, height: 38)
                                Image(systemName: "plus")
                                    .font(.system(size: 17, weight: .medium))
                                    .foregroundStyle(Palette.ink)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text("New Category")
                                    .font(AppFont.display(16, weight: .semibold))
                                    .foregroundStyle(Palette.ink)
                                Text("Create a category or subcategory")
                                    .font(AppFont.display(12))
                                    .foregroundStyle(Palette.inkMuted)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Palette.inkMuted)
                        }
                        .padding(.horizontal, 22)
                        .padding(.vertical, 16)
                        .contentShape(Rectangle())

                        Rectangle()
                            .fill(Palette.hairline)
                            .frame(height: 0.75)
                    }
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Palette.canvasElevated.opacity(0.6))

                ForEach(topLevelCategories) { category in
                    Button {
                        editingCategory = category
                    } label: {
                        let subCount = category.subcategories.count
                        let entryCount = category.totalRecursiveExpenseCount
                        let customCode = category.currencyCode

                        VStack(spacing: 0) {
                            HStack(spacing: 14) {
                                // Category color used intentionally as a crisp icon tile
                                ZStack {
                                    Rectangle()
                                        .fill(category.color)
                                        .frame(width: 38, height: 38)
                                    Image(systemName: category.iconName)
                                        .font(.system(size: 15, weight: .regular))
                                        .foregroundStyle(category.prefersLightInk ? Palette.lightInk : Palette.ink)
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(category.name)
                                        .font(AppFont.display(16, weight: .medium))
                                        .foregroundStyle(Palette.ink)

                                    HStack(spacing: 8) {
                                        if let customCode, customCode != defaultCurrencyCode {
                                            Text(customCode)
                                                .font(AppFont.label(9, weight: .semibold))
                                                .tracking(0.6)
                                                .foregroundStyle(Palette.inkSecondary)
                                        }
                                        if subCount > 0 {
                                            Text(subCount == 1 ? "1 SUB" : "\(subCount) SUBS")
                                                .font(AppFont.label(9, weight: .medium))
                                                .tracking(0.6)
                                                .foregroundStyle(Palette.inkMuted)
                                        }
                                        if entryCount > 0 {
                                            Text(entryCount == 1 ? "1 ENTRY" : "\(entryCount) ENTRIES")
                                                .font(AppFont.label(9, weight: .medium))
                                                .tracking(0.6)
                                                .foregroundStyle(Palette.inkMuted)
                                        }
                                        if subCount == 0 && entryCount == 0 && (customCode == nil || customCode == defaultCurrencyCode) {
                                            Text("TAP TO MANAGE")
                                                .font(AppFont.label(9, weight: .medium))
                                                .tracking(0.6)
                                                .foregroundStyle(Palette.inkMuted.opacity(0.8))
                                        }
                                    }
                                }

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Palette.inkMuted)
                            }
                            .padding(.horizontal, 22)
                            .padding(.vertical, 14)
                            .contentShape(Rectangle())

                            Rectangle()
                                .fill(Palette.hairline)
                                .frame(height: 0.75)
                                .padding(.leading, 74)
                        }
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Palette.canvas)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            if category.totalRecursiveExpenseCount == 0 && category.subcategories.isEmpty {
                                category.deleteWithContents(in: modelContext)
                            } else {
                                pendingDeleteCategory = category
                            }
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .tint(Color(hex: 0xC44536))
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Palette.canvas)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .background(Group { if showsBackButton { SwipeBackEnabler() } })
        .sheet(isPresented: $showingAddCategory) {
            AddCategorySheet(
                categories: categories,
                defaultCurrencyCode: defaultCurrencyCode
            )
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $editingCategory) { category in
            ManageCategorySheet(
                category: category,
                defaultCurrencyCode: defaultCurrencyCode
            )
            .presentationDragIndicator(.visible)
        }
        .alert(
            "Delete \"\(pendingDeleteCategory?.name ?? "")\"?",
            isPresented: Binding(
                get: { pendingDeleteCategory != nil },
                set: { if !$0 { pendingDeleteCategory = nil } }
            )
        ) {
            Button("Delete", role: .destructive) {
                if let cat = pendingDeleteCategory {
                    cat.deleteWithContents(in: modelContext)
                    pendingDeleteCategory = nil
                }
            }
            Button("Cancel", role: .cancel) {
                pendingDeleteCategory = nil
            }
        } message: {
            if let cat = pendingDeleteCategory {
                let entryCount = cat.totalRecursiveExpenseCount
                let subCount = cat.subcategories.count
                if entryCount > 0 && subCount > 0 {
                    Text("All \(entryCount) entries and \(subCount) subcategories inside \"\(cat.name)\" will also be deleted. This cannot be undone.")
                } else if entryCount > 0 {
                    Text("All \(entryCount) entries inside \"\(cat.name)\" will also be deleted. This cannot be undone.")
                } else if subCount > 0 {
                    Text("\(subCount) subcategories inside \"\(cat.name)\" will also be deleted.")
                }
            }
        }
    }
}
