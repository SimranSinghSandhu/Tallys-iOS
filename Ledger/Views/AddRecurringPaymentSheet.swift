import SwiftUI
import SwiftData

struct AddRecurringPaymentSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let categories: [ExpenseCategory]
    let defaultCurrencyCode: String
    let paymentToEdit: RecurringPayment?

    @State private var amountText: String = ""
    @State private var titleText: String = ""
    @State private var startDate: Date = Date()
    @State private var endDate: Date = Calendar.current.date(byAdding: .year, value: 1, to: Date()) ?? Date()
    @State private var isActive: Bool = true
    @State private var activeDatePicker: PickerTarget?
    @State private var selectedParent: ExpenseCategory?
    @State private var selectedSubcategory: ExpenseCategory?
    @State private var showingNewCategorySheet = false
    @State private var savePulse = 0
    @State private var tapPulse = 0

    @FocusState private var focusedField: Field?

    private enum Field {
        case amount, title
    }

    private enum PickerTarget {
        case start, end
    }

    private var isEditing: Bool {
        paymentToEdit != nil
    }

    private var topLevelCategories: [ExpenseCategory] {
        categories.filter(\.isTopLevel)
    }

    private var activeCategory: ExpenseCategory? {
        selectedSubcategory ?? selectedParent
    }

    private var activeCurrencyCode: String {
        activeCategory?.effectiveCurrencyCode(defaultCode: defaultCurrencyCode) ?? defaultCurrencyCode
    }

    private var parsedAmount: Double {
        let normalized = amountText
            .replacingOccurrences(of: ",", with: ".")
            .filter { $0.isNumber || $0 == "." }
        return Double(normalized) ?? 0
    }

    private var canSave: Bool {
        parsedAmount > 0
    }

    private var previewScheduleSummary: String {
        let temp = RecurringPayment(
            title: titleText,
            amount: parsedAmount,
            startDate: startDate,
            endDate: endDate
        )
        let count = temp.totalScheduledPayments
        let suffix = count == 1 ? "1 payment" : "\(count) payments"
        return "Adds on the \(temp.ordinalBillingDay) of every month · \(suffix)"
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    sheetHeader
                    amountAndTitleBlock
                    dateRow(
                        label: "START DATE",
                        date: startDate,
                        target: .start,
                        binding: $startDate,
                        minDate: nil
                    )
                    dateRow(
                        label: "END DATE",
                        date: endDate,
                        target: .end,
                        binding: $endDate,
                        minDate: startDate
                    )
                    scheduleSummaryStrip
                    if isEditing {
                        activeToggleRow
                    }
                    categoryPickerBlock
                }
            }
            .scrollDismissesKeyboard(.interactively)

            bottomSaveBar
        }
        .background(Palette.canvas.ignoresSafeArea())
        .onAppear(perform: configureInitialState)
        .onChange(of: startDate) { _, newStart in
            if endDate < newStart {
                endDate = newStart
            }
        }
        .sheet(isPresented: $showingNewCategorySheet) {
            AddCategorySheet(
                categories: categories,
                defaultCurrencyCode: defaultCurrencyCode
            ) { created in
                assignInitialCategory(created)
                tapPulse += 1
            }
            .presentationDragIndicator(.visible)
        }
        .sensoryFeedback(.selection, trigger: tapPulse)
        .sensoryFeedback(.success, trigger: savePulse)
    }

    // MARK: - Modal Header (X only, no back button)

    private var sheetHeader: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button {
                    dismiss()
                } label: {
                    NativeCloseIcon(tint: Palette.ink)
                }
                .accessibilityLabel("Close")

                Spacer()

                if isEditing {
                    Button {
                        deletePayment()
                    } label: {
                        Text("DELETE")
                            .font(AppFont.label(11, weight: .semibold))
                            .tracking(1.0)
                            .foregroundStyle(Color(hex: 0xB84235))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                Text(isEditing ? "Update" : "Add recurring")
                    .font(.system(size: 28, weight: .regular))
                    .foregroundStyle(Palette.ink.opacity(0.42))
                Text("Loan or Bill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(Palette.ink)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 18)
    }

    // MARK: - Butter Amount + Name Block

    private var amountAndTitleBlock: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("AMOUNT")
                        .font(AppFont.label(10, weight: .medium))
                        .tracking(1.1)
                        .foregroundStyle(Palette.ink.opacity(0.6))
                    Spacer()
                    if activeCurrencyCode != defaultCurrencyCode {
                        Text(activeCurrencyCode)
                            .font(AppFont.label(10, weight: .semibold))
                            .tracking(0.9)
                            .foregroundStyle(Palette.ink)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .overlay(
                                Rectangle()
                                    .strokeBorder(Palette.ink.opacity(0.35), lineWidth: 0.75)
                            )
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(MoneyFormat.symbol(for: activeCurrencyCode))
                        .font(.system(size: 40, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.ink.opacity(parsedAmount > 0 ? 1.0 : 0.35))

                    TextField("0", text: $amountText)
                        .font(.system(size: 46, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(Palette.ink)
                        .keyboardType(MoneyFormat.isZeroDecimal(activeCurrencyCode) ? .numberPad : .decimalPad)
                        .focused($focusedField, equals: .amount)
                        .onChange(of: amountText) { _, newValue in
                            let filtered = sanitizeAmountInput(newValue)
                            if filtered != newValue {
                                amountText = filtered
                            }
                        }
                }
            }

            Rectangle()
                .fill(Palette.ink.opacity(0.18))
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 6) {
                Text("NAME")
                    .font(AppFont.label(10, weight: .medium))
                    .tracking(1.1)
                    .foregroundStyle(Palette.ink.opacity(0.6))

                TextField("e.g. Car Loan EMI, Rent, Netflix", text: $titleText)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Palette.ink)
                    .focused($focusedField, equals: .title)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.done)
                    .onSubmit {
                        focusedField = nil
                    }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.butter)
    }

    // MARK: - Start & End Date Rows (with Year!)

    private func dateRow(
        label: String,
        date: Date,
        target: PickerTarget,
        binding: Binding<Date>,
        minDate: Date?
    ) -> some View {
        let isOpen = activeDatePicker == target
        return VStack(spacing: 0) {
            Button {
                focusedField = nil
                tapPulse += 1
                withAnimation(.easeInOut(duration: 0.22)) {
                    activeDatePicker = isOpen ? nil : target
                }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(label)
                            .font(AppFont.label(10, weight: .medium))
                            .tracking(1.1)
                            .foregroundStyle(Palette.inkSecondary)

                        Text(date.formatted(.dateTime.day().month(.abbreviated).year()))
                            .font(AppFont.display(16, weight: .medium))
                            .foregroundStyle(Palette.ink)
                    }

                    Spacer()

                    HStack(spacing: 6) {
                        Text(isOpen ? "DONE" : "CHANGE")
                            .font(AppFont.label(10, weight: .semibold))
                            .tracking(1.0)
                        Image(systemName: isOpen ? "chevron.up" : "calendar")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(Palette.ink)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 15)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isOpen {
                Group {
                    if let minDate {
                        DatePicker(label, selection: binding, in: minDate..., displayedComponents: .date)
                    } else {
                        DatePicker(label, selection: binding, displayedComponents: .date)
                    }
                }
                .datePickerStyle(.graphical)
                .tint(Palette.ink)
                .padding(.horizontal, 18)
                .padding(.bottom, 14)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Rectangle().fill(Palette.hairline).frame(height: 0.75)
        }
    }

    private var scheduleSummaryStrip: some View {
        HStack(spacing: 8) {
            Image(systemName: "repeat")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.inkSecondary)
            Text(previewScheduleSummary)
                .font(AppFont.display(12, weight: .medium))
                .foregroundStyle(Palette.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
        .background(Palette.canvasSubtle.opacity(0.45))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Palette.hairline).frame(height: 0.75)
        }
    }

    private var activeToggleRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("STATUS")
                    .font(AppFont.label(10, weight: .medium))
                    .tracking(1.1)
                    .foregroundStyle(Palette.inkSecondary)
                Text(isActive ? "Active · auto-adds when due" : "Paused · won't add new entries")
                    .font(AppFont.display(13))
                    .foregroundStyle(Palette.inkMuted)
            }
            Spacer()
            Toggle("", isOn: $isActive)
                .labelsHidden()
                .tint(Palette.slateDeep)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Palette.hairline).frame(height: 0.75)
        }
    }

    // MARK: - Category Grid

    private var categoryPickerBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("CATEGORY")
                    .font(AppFont.label(10, weight: .medium))
                    .tracking(1.1)
                    .foregroundStyle(Palette.inkSecondary)
                Spacer()
                if let activeCategory {
                    Text(activeCategory.displayBreadcrumb)
                        .font(AppFont.label(10, weight: .semibold))
                        .tracking(1.0)
                        .foregroundStyle(Palette.ink)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)

            let columns = [
                GridItem(.flexible(), spacing: 2),
                GridItem(.flexible(), spacing: 2),
            ]

            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(topLevelCategories) { category in
                    let isSelected = selectedParent?.id == category.id
                    let bg = isSelected ? Palette.ink : category.color
                    let fg = isSelected ? Palette.butter : (category.prefersLightInk ? Palette.lightInk : Palette.ink)

                    Button {
                        focusedField = nil
                        tapPulse += 1
                        withAnimation(.easeOut(duration: 0.14)) {
                            if selectedParent?.id != category.id {
                                selectedParent = category
                                selectedSubcategory = nil
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: category.iconName)
                                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(fg)
                                .frame(width: 18)

                            Text(category.uppercaseName)
                                .font(AppFont.label(12, weight: isSelected ? .semibold : .medium))
                                .tracking(1.0)
                                .foregroundStyle(fg)
                                .lineLimit(1)

                            Spacer()

                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Palette.butter)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 19)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(bg)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    focusedField = nil
                    showingNewCategorySheet = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Palette.ink)
                            .frame(width: 18)
                        Text("NEW CATEGORY")
                            .font(AppFont.label(11, weight: .semibold))
                            .tracking(0.9)
                            .foregroundStyle(Palette.ink)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 19)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.canvasSubtle.opacity(0.55))
                    .overlay(
                        Rectangle()
                            .strokeBorder(Palette.hairline, style: StrokeStyle(lineWidth: 0.9, dash: [4, 3]))
                    )
                }
                .buttonStyle(.plain)
            }

            if let parent = selectedParent {
                let subs = parent.subcategoriesByUsage
                if !subs.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("SUBCATEGORY (OPTIONAL)")
                            .font(AppFont.label(9, weight: .medium))
                            .tracking(1.0)
                            .foregroundStyle(Palette.inkSecondary)
                            .padding(.horizontal, 22)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                subChip(label: "GENERAL", icon: parent.iconName, isSelected: selectedSubcategory == nil) {
                                    selectedSubcategory = nil
                                }
                                ForEach(subs) { sub in
                                    subChip(label: sub.uppercaseName, icon: sub.iconName, isSelected: selectedSubcategory?.id == sub.id) {
                                        selectedSubcategory = sub
                                    }
                                }
                            }
                            .padding(.horizontal, 22)
                        }
                    }
                    .padding(.top, 6)
                }
            }
        }
        .padding(.bottom, 16)
    }

    private func subChip(label: String, icon: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                Text(label)
                    .font(AppFont.label(10, weight: isSelected ? .semibold : .medium))
                    .tracking(0.9)
            }
            .foregroundStyle(isSelected ? Palette.butter : Palette.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(isSelected ? Palette.ink : Color.clear)
            .overlay(
                Rectangle()
                    .strokeBorder(isSelected ? Palette.ink : Palette.hairline, lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom Save Bar

    private var bottomSaveBar: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Palette.hairline).frame(height: 0.75)

            Button {
                savePayment()
            } label: {
                HStack {
                    Text(isEditing ? "SAVE CHANGES" : "SAVE RECURRING")
                        .font(AppFont.label(13, weight: .semibold))
                        .tracking(1.3)
                    Spacer()
                    if parsedAmount > 0 {
                        Text(MoneyFormat.compact(parsedAmount, currencyCode: activeCurrencyCode))
                            .font(AppFont.number(17, weight: .semibold))
                    } else {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 14, weight: .medium))
                    }
                }
                .foregroundStyle(canSave ? Palette.butter : Palette.inkMuted)
                .padding(.horizontal, 22)
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background(canSave ? Palette.ink : Palette.canvasSubtle)
            }
            .disabled(!canSave)
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .background(Palette.canvas)
        }
    }

    // MARK: - Actions

    private func configureInitialState() {
        if let payment = paymentToEdit {
            if payment.amount.truncatingRemainder(dividingBy: 1) == 0 {
                amountText = String(Int(payment.amount))
            } else {
                amountText = String(format: "%.2f", payment.amount)
            }
            titleText = payment.title
            startDate = payment.startDate
            endDate = payment.endDate
            isActive = payment.isActive
            assignInitialCategory(payment.category)
        } else {
            let billsCat = topLevelCategories.first { $0.name.lowercased() == "bills" }
            assignInitialCategory(billsCat ?? topLevelCategories.first)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                focusedField = .amount
            }
        }
    }

    private func assignInitialCategory(_ category: ExpenseCategory?) {
        guard let category else {
            selectedParent = topLevelCategories.first
            selectedSubcategory = nil
            return
        }
        if let parent = category.parent {
            selectedParent = parent
            selectedSubcategory = category
        } else {
            selectedParent = category
            selectedSubcategory = nil
        }
    }

    private func sanitizeAmountInput(_ raw: String) -> String {
        var result = ""
        var hasDecimal = false
        var decimalsCount = 0
        let zeroDecimal = MoneyFormat.isZeroDecimal(activeCurrencyCode)

        for char in raw {
            if char.isNumber {
                if hasDecimal {
                    if decimalsCount < 2 {
                        result.append(char)
                        decimalsCount += 1
                    }
                } else if result.count < 11 {
                    result.append(char)
                }
            } else if (char == "." || char == ",") && !hasDecimal && !zeroDecimal {
                result.append(".")
                hasDecimal = true
            }
        }
        return result
    }

    private func savePayment() {
        guard parsedAmount > 0 else { return }
        let trimmedTitle = titleText.trimmingCharacters(in: .whitespacesAndNewlines)

        if let existing = paymentToEdit {
            existing.amount = parsedAmount
            existing.title = trimmedTitle
            existing.startDate = startDate
            existing.endDate = max(endDate, startDate)
            existing.isActive = isActive
            existing.category = activeCategory
        } else {
            let payment = RecurringPayment(
                title: trimmedTitle,
                amount: parsedAmount,
                startDate: startDate,
                endDate: max(endDate, startDate),
                isActive: true,
                category: activeCategory
            )
            modelContext.insert(payment)
        }

        try? modelContext.save()
        // Immediately generate any occurrences that are already due today!
        RecurringPaymentEngine.processDuePayments(in: modelContext, defaultCurrencyCode: defaultCurrencyCode)
        savePulse += 1

        if SupabaseClient.shared.isAuthenticated {
            let name = UserDefaults.standard.string(forKey: ProfileKeys.fullName) ?? ""
            let email = UserDefaults.standard.string(forKey: ProfileKeys.email) ?? ""
            let ctx = modelContext
            let cur = defaultCurrencyCode
            Task {
                _ = try? await SyncService.syncAll(
                    context: ctx,
                    defaultCurrencyCode: cur,
                    fullName: name,
                    email: email
                )
            }
        }
        dismiss()
    }

    private func deletePayment() {
        if let existing = paymentToEdit {
            let id = existing.id
            modelContext.delete(existing)
            try? modelContext.save()
            Task { await SyncService.deleteRemote(table: "recurring_payments", id: id) }
        }
        dismiss()
    }
}
