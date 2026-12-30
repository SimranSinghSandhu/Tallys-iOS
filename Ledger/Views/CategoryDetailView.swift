import SwiftUI
import SwiftData

/// Native pushed view controller for a Category or All Expenses.
/// Supports iOS interactive edge swipe-back, compact colored header,
/// subtle bottom-right '+' button, and animated delete (red flash),
/// move (slate flash), and undo (spring-in + butter flash).
struct CategoryDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Expense.date, order: .reverse) private var allExpenses: [Expense]
    @Query(sort: \ExpenseCategory.sortOrder) private var categories: [ExpenseCategory]

    /// `nil` represents All Expenses (terracotta header).
    let rootCategory: ExpenseCategory?
    let defaultCurrencyCode: String
    /// Hidden when embedded side-by-side in the right pane on iPad / foldable / M1 Mac.
    var showsBackButton: Bool = true

    @State private var activeFilterTopID: UUID?
    @State private var activeSubcategoryID: UUID?
    @State private var searchText: String = ""
    @State private var showingManageCategory = false
    @State private var showingAddExpense = false
    @State private var editingExpense: Expense?
    @State private var movingExpense: Expense?

    // Row feedback animations
    @State private var deletingID: UUID?
    @State private var movingID: UUID?
    @State private var restoredID: UUID?

    // Local 5-second undo toast
    @State private var undoSnapshot: DeletedExpenseSnapshot?
    @State private var undoDismissTask: Task<Void, Never>?
    @State private var hapticCounter = 0

    private var topLevelCategories: [ExpenseCategory] {
        categories.filter(\.isTopLevel)
    }

    private var activeTopCategory: ExpenseCategory? {
        if let rootCategory {
            return rootCategory.topLevelCategory
        }
        guard let activeFilterTopID else { return nil }
        return categories.first { $0.id == activeFilterTopID }
    }

    private var activeSubcategory: ExpenseCategory? {
        if let rootCategory, !rootCategory.isTopLevel {
            return rootCategory
        }
        guard let activeSubcategoryID else { return nil }
        return activeTopCategory?.subcategories.first { $0.id == activeSubcategoryID }
    }

    private var targetAddCategory: ExpenseCategory? {
        activeSubcategory ?? activeTopCategory
    }

    private var activeCurrencyCode: String {
        targetAddCategory?.effectiveCurrencyCode(defaultCode: defaultCurrencyCode) ?? defaultCurrencyCode
    }

    private var bandColor: Color {
        activeTopCategory?.color ?? Palette.terracotta
    }

    private var usesLightInk: Bool {
        activeTopCategory?.prefersLightInk ?? true
    }

    private var fg: Color {
        usesLightInk ? Palette.lightInk : Palette.ink
    }

    private var fgMuted: Color {
        usesLightInk ? Palette.lightInkMuted : Palette.ink.opacity(0.62)
    }

    private var filteredExpenses: [Expense] {
        var result = allExpenses

        if let sub = activeSubcategory {
            result = result.filter { $0.category?.id == sub.id }
        } else if let top = activeTopCategory {
            let ids = top.selfAndSubcategoryIDs
            result = result.filter {
                guard let id = $0.category?.id else { return false }
                return ids.contains(id)
            }
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            result = result.filter {
                $0.displayTitle.localizedCaseInsensitiveContains(query) ||
                ($0.category?.displayBreadcrumb.localizedCaseInsensitiveContains(query) ?? false)
            }
        }
        return result
    }

    private var totalsByCurrency: [(code: String, total: Double)] {
        MoneyFormat.groupedTotals(for: filteredExpenses, defaultCurrency: activeCurrencyCode)
    }

    private var primaryTotal: Double {
        totalsByCurrency.first { $0.code == activeCurrencyCode }?.total ?? 0
    }

    private var extraTotals: [(code: String, total: Double)] {
        totalsByCurrency.filter { $0.code != activeCurrencyCode && $0.total > 0 }
    }

    private var groupedByDay: [(dayStart: Date, items: [Expense])] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filteredExpenses) { expense in
            calendar.startOfDay(for: expense.date)
        }
        return grouped
            .map { (dayStart: $0.key, items: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.dayStart > $1.dayStart }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                // Compact colored rectangular header (safe-area aware!)
                VStack(spacing: 0) {
                    compactHeader
                    if rootCategory == nil {
                        topCategoryFilterStrip
                    } else if let top = activeTopCategory, top.isTopLevel {
                        subcategoryFilterStrip(for: top)
                    }
                }
                .background(bandColor.ignoresSafeArea(edges: .top))

                inlineSearchBar

                if filteredExpenses.isEmpty {
                    emptyState
                } else {
                    expenseList
                }
            }
            .background(Palette.canvas.ignoresSafeArea())

            // Bottom one-handed controls: subtle Undo toast + understated corner '+' button
            HStack(alignment: .center, spacing: 10) {
                if let snapshot = undoSnapshot {
                    UndoToastView(snapshot: snapshot, onUndo: undoLastDelete)
                } else {
                    Spacer(minLength: 0)
                }

                Button {
                    hapticCounter += 1
                    showingAddExpense = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 52, height: 52)
                        .contentShape(Rectangle())
                        .shadow(color: Palette.canvas.opacity(0.9), radius: 6, x: 0, y: 0)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add expense")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .animation(.easeOut(duration: 0.22), value: undoSnapshot)
        }
        .toolbar(.hidden, for: .navigationBar)
        .background(Group { if showsBackButton { SwipeBackEnabler() } })
        .sheet(isPresented: $showingAddExpense) {
            AddExpenseSheet(
                categories: categories,
                defaultCurrencyCode: defaultCurrencyCode,
                preselectedCategory: targetAddCategory,
                expenseToEdit: nil
            )
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $editingExpense) { expense in
            AddExpenseSheet(
                categories: categories,
                defaultCurrencyCode: defaultCurrencyCode,
                preselectedCategory: expense.category,
                expenseToEdit: expense
            )
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $movingExpense) { expense in
            MoveExpenseSheet(
                expense: expense,
                categories: categories,
                defaultCurrencyCode: defaultCurrencyCode,
                onMoveSelected: animateMove
            )
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingManageCategory) {
            if let top = activeTopCategory {
                ManageCategorySheet(
                    category: top,
                    defaultCurrencyCode: defaultCurrencyCode,
                    onDeletedParent: {
                        dismiss()
                    }
                )
                .presentationDragIndicator(.visible)
            }
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: hapticCounter)
    }

    // MARK: - Compact Header

    private var compactHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                if showsBackButton {
                    Button {
                        dismiss()
                    } label: {
                        NativeBackIcon(color: fg)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back")
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(activeSubcategory?.displayBreadcrumb ?? activeTopCategory?.uppercaseName ?? "ALL EXPENSES")
                            .font(AppFont.label(11, weight: .semibold))
                            .tracking(1.1)
                            .foregroundStyle(fg)
                            .lineLimit(1)

                        if let top = activeTopCategory, let code = top.currencyCode, code != defaultCurrencyCode {
                            Text(code)
                                .font(AppFont.label(8, weight: .semibold))
                                .tracking(0.6)
                                .foregroundStyle(fg)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .overlay(
                                    Rectangle()
                                        .strokeBorder(fg.opacity(0.38), lineWidth: 0.75)
                                )
                        }
                    }

                    HStack(spacing: 8) {
                        MoneyText(
                            amount: primaryTotal,
                            currencyCode: activeCurrencyCode,
                            size: 22,
                            weight: .semibold,
                            color: fg,
                            fractionOpacity: 0.48
                        )

                        Text(
                            filteredExpenses.count == 1
                            ? "1 ITEM"
                            : "\(filteredExpenses.count) ITEMS"
                        )
                        .font(AppFont.label(10, weight: .medium))
                        .tracking(0.8)
                        .foregroundStyle(fgMuted)
                    }
                }

                Spacer(minLength: 6)

                if activeTopCategory != nil {
                    Button {
                        showingManageCategory = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(fg)
                            .frame(width: 34, height: 34)
                            .overlay(
                                Rectangle()
                                    .strokeBorder(fg.opacity(0.28), lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Manage category")
                }
            }

            if !extraTotals.isEmpty {
                let extrasLine = extraTotals
                    .map { MoneyFormat.compact($0.total, currencyCode: $0.code) }
                    .joined(separator: "  ·  ")
                Text("+ \(extrasLine)")
                    .font(AppFont.number(12, weight: .medium))
                    .foregroundStyle(fg.opacity(0.82))
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    // MARK: - Filter Strips

    private var topCategoryFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                bandChip(label: "ALL", isSelected: activeFilterTopID == nil) {
                    activeFilterTopID = nil
                    activeSubcategoryID = nil
                }
                ForEach(topLevelCategories) { category in
                    bandChip(
                        label: category.uppercaseName,
                        isSelected: activeFilterTopID == category.id
                    ) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            activeFilterTopID = category.id
                            activeSubcategoryID = nil
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 10)
        }
    }

    private func subcategoryFilterStrip(for parent: ExpenseCategory) -> some View {
        let subs = parent.subcategoriesByUsage
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                bandChip(label: "ALL", isSelected: activeSubcategoryID == nil) {
                    activeSubcategoryID = nil
                }
                ForEach(subs) { sub in
                    bandChip(
                        label: sub.uppercaseName,
                        isSelected: activeSubcategoryID == sub.id
                    ) {
                        activeSubcategoryID = sub.id
                    }
                }
                Button {
                    showingManageCategory = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 9, weight: .semibold))
                        Text("SUB")
                            .font(AppFont.label(10, weight: .semibold))
                            .tracking(0.8)
                    }
                    .foregroundStyle(fg)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .overlay(
                        Rectangle()
                            .strokeBorder(fg.opacity(0.42), style: StrokeStyle(lineWidth: 0.85, dash: [3, 2]))
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 10)
        }
    }

    private func bandChip(label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(AppFont.label(10, weight: isSelected ? .semibold : .medium))
                .tracking(0.8)
                .foregroundStyle(isSelected ? (usesLightInk ? Palette.ink : Palette.butter) : fg)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isSelected ? (usesLightInk ? Palette.butter : Palette.ink) : fg.opacity(0.08))
                .overlay(
                    Rectangle()
                        .strokeBorder(isSelected ? Color.clear : fg.opacity(0.26), lineWidth: 0.75)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Search & Animated Entries List

    private var inlineSearchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(Palette.inkMuted)
            TextField("Search expenses", text: $searchText)
                .font(AppFont.display(14))
                .foregroundStyle(Palette.ink)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.inkMuted)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 9)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Palette.hairline)
                .frame(height: 0.75)
        }
    }

    private var expenseList: some View {
        List {
            ForEach(groupedByDay, id: \.dayStart) { section in
                let dayGrouped = MoneyFormat.groupedTotals(for: section.items, defaultCurrency: activeCurrencyCode)
                let daySummary = dayGrouped
                    .map { MoneyFormat.compact($0.total, currencyCode: $0.code) }
                    .joined(separator: " · ")

                Section {
                    ForEach(section.items) { expense in
                        let isDeleting = deletingID == expense.id
                        let isMoving = movingID == expense.id
                        let isRestored = restoredID == expense.id

                        Button {
                            editingExpense = expense
                        } label: {
                            HStack(spacing: 12) {
                                // Smart category / subcategory icon badge for instant eye-scanning!
                                ZStack {
                                    Rectangle()
                                        .fill(isDeleting ? Color(hex: 0xC44536).opacity(0.85) : (expense.category?.color ?? Palette.slateMid))
                                        .frame(width: 34, height: 34)
                                    Image(systemName: expense.category?.iconName ?? "tag")
                                        .font(.system(size: 14, weight: .regular))
                                        .foregroundStyle(
                                            isDeleting || (expense.category?.prefersLightInk ?? true)
                                            ? Palette.lightInk
                                            : Palette.ink
                                        )
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(expense.displayTitle)
                                        .font(AppFont.display(15, weight: .medium))
                                        .foregroundStyle(Palette.ink)
                                        .lineLimit(1)

                                    HStack(spacing: 5) {
                                        Text(expense.category?.displayBreadcrumb ?? "UNCATEGORIZED")
                                            .font(AppFont.label(10, weight: .medium))
                                            .tracking(0.7)
                                            .foregroundStyle(Palette.inkSecondary)
                                            .lineLimit(1)
                                        if expense.recurringPaymentID != nil {
                                            Image(systemName: "repeat")
                                                .font(.system(size: 9, weight: .semibold))
                                                .foregroundStyle(Palette.inkMuted)
                                        }
                                        if expense.receiptImageData != nil {
                                            Image(systemName: "photo")
                                                .font(.system(size: 10))
                                                .foregroundStyle(Palette.inkMuted)
                                        }
                                    }
                                }

                                Spacer()

                                MoneyText(
                                    amount: expense.amount,
                                    currencyCode: expense.effectiveCurrencyCode(defaultCode: defaultCurrencyCode),
                                    size: 16,
                                    weight: .medium,
                                    color: isDeleting ? Color.red.opacity(0.85) : Palette.ink,
                                    fractionOpacity: 0.36
                                )
                            }
                            .padding(.vertical, 5)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(rowBackground(isDeleting: isDeleting, isMoving: isMoving, isRestored: isRestored))
                        .listRowSeparatorTint(Palette.hairline)
                        .listRowInsets(EdgeInsets(top: 7, leading: 22, bottom: 7, trailing: 22))
                        .opacity(isDeleting || isMoving ? 0.25 : 1.0)
                        .offset(x: isDeleting ? -34 : (isMoving ? 34 : 0))
                        .scaleEffect(isRestored ? 1.02 : (isDeleting ? 0.98 : 1.0))
                        .transition(.asymmetric(
                            insertion: .move(edge: .top).combined(with: .opacity),
                            removal: .opacity
                        ))
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                animateDelete(expense)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(Color(hex: 0xC44536))

                            Button {
                                movingExpense = expense
                            } label: {
                                Label("Move", systemImage: "folder")
                            }
                            .tint(Palette.slateDeep)
                        }
                    }
                } header: {
                    HStack {
                        Text(DateFormatHelper.daySectionTitle(section.dayStart))
                            .font(AppFont.label(10, weight: .semibold))
                            .tracking(1.0)
                            .foregroundStyle(Palette.inkSecondary)
                        Spacer()
                        Text(daySummary)
                            .font(AppFont.number(12, weight: .medium))
                            .foregroundStyle(Palette.inkSecondary)
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 6)
                    .background(Palette.canvas)
                    .listRowInsets(EdgeInsets())
                    .textCase(nil)
                }
            }

            Color.clear
                .frame(height: 76)
                .listRowBackground(Palette.canvas)
                .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Palette.canvas)
    }

    private func rowBackground(isDeleting: Bool, isMoving: Bool, isRestored: Bool) -> Color {
        if isDeleting {
            return Color(hex: 0xC44536).opacity(0.22)
        }
        if isMoving {
            return Palette.slateDeep.opacity(0.22)
        }
        if isRestored {
            return Palette.butter.opacity(0.45)
        }
        return Palette.canvas
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Spacer()
            HairlinePlusMark(size: 34, thickness: 1.2, color: Palette.ink.opacity(0.38))
            Text("NO EXPENSES YET")
                .font(AppFont.label(11, weight: .semibold))
                .tracking(1.1)
                .foregroundStyle(Palette.inkSecondary)
            Text("Tap + below to add one.")
                .font(AppFont.display(14))
                .foregroundStyle(Palette.inkMuted)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Animated Delete, Move, & Undo

    private func animateDelete(_ expense: Expense) {
        let id = expense.id
        let snapshot = DeletedExpenseSnapshot(
            title: expense.title,
            amount: expense.amount,
            date: expense.date,
            category: expense.category,
            createdAt: expense.createdAt,
            receiptImageData: expense.receiptImageData
        )

        withAnimation(.easeInOut(duration: 0.24)) {
            deletingID = id
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeOut(duration: 0.24)) {
                modelContext.delete(expense)
                try? modelContext.save()
                deletingID = nil
            }
            showUndoToast(for: snapshot, deletedRemoteID: id)
        }
    }

    private func animateMove(_ expense: Expense, to destination: ExpenseCategory) {
        let id = expense.id
        withAnimation(.easeInOut(duration: 0.22)) {
            movingID = id
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(240))
            withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                expense.category = destination
                try? modelContext.save()
                movingID = nil
            }
            hapticCounter += 1
        }
    }

    private func showUndoToast(for snapshot: DeletedExpenseSnapshot, deletedRemoteID: UUID) {
        undoDismissTask?.cancel()
        withAnimation(.easeOut(duration: 0.22)) {
            undoSnapshot = snapshot
        }

        undoDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled {
                // Permanently remove from Supabase once the 5-second undo window passes
                await SyncService.deleteRemote(table: "expenses", id: deletedRemoteID)
                withAnimation(.easeIn(duration: 0.22)) {
                    undoSnapshot = nil
                }
            }
        }
    }

    private func undoLastDelete() {
        guard let snapshot = undoSnapshot else { return }
        undoDismissTask?.cancel()

        let restored = Expense(
            title: snapshot.title,
            amount: snapshot.amount,
            date: snapshot.date,
            category: snapshot.category,
            createdAt: snapshot.createdAt,
            receiptImageData: snapshot.receiptImageData
        )
        let restoredUUID = restored.id

        withAnimation(.easeOut(duration: 0.18)) {
            undoSnapshot = nil
        }

        withAnimation(.spring(response: 0.44, dampingFraction: 0.78)) {
            modelContext.insert(restored)
            try? modelContext.save()
            restoredID = restoredUUID
        }
        hapticCounter += 1

        // Gently fade the warm highlight back to canvas
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(750))
            withAnimation(.easeOut(duration: 0.55)) {
                if restoredID == restoredUUID {
                    restoredID = nil
                }
            }
        }
    }
}
