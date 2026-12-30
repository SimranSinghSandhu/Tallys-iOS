import SwiftUI
import SwiftData
import PhotosUI
import UIKit

struct AddExpenseSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let categories: [ExpenseCategory]
    let defaultCurrencyCode: String
    let preselectedCategory: ExpenseCategory?
    let expenseToEdit: Expense?

    @State private var amountText: String = ""
    @State private var titleText: String = ""
    @State private var selectedDate: Date = Date()
    @State private var isDateManuallyEdited: Bool = false
    @State private var showDatePicker: Bool = false
    @State private var selectedParent: ExpenseCategory?
    @State private var selectedSubcategory: ExpenseCategory?
    @State private var showInlineNewSub = false
    @State private var inlineSubName = ""
    @State private var showingNewCategorySheet = false

    // Subtle optional receipt photo attachment (camera + gallery)
    @State private var receiptImageData: Data?
    @State private var showingCamera = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showingReceiptPreview = false

    @State private var savePulse: Int = 0
    @State private var tapPulse: Int = 0

    @FocusState private var focusedField: Field?

    private enum Field {
        case amount
        case title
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

    private var isEditing: Bool {
        expenseToEdit != nil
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

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    sheetHeader
                    amountAndTitleBlock
                    dateAndPhotoRow
                    categoryPickerBlock
                }
            }
            .scrollDismissesKeyboard(.interactively)

            bottomSaveBar
        }
        .background(Palette.canvas.ignoresSafeArea())
        .onAppear(perform: configureInitialState)
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let rawData = try? await newItem.loadTransferable(type: Data.self) {
                    let compressed = ImageCompressor.compress(data: rawData) ?? rawData
                    await MainActor.run {
                        receiptImageData = compressed
                        selectedPhotoItem = nil
                        tapPulse += 1
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showingCamera) {
            ReceiptCameraView { data in
                receiptImageData = data
                tapPulse += 1
            }
        }
        .fullScreenCover(isPresented: $showingReceiptPreview) {
            if let receiptImageData, let uiImage = UIImage(data: receiptImageData) {
                ReceiptPreviewView(image: uiImage)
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
        .alert("New subcategory", isPresented: $showInlineNewSub) {
            TextField("e.g. Bills, Food", text: $inlineSubName)
            Button("Add") {
                addInlineSubcategory()
            }
            Button("Cancel", role: .cancel) {
                inlineSubName = ""
            }
        } message: {
            if let parent = selectedParent {
                Text("Inside \"\(parent.name)\"")
            }
        }
        .sensoryFeedback(.selection, trigger: tapPulse)
        .sensoryFeedback(.success, trigger: savePulse)
    }

    // MARK: - Minimal Modal Header (X only, no back button)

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
                        deleteExpense()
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
                Text(isEditing ? "Update your" : "Add your")
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(Palette.ink.opacity(0.42))
                Text("Expense")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(Palette.ink)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 18)
    }

    // MARK: - Butter-Yellow Amount + Name Block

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
                        .font(.system(size: 48, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(Palette.ink)
                        .keyboardType(MoneyFormat.isZeroDecimal(activeCurrencyCode) ? .numberPad : .decimalPad)
                        .focused($focusedField, equals: .amount)
                        .submitLabel(.next)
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

                TextField(
                    activeCategory.map { "e.g. \($0.name)" } ?? "What was it for?",
                    text: $titleText
                )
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

    // MARK: - Auto Date & Time + Quiet Camera / Gallery Buttons

    private var dateAndPhotoRow: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                Button {
                    focusedField = nil
                    tapPulse += 1
                    withAnimation(.easeInOut(duration: 0.22)) {
                        showDatePicker.toggle()
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("DATE & TIME")
                                .font(AppFont.label(10, weight: .medium))
                                .tracking(1.1)
                                .foregroundStyle(Palette.inkSecondary)

                            Text(isDateManuallyEdited ? "EDITED" : "AUTO")
                                .font(AppFont.label(9, weight: .semibold))
                                .tracking(0.8)
                                .foregroundStyle(isDateManuallyEdited ? Color(hex: 0xB84235) : Palette.inkSecondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .overlay(
                                    Rectangle()
                                        .strokeBorder(
                                            isDateManuallyEdited ? Color(hex: 0xB84235).opacity(0.45) : Palette.hairline,
                                            lineWidth: 0.75
                                        )
                                )
                        }

                        Text(DateFormatHelper.entrySummary(selectedDate))
                            .font(AppFont.display(15, weight: .medium))
                            .foregroundStyle(Palette.ink)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                // Quiet optional receipt controls: camera & gallery (no popup, understated!)
                HStack(spacing: 8) {
                    if let receiptImageData, let uiImage = UIImage(data: receiptImageData) {
                        ZStack(alignment: .topTrailing) {
                            Button {
                                focusedField = nil
                                showingReceiptPreview = true
                            } label: {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 38, height: 38)
                                    .clipped()
                                    .overlay(
                                        Rectangle()
                                            .strokeBorder(Palette.hairline, lineWidth: 0.75)
                                    )
                            }
                            .buttonStyle(.plain)

                            Button {
                                self.receiptImageData = nil
                                tapPulse += 1
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(Palette.lightInk)
                                    .frame(width: 15, height: 15)
                                    .background(Palette.ink)
                                    .clipShape(Circle())
                            }
                            .offset(x: 5, y: -5)
                            .accessibilityLabel("Remove photo")
                        }
                    }

                    Button {
                        focusedField = nil
                        showingCamera = true
                    } label: {
                        Image(systemName: "camera")
                            .font(.system(size: 15, weight: .regular))
                            .foregroundStyle(Palette.inkSecondary)
                            .frame(width: 36, height: 36)
                            .overlay(
                                Rectangle()
                                    .strokeBorder(Palette.hairline, lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Take receipt photo")

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Image(systemName: "photo")
                            .font(.system(size: 15, weight: .regular))
                            .foregroundStyle(Palette.inkSecondary)
                            .frame(width: 36, height: 36)
                            .overlay(
                                Rectangle()
                                    .strokeBorder(Palette.hairline, lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Choose photo from gallery")
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 15)

            if showDatePicker {
                VStack(alignment: .trailing, spacing: 10) {
                    DatePicker(
                        "Date and time",
                        selection: $selectedDate,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .datePickerStyle(.graphical)
                    .tint(Palette.ink)
                    .onChange(of: selectedDate) { _, _ in
                        isDateManuallyEdited = true
                    }

                    if isDateManuallyEdited {
                        Button {
                            selectedDate = Date()
                            isDateManuallyEdited = false
                            tapPulse += 1
                        } label: {
                            Text("RESET TO NOW")
                                .font(AppFont.label(10, weight: .semibold))
                                .tracking(1.0)
                                .foregroundStyle(Color(hex: 0xB84235))
                                .padding(.vertical, 4)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Rectangle()
                .fill(Palette.hairline)
                .frame(height: 0.75)
        }
        .background(Palette.canvas)
    }

    // MARK: - Tap-to-Select Category Grid (+ New Category inline!)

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
                } else {
                    Text("TAP TO PICK")
                        .font(AppFont.label(10, weight: .medium))
                        .tracking(1.0)
                        .foregroundStyle(Palette.inkMuted)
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

                            VStack(alignment: .leading, spacing: 1) {
                                Text(category.uppercaseName)
                                    .font(AppFont.label(12, weight: isSelected ? .semibold : .medium))
                                    .tracking(1.0)
                                    .foregroundStyle(fg)
                                    .lineLimit(1)

                                if let code = category.currencyCode, code != defaultCurrencyCode {
                                    Text(code)
                                        .font(AppFont.label(8, weight: .semibold))
                                        .tracking(0.8)
                                        .foregroundStyle(fg.opacity(0.72))
                                }
                            }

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
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }

                // Quick '+ NEW' category tile right inside Add Expense!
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
                            .lineLimit(1)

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
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            // Optional subcategory strip (sorted by most used!)
            if let parent = selectedParent {
                let subs = parent.subcategoriesByUsage
                VStack(alignment: .leading, spacing: 8) {
                    Text(subs.isEmpty ? "ORGANIZE INSIDE \(parent.uppercaseName)" : "SUBCATEGORY (OPTIONAL)")
                        .font(AppFont.label(9, weight: .medium))
                        .tracking(1.0)
                        .foregroundStyle(Palette.inkSecondary)
                        .padding(.horizontal, 22)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            if !subs.isEmpty {
                                subChip(
                                    label: "GENERAL",
                                    icon: parent.iconName,
                                    isSelected: selectedSubcategory == nil
                                ) {
                                    tapPulse += 1
                                    selectedSubcategory = nil
                                }

                                ForEach(subs) { sub in
                                    subChip(
                                        label: sub.uppercaseName,
                                        icon: sub.iconName,
                                        isSelected: selectedSubcategory?.id == sub.id
                                    ) {
                                        tapPulse += 1
                                        selectedSubcategory = sub
                                    }
                                }
                            }

                            Button {
                                inlineSubName = ""
                                showInlineNewSub = true
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 10, weight: .semibold))
                                    Text("SUB")
                                        .font(AppFont.label(10, weight: .semibold))
                                        .tracking(0.8)
                                }
                                .foregroundStyle(Palette.ink)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .overlay(
                                    Rectangle()
                                        .strokeBorder(Palette.hairline, style: StrokeStyle(lineWidth: 0.9, dash: [3, 2]))
                                )
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 22)
                    }
                }
                .padding(.top, 6)
                .transition(.opacity.combined(with: .move(edge: .top)))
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
            Rectangle()
                .fill(Palette.hairline)
                .frame(height: 0.75)

            Button {
                saveExpense()
            } label: {
                HStack {
                    Text(isEditing ? "SAVE CHANGES" : "SAVE EXPENSE")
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
        if let expense = expenseToEdit {
            if expense.amount.truncatingRemainder(dividingBy: 1) == 0 {
                amountText = String(Int(expense.amount))
            } else {
                amountText = String(format: "%.2f", expense.amount)
            }
            titleText = expense.title
            selectedDate = expense.date
            isDateManuallyEdited = true
            receiptImageData = expense.receiptImageData
            assignInitialCategory(expense.category)
        } else {
            selectedDate = Date()
            isDateManuallyEdited = false
            receiptImageData = nil
            assignInitialCategory(preselectedCategory ?? topLevelCategories.first)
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

    private func addInlineSubcategory() {
        let trimmed = inlineSubName.trimmingCharacters(in: .whitespacesAndNewlines)
        inlineSubName = ""
        guard !trimmed.isEmpty, let parent = selectedParent else { return }

        let nextOrder = (parent.subcategories.map(\.sortOrder).max() ?? -1) + 1
        let icon = SmartIconMatcher.iconName(for: trimmed, fallback: "circle.grid.2x2")
        let sub = ExpenseCategory(
            name: trimmed,
            colorHex: parent.colorHex,
            iconName: icon,
            sortOrder: nextOrder,
            isSystem: false,
            currencyCode: nil,
            parent: nil
        )
        modelContext.insert(sub)
        sub.parent = parent
        if !parent.subcategories.contains(where: { $0.id == sub.id }) {
            parent.subcategories.append(sub)
        }
        try? modelContext.save()
        selectedSubcategory = sub
        tapPulse += 1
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

    private func saveExpense() {
        guard parsedAmount > 0 else { return }
        let trimmedTitle = titleText.trimmingCharacters(in: .whitespacesAndNewlines)

        if let existing = expenseToEdit {
            existing.amount = parsedAmount
            existing.title = trimmedTitle
            existing.date = selectedDate
            existing.category = activeCategory
            existing.receiptImageData = receiptImageData
        } else {
            let entry = Expense(
                title: trimmedTitle,
                amount: parsedAmount,
                date: selectedDate,
                category: activeCategory,
                receiptImageData: receiptImageData
            )
            modelContext.insert(entry)
        }

        try? modelContext.save()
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

    private func deleteExpense() {
        if let existing = expenseToEdit {
            modelContext.delete(existing)
            try? modelContext.save()
        }
        dismiss()
    }
}

private struct ReceiptPreviewView: View {
    @Environment(\.dismiss) private var dismiss
    let image: UIImage

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Color.black.opacity(0.55))
                    .clipShape(Circle())
            }
            .padding(20)
            .accessibilityLabel("Close preview")
        }
    }
}

#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: Expense.self, ExpenseCategory.self, configurations: config)
    let ctx = container.mainContext
    let food = ExpenseCategory(name: "Food", colorHex: "4B5248", iconName: "fork.knife", sortOrder: 0)
    ctx.insert(food)

    return AddExpenseSheet(
        categories: [food],
        defaultCurrencyCode: "USD",
        preselectedCategory: food,
        expenseToEdit: nil
    )
    .modelContainer(container)
}
