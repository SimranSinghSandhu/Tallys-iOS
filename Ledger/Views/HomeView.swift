import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query(sort: \Expense.date, order: .reverse) private var allExpenses: [Expense]
    @Query(sort: \ExpenseCategory.sortOrder) private var categories: [ExpenseCategory]
    @Query private var recurringPayments: [RecurringPayment]

    @AppStorage("currencyCode") private var currencyCode: String = MoneyFormat.defaultCurrencyCode()
    @AppStorage(ProfileKeys.fullName) private var fullName: String = ""
    @AppStorage(ProfileKeys.email) private var email: String = ""

    /// Active pane shown side-by-side on regular-width screens (iPad, unfolded Duo/foldable, M1 Mac).
    private enum SplitPaneContent: Equatable {
        case allHistory
        case category(UUID)
        case settings(SettingsDestination)
    }

    // Compact (iPhone) navigation state
    @State private var showingAllHistory = false
    @State private var selectedCategory: ExpenseCategory?
    @State private var selectedSettingsDestination: SettingsDestination?

    // Wide-screen (iPad / Duo / M1 Mac) right-pane state
    @State private var widePane: SplitPaneContent = .allHistory

    // Shared UI state
    @State private var showingAddExpense = false
    @State private var showingAddCategory = false
    @State private var showingDrawer = false
    @State private var drawerDragOffset: CGFloat = 0
    @State private var pendingDeleteCategory: ExpenseCategory?
    @State private var hapticCounter = 0

    private var isWideLayout: Bool {
        horizontalSizeClass == .regular
    }

    private var topLevelCategories: [ExpenseCategory] {
        categories.filter(\.isTopLevel)
    }

    private var currentMonthExpenses: [Expense] {
        let calendar = Calendar.current
        let now = Date()
        return allExpenses.filter { calendar.isDate($0.date, equalTo: now, toGranularity: .month) }
    }

    private var todayExpenses: [Expense] {
        let calendar = Calendar.current
        return allExpenses.filter { calendar.isDateInToday($0.date) }
    }

    private var monthTotalsByCurrency: [(code: String, total: Double)] {
        MoneyFormat.groupedTotals(for: currentMonthExpenses, defaultCurrency: currencyCode)
    }

    private var todayTotalsByCurrency: [(code: String, total: Double)] {
        MoneyFormat.groupedTotals(for: todayExpenses, defaultCurrency: currencyCode)
    }

    private var primaryMonthTotal: Double {
        monthTotalsByCurrency.first { $0.code == currencyCode }?.total ?? 0
    }

    private var extraMonthTotals: [(code: String, total: Double)] {
        monthTotalsByCurrency.filter { $0.code != currencyCode && $0.total > 0 }
    }

    private var primaryTodayTotal: Double {
        todayTotalsByCurrency.first { $0.code == currencyCode }?.total ?? 0
    }

    private var extraTodayTotals: [(code: String, total: Double)] {
        todayTotalsByCurrency.filter { $0.code != currencyCode && $0.total > 0 }
    }

    private func categoryMonthExpenses(for category: ExpenseCategory) -> [Expense] {
        let ids = category.selfAndSubcategoryIDs
        return currentMonthExpenses.filter {
            guard let id = $0.category?.id else { return false }
            return ids.contains(id)
        }
    }

    private func categoryTotalSummary(for category: ExpenseCategory) -> (primaryCode: String, primaryAmount: Double, extrasCount: Int) {
        let catCurrency = category.effectiveCurrencyCode(defaultCode: currencyCode)
        let expenses = categoryMonthExpenses(for: category)
        let grouped = MoneyFormat.groupedTotals(for: expenses, defaultCurrency: catCurrency)
        let primary = grouped.first { $0.code == catCurrency }?.total ?? 0
        let extras = grouped.filter { $0.code != catCurrency && $0.total > 0 }.count
        return (catCurrency, primary, extras)
    }

    var body: some View {
        GeometryReader { geo in
            let drawerWidth = min(geo.size.width * 0.78, 320)

            ZStack(alignment: .trailing) {
                if isWideLayout && geo.size.width >= 680 {
                    wideTwoPaneLayout(totalWidth: geo.size.width)
                        .disabled(showingDrawer)
                } else {
                    compactNavigationLayout
                        .disabled(showingDrawer)
                }

                // Dimmed backdrop when drawer is open
                if showingDrawer {
                    Color.black.opacity(0.32)
                        .ignoresSafeArea()
                        .transition(.opacity)
                        .onTapGesture {
                            closeDrawer()
                        }
                }

                // Side-drawer settings menu (~78% width, max 320pt)
                if showingDrawer {
                    SettingsDrawer(
                        currencyCode: currencyCode,
                        topLevelCategoryCount: topLevelCategories.count,
                        activeRecurringCount: recurringPayments.filter { $0.isActive && !$0.isEnded }.count,
                        onClose: closeDrawer,
                        onSelect: { destination in
                            closeDrawer()
                            if isWideLayout && geo.size.width >= 680 {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    widePane = .settings(destination)
                                }
                            } else {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                                    selectedSettingsDestination = destination
                                }
                            }
                        }
                    )
                    .frame(width: drawerWidth)
                    .shadow(color: Color.black.opacity(0.22), radius: 18, x: -6, y: 0)
                    .offset(x: max(0, drawerDragOffset))
                    .transition(.move(edge: .trailing))
                    .gesture(
                        DragGesture(minimumDistance: 12)
                            .onChanged { value in
                                if value.translation.width > 0 {
                                    drawerDragOffset = value.translation.width
                                }
                            }
                            .onEnded { value in
                                if value.translation.width > drawerWidth * 0.28 || value.predictedEndTranslation.width > drawerWidth * 0.5 {
                                    closeDrawer()
                                } else {
                                    withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
                                        drawerDragOffset = 0
                                    }
                                }
                            }
                    )
                    .zIndex(3)
                }
            }
        }
        .onAppear {
            RecurringPaymentEngine.processDuePayments(in: modelContext, defaultCurrencyCode: currencyCode)
            syncIfAuthenticated()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                RecurringPaymentEngine.processDuePayments(in: modelContext, defaultCurrencyCode: currencyCode)
                syncIfAuthenticated()
            }
        }
        .sheet(isPresented: $showingAddExpense) {
            AddExpenseSheet(
                categories: categories,
                defaultCurrencyCode: currencyCode,
                preselectedCategory: currentActiveAddCategory,
                expenseToEdit: nil
            )
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingAddCategory) {
            AddCategorySheet(
                categories: categories,
                defaultCurrencyCode: currencyCode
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
                    let deletedID = cat.id
                    cat.deleteWithContents(in: modelContext)
                    if widePane == .category(deletedID) {
                        widePane = .allHistory
                    }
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
                    Text(
                        entryCount == 1
                        ? "1 entry inside \"\(cat.name)\" will also be deleted. This cannot be undone."
                        : "All \(entryCount) entries inside \"\(cat.name)\" will also be deleted. This cannot be undone."
                    )
                } else if subCount > 0 {
                    Text("\(subCount) subcategories inside \"\(cat.name)\" will also be deleted.")
                }
            }
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: hapticCounter)
    }

    private var currentActiveAddCategory: ExpenseCategory? {
        if isWideLayout, case .category(let id) = widePane {
            return categories.first { $0.id == id }
        }
        return nil
    }

    // MARK: - Compact Layout (iPhone / Folded Duo / Narrow Split View)

    private var compactNavigationLayout: some View {
        NavigationStack {
            homeList(inWideSplit: false)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(isPresented: $showingAllHistory) {
                    CategoryDetailView(
                        rootCategory: nil,
                        defaultCurrencyCode: currencyCode
                    )
                }
                .navigationDestination(item: $selectedCategory) { category in
                    CategoryDetailView(
                        rootCategory: category,
                        defaultCurrencyCode: currencyCode
                    )
                }
                .navigationDestination(item: $selectedSettingsDestination) { destination in
                    switch destination {
                    case .profile:
                        ProfileSettingsView()
                    case .categories:
                        CategoriesSettingsView(defaultCurrencyCode: currencyCode)
                    case .currency:
                        CurrencyPickerView(
                            title: "Default Currency",
                            selectedCode: currencyCode,
                            allowsInheritDefault: false,
                            defaultCode: currencyCode
                        ) { chosen in
                            currencyCode = chosen
                        }
                    case .recurring:
                        RecurringPaymentsView(defaultCurrencyCode: currencyCode)
                    }
                }
        }
        .tint(Palette.ink)
    }

    // MARK: - Wide Two-Pane Layout (iPad / Unfolded Foldable & Duo / M1 Mac)

    private func wideTwoPaneLayout(totalWidth: CGFloat) -> some View {
        let sidebarWidth = min(max(totalWidth * 0.37, 330), 420)

        return HStack(spacing: 0) {
            homeList(inWideSplit: true)
                .frame(width: sidebarWidth)

            Rectangle()
                .fill(Palette.hairline)
                .frame(width: 1)
                .ignoresSafeArea()

            // Right detail pane switches cleanly with zero wasted screen space
            rightDetailPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.canvas.ignoresSafeArea())
        }
        .background(Palette.canvas.ignoresSafeArea())
    }

    @ViewBuilder
    private var rightDetailPane: some View {
        switch widePane {
        case .allHistory:
            CategoryDetailView(
                rootCategory: nil,
                defaultCurrencyCode: currencyCode,
                showsBackButton: false
            )
            .id("all-history")

        case .category(let id):
            if let cat = categories.first(where: { $0.id == id }) {
                CategoryDetailView(
                    rootCategory: cat,
                    defaultCurrencyCode: currencyCode,
                    showsBackButton: false
                )
                .id(cat.id)
            } else {
                CategoryDetailView(
                    rootCategory: nil,
                    defaultCurrencyCode: currencyCode,
                    showsBackButton: false
                )
                .id("fallback-all")
            }

        case .settings(let destination):
            switch destination {
            case .profile:
                ProfileSettingsView(showsBackButton: false)
                    .id("settings-profile")
            case .categories:
                CategoriesSettingsView(
                    defaultCurrencyCode: currencyCode,
                    showsBackButton: false
                )
                .id("settings-categories")
            case .currency:
                CurrencyPickerView(
                    title: "Default Currency",
                    selectedCode: currencyCode,
                    allowsInheritDefault: false,
                    defaultCode: currencyCode,
                    isModal: false,
                    showsBackButton: false
                ) { chosen in
                    currencyCode = chosen
                }
                .id("settings-currency")
            case .recurring:
                RecurringPaymentsView(
                    defaultCurrencyCode: currencyCode,
                    showsBackButton: false
                )
                .id("settings-recurring")
            }
        }
    }

    // MARK: - Shared Home List

    private func homeList(inWideSplit: Bool) -> some View {
        List {
            heroSection(inWideSplit: inWideSplit)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Palette.canvas)

            todaySummaryBand(inWideSplit: inWideSplit)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Palette.terracotta)

            quickAddButterBand
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Palette.butter)

            if topLevelCategories.isEmpty {
                emptyCategoriesBand
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Palette.canvas)
            } else {
                ForEach(topLevelCategories) { category in
                    categoryBandRow(category, inWideSplit: inWideSplit)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(category.color)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                requestDeleteCategory(category)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(Color(hex: 0xC44536))
                        }
                }
                .onMove(perform: moveCategories)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.hidden)
        .background(Palette.canvas.ignoresSafeArea())
    }

    // MARK: - Drawer Open / Close

    private func openDrawer() {
        hapticCounter += 1
        drawerDragOffset = 0
        withAnimation(.spring(response: 0.36, dampingFraction: 0.88)) {
            showingDrawer = true
        }
    }

    private func closeDrawer() {
        withAnimation(.easeInOut(duration: 0.24)) {
            showingDrawer = false
            drawerDragOffset = 0
        }
    }

    // MARK: - Top Hero Section (Monthly Spending)

    private func heroSection(inWideSplit: Bool) -> some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack {
                Text("TALLYS")
                    .font(AppFont.label(12, weight: .semibold))
                    .tracking(2.2)
                    .foregroundStyle(Palette.ink)

                Spacer()

                Button {
                    openDrawer()
                } label: {
                    DotGridIcon(color: Palette.ink)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open settings menu")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("\(DateFormatHelper.currentMonthTitle()) SPENDING")
                    .font(AppFont.label(11, weight: .medium))
                    .tracking(1.1)
                    .foregroundStyle(Palette.inkSecondary)

                MoneyText(
                    amount: primaryMonthTotal,
                    currencyCode: currencyCode,
                    size: inWideSplit ? 46 : 54,
                    weight: .medium,
                    color: Palette.ink,
                    fractionOpacity: 0.34
                )

                if !extraMonthTotals.isEmpty {
                    let extrasLine = extraMonthTotals
                        .map { MoneyFormat.compact($0.total, currencyCode: $0.code) }
                        .joined(separator: "  ·  ")
                    Text("+ \(extrasLine)")
                        .font(AppFont.number(14, weight: .medium))
                        .foregroundStyle(Palette.inkSecondary)
                }
            }

            VStack(spacing: 10) {
                Rectangle()
                    .fill(Palette.hairline)
                    .frame(height: 1)

                HStack {
                    Text(
                        currentMonthExpenses.count == 1
                        ? "1 ENTRY THIS MONTH"
                        : "\(currentMonthExpenses.count) ENTRIES THIS MONTH"
                    )
                    .font(AppFont.label(10, weight: .medium))
                    .tracking(1.0)
                    .foregroundStyle(Palette.inkSecondary)

                    Spacer()

                    Button {
                        hapticCounter += 1
                        if inWideSplit {
                            widePane = .allHistory
                        } else {
                            showingAllHistory = true
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("HISTORY")
                                .font(AppFont.label(10, weight: .semibold))
                                .tracking(1.0)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(Palette.ink)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 26)
        .background(Palette.canvas)
    }

    // MARK: - Terracotta Today Summary Band

    private func todaySummaryBand(inWideSplit: Bool) -> some View {
        let isActive = inWideSplit && widePane == .allHistory

        return Button {
            hapticCounter += 1
            if inWideSplit {
                widePane = .allHistory
            } else {
                showingAllHistory = true
            }
        } label: {
            VStack(alignment: .leading, spacing: 26) {
                HStack(alignment: .top) {
                    Text("TODAY")
                        .font(AppFont.label(11, weight: .medium))
                        .tracking(1.1)
                        .foregroundStyle(Palette.lightInk.opacity(0.9))

                    Spacer()

                    CircleArrowBadge(color: Palette.lightInk, size: 38)
                }

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        MoneyText(
                            amount: primaryTodayTotal,
                            currencyCode: currencyCode,
                            size: inWideSplit ? 34 : 38,
                            weight: .medium,
                            color: Palette.lightInk,
                            fractionOpacity: 0.45
                        )

                        if !extraTodayTotals.isEmpty {
                            let extrasLine = extraTodayTotals
                                .map { MoneyFormat.compact($0.total, currencyCode: $0.code) }
                                .joined(separator: " · ")
                            Text("+ \(extrasLine)")
                                .font(AppFont.number(12, weight: .medium))
                                .foregroundStyle(Palette.lightInk.opacity(0.85))
                        }

                        Text(
                            todayExpenses.count == 1
                            ? "1 ENTRY"
                            : "\(todayExpenses.count) ENTRIES"
                        )
                        .font(AppFont.label(10, weight: .medium))
                        .tracking(1.0)
                        .foregroundStyle(Palette.lightInkMuted)
                    }

                    Spacer()

                    MiniTickStripe(
                        count: inWideSplit ? 10 : 14,
                        color: Palette.lightInk.opacity(0.42),
                        height: 36
                    )
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 26)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.terracotta)
            .overlay(alignment: .leading) {
                if isActive {
                    Rectangle()
                        .fill(Palette.lightInk)
                        .frame(width: 4)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Spent today: \(MoneyFormat.compact(primaryTodayTotal, currencyCode: currencyCode)). Tap to view all expenses.")
    }

    // MARK: - Butter-Yellow Quick Add Band

    private var quickAddButterBand: some View {
        Button {
            hapticCounter += 1
            showingAddExpense = true
        } label: {
            VStack(spacing: 22) {
                HStack {
                    Text("ADD EXPENSE")
                        .font(AppFont.label(11, weight: .medium))
                        .tracking(1.1)
                        .foregroundStyle(Palette.ink.opacity(0.82))
                    Spacer()
                    Text("QUICK ENTRY")
                        .font(AppFont.label(10, weight: .medium))
                        .tracking(1.0)
                        .foregroundStyle(Palette.ink.opacity(0.55))
                }

                HairlinePlusMark(size: 48, thickness: 1.5, color: Palette.ink)
                    .padding(.vertical, 8)

                HStack {
                    Text("NAME · AMOUNT · TAP CATEGORY")
                        .font(AppFont.label(10, weight: .medium))
                        .tracking(0.9)
                        .foregroundStyle(Palette.ink.opacity(0.52))
                    Spacer()
                    Text("NOW")
                        .font(AppFont.label(10, weight: .semibold))
                        .tracking(1.0)
                        .foregroundStyle(Palette.ink.opacity(0.82))
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 26)
            .frame(maxWidth: .infinity)
            .background(Palette.butter)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add new expense")
    }

    // MARK: - Taller Category Band Row

    private func categoryBandRow(_ category: ExpenseCategory, inWideSplit: Bool) -> some View {
        let summary = categoryTotalSummary(for: category)
        let inkColor = category.prefersLightInk ? Palette.lightInk : Palette.ink
        let subCount = category.subcategories.count
        let entryCount = category.totalRecursiveExpenseCount
        let hasCustomCurrency = category.currencyCode != nil && category.currencyCode != currencyCode
        let isActive = inWideSplit && widePane == .category(category.id)

        return Button {
            hapticCounter += 1
            if inWideSplit {
                widePane = .category(category.id)
            } else {
                selectedCategory = category
            }
        } label: {
            VStack(spacing: 22) {
                HStack(alignment: .top) {
                    HStack(spacing: 8) {
                        Image(systemName: category.iconName)
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(inkColor.opacity(0.8))

                        Text(category.uppercaseName)
                            .font(AppFont.label(12, weight: .semibold))
                            .tracking(1.2)
                            .foregroundStyle(inkColor)
                    }

                    Spacer()

                    CircleArrowBadge(color: inkColor, size: 32)
                }

                HStack(alignment: .lastTextBaseline) {
                    HStack(spacing: 8) {
                        if hasCustomCurrency, let code = category.currencyCode {
                            Text(code)
                                .font(AppFont.label(9, weight: .semibold))
                                .tracking(0.8)
                                .foregroundStyle(inkColor.opacity(0.86))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .overlay(
                                    Rectangle()
                                        .strokeBorder(inkColor.opacity(0.32), lineWidth: 0.75)
                                )
                        }

                        if subCount > 0 {
                            Text(subCount == 1 ? "1 SUB" : "\(subCount) SUBS")
                                .font(AppFont.label(10, weight: .medium))
                                .tracking(0.8)
                                .foregroundStyle(inkColor.opacity(0.66))
                        }

                        if entryCount > 0 {
                            Text(entryCount == 1 ? "1 ENTRY" : "\(entryCount) ENTRIES")
                                .font(AppFont.label(10, weight: .medium))
                                .tracking(0.8)
                                .foregroundStyle(inkColor.opacity(0.66))
                        }
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        MoneyText(
                            amount: summary.primaryAmount,
                            currencyCode: summary.primaryCode,
                            size: 24,
                            weight: .medium,
                            color: inkColor,
                            fractionOpacity: 0.44
                        )
                        if summary.extrasCount > 0 {
                            Text("+\(summary.extrasCount) MORE")
                                .font(AppFont.label(9, weight: .medium))
                                .tracking(0.6)
                                .foregroundStyle(inkColor.opacity(0.62))
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 22)
            .frame(maxWidth: .infinity, minHeight: 114, alignment: .center)
            .background(category.color)
            .overlay(alignment: .leading) {
                if isActive {
                    Rectangle()
                        .fill(Palette.butter)
                        .frame(width: 4)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Empty Categories Prompt (when user has no categories yet)

    private var emptyCategoriesBand: some View {
        Button {
            hapticCounter += 1
            showingAddCategory = true
        } label: {
            VStack(spacing: 12) {
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(Palette.inkSecondary)

                Text("NO CATEGORIES YET")
                    .font(AppFont.label(11, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(Palette.inkSecondary)

                Text("Tap here to create your first category")
                    .font(AppFont.display(13))
                    .foregroundStyle(Palette.inkMuted)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 38)
            .frame(maxWidth: .infinity)
            .background(Palette.canvas)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Create your first category")
    }

    // MARK: - Actions

    private func moveCategories(from source: IndexSet, to destination: Int) {
        var reordered = topLevelCategories
        reordered.move(fromOffsets: source, toOffset: destination)
        for (index, category) in reordered.enumerated() {
            category.sortOrder = index
        }
        try? modelContext.save()
        hapticCounter += 1
    }

    private func requestDeleteCategory(_ category: ExpenseCategory) {
        if category.totalRecursiveExpenseCount == 0 && category.subcategories.isEmpty {
            let id = category.id
            category.deleteWithContents(in: modelContext)
            if widePane == .category(id) {
                widePane = .allHistory
            }
            Task { await SyncService.deleteRemote(table: "categories", id: id) }
        } else {
            pendingDeleteCategory = category
        }
    }

    private func syncIfAuthenticated() {
        guard SupabaseClient.shared.isAuthenticated else { return }
        Task {
            _ = try? await SyncService.syncAll(
                context: modelContext,
                defaultCurrencyCode: currencyCode,
                fullName: fullName,
                email: email
            )
        }
    }
}

#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: Expense.self, ExpenseCategory.self, RecurringPayment.self, configurations: config)
    let ctx = container.mainContext
    let food = ExpenseCategory(name: "Food", colorHex: "4B5248", iconName: "fork.knife", sortOrder: 0)
    let bills = ExpenseCategory(name: "Bills", colorHex: "54624C", iconName: "doc.text", sortOrder: 1)
    ctx.insert(food)
    ctx.insert(bills)
    SampleData.insertSampleExpenses(into: ctx, categories: [food, bills])

    return HomeView()
        .modelContainer(container)
}
