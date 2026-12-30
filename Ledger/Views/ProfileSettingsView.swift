import SwiftUI
import SwiftData

struct ProfileSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    var showsBackButton: Bool = true

    @AppStorage(ProfileKeys.isSignedIn) private var isSignedIn = false
    @AppStorage(ProfileKeys.countryCode) private var countryCode = ProfileKeys.defaultCountryCode
    @AppStorage(ProfileKeys.phoneNumber) private var phoneNumber = ""
    @AppStorage(ProfileKeys.fullName) private var fullName = ""
    @AppStorage(ProfileKeys.email) private var email = ""

    private enum LoginStep {
        case phone
        case otp
        case details
    }

    @State private var step: LoginStep = .phone
    @State private var inputCountryCode: String = ProfileKeys.defaultCountryCode
    @State private var inputPhone: String = ""
    @State private var inputOTP: String = ""
    @State private var inputName: String = ""
    @State private var inputEmail: String = ""
    @State private var errorMessage: String?
    @State private var savedBanner = false
    @State private var showDeleteAccountAlert = false

    @FocusState private var focusedField: Field?
    private enum Field {
        case phone, otp, name, email
    }

    var body: some View {
        VStack(spacing: 0) {
            // Butter header band
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    if showsBackButton {
                        Button {
                            dismiss()
                        } label: {
                            NativeBackIcon(color: Palette.ink)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Back")
                    }

                    Spacer()

                    Text(isSignedIn ? "SIGNED IN" : "GUEST")
                        .font(AppFont.label(10, weight: .semibold))
                        .tracking(1.1)
                        .foregroundStyle(Palette.ink.opacity(0.75))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(
                            Rectangle()
                                .strokeBorder(Palette.ink.opacity(0.28), lineWidth: 0.75)
                        )
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("PROFILE")
                        .font(AppFont.label(10, weight: .medium))
                        .tracking(1.2)
                        .foregroundStyle(Palette.ink.opacity(0.62))

                    Text(headerTitle)
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Palette.ink)

                    if isSignedIn {
                        Text("\(countryCode) \(phoneNumber)")
                            .font(AppFont.number(14, weight: .medium))
                            .foregroundStyle(Palette.ink.opacity(0.72))
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.butter.ignoresSafeArea(edges: .top))

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 26) {
                    if isSignedIn {
                        signedInContent
                    } else {
                        dummyOTPLoginFlow
                    }
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding(.horizontal, 22)
                .padding(.vertical, 26)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .background(Group { if showsBackButton { SwipeBackEnabler() } })
        .onAppear {
            inputCountryCode = countryCode
            inputPhone = phoneNumber
            inputName = fullName
            inputEmail = email
        }
        .alert("Delete account?", isPresented: $showDeleteAccountAlert) {
            Button("Delete Account", role: .destructive) {
                deleteAccount()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will permanently delete your profile, categories, expenses, and recurring bills from this device. This cannot be undone.")
        }
    }

    private var headerTitle: String {
        if isSignedIn {
            return fullName.isEmpty ? "Your Account" : fullName
        }
        switch step {
        case .phone: return "Sign in with Phone"
        case .otp: return "Verify Number"
        case .details: return "Create Profile"
        }
    }

    // MARK: - Dummy Phone OTP Flow (123456)

    @ViewBuilder
    private var dummyOTPLoginFlow: some View {
        switch step {
        case .phone:
            VStack(alignment: .leading, spacing: 18) {
                Text("Create a local profile with your phone number. Sign in with Apple and server sync will connect later.")
                    .font(AppFont.display(14))
                    .foregroundStyle(Palette.inkSecondary)

                VStack(alignment: .leading, spacing: 8) {
                    Text("PHONE NUMBER")
                        .font(AppFont.label(10, weight: .medium))
                        .tracking(1.1)
                        .foregroundStyle(Palette.inkSecondary)

                    HStack(spacing: 12) {
                        Menu {
                            ForEach(ProfileKeys.countryCodes, id: \.code) { item in
                                Button {
                                    inputCountryCode = item.code
                                } label: {
                                    Text(item.label)
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(inputCountryCode)
                                    .font(AppFont.number(20, weight: .medium))
                                    .foregroundStyle(Palette.ink)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Palette.inkSecondary)
                            }
                            .padding(.vertical, 10)
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(Palette.hairline).frame(height: 1)
                            }
                        }

                        TextField("9876543210", text: $inputPhone)
                            .font(AppFont.number(22, weight: .medium))
                            .foregroundStyle(Palette.ink)
                            .keyboardType(.phonePad)
                            .focused($focusedField, equals: .phone)
                            .padding(.vertical, 10)
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(Palette.hairline).frame(height: 1)
                            }
                            .onChange(of: inputPhone) { _, newValue in
                                let digits = newValue.filter(\.isNumber)
                                if digits != newValue {
                                    inputPhone = digits
                                }
                                errorMessage = nil
                            }
                    }
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(AppFont.display(13, weight: .medium))
                        .foregroundStyle(Color(hex: 0xB84235))
                }

                let validPhone = inputPhone.count >= 7
                Button {
                    sendDummyOTP()
                } label: {
                    Text("SEND OTP")
                        .font(AppFont.label(12, weight: .semibold))
                        .tracking(1.3)
                        .foregroundStyle(validPhone ? Palette.butter : Palette.inkMuted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(validPhone ? Palette.ink : Palette.canvasSubtle)
                }
                .disabled(!validPhone)

                Text("Demo mode · Use OTP \(ProfileKeys.demoOTP) on the next screen.")
                    .font(AppFont.display(12))
                    .foregroundStyle(Palette.inkMuted)
            }

        case .otp:
            VStack(alignment: .leading, spacing: 18) {
                Text("Enter the 6-digit code for \(inputCountryCode) \(inputPhone).")
                    .font(AppFont.display(14))
                    .foregroundStyle(Palette.inkSecondary)

                VStack(alignment: .leading, spacing: 8) {
                    Text("VERIFICATION CODE")
                        .font(AppFont.label(10, weight: .medium))
                        .tracking(1.1)
                        .foregroundStyle(Palette.inkSecondary)

                    TextField("123456", text: $inputOTP)
                        .font(.system(size: 32, weight: .medium, design: .rounded).monospacedDigit())
                        .tracking(8)
                        .foregroundStyle(Palette.ink)
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: .otp)
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Palette.hairline).frame(height: 1)
                        }
                        .onChange(of: inputOTP) { _, newValue in
                            let digits = String(newValue.filter(\.isNumber).prefix(6))
                            if digits != newValue {
                                inputOTP = digits
                            }
                            errorMessage = nil
                        }
                }

                Text("DEMO OTP: \(ProfileKeys.demoOTP)")
                    .font(AppFont.label(10, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Palette.butter.opacity(0.65))

                if let errorMessage {
                    Text(errorMessage)
                        .font(AppFont.display(13, weight: .medium))
                        .foregroundStyle(Color(hex: 0xB84235))
                }

                let ready = inputOTP.count == 6
                Button {
                    verifyDummyOTP()
                } label: {
                    Text("VERIFY & CONTINUE")
                        .font(AppFont.label(12, weight: .semibold))
                        .tracking(1.3)
                        .foregroundStyle(ready ? Palette.butter : Palette.inkMuted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(ready ? Palette.ink : Palette.canvasSubtle)
                }
                .disabled(!ready)

                Button {
                    step = .phone
                    inputOTP = ""
                    errorMessage = nil
                } label: {
                    Text("CHANGE PHONE NUMBER")
                        .font(AppFont.label(10, weight: .semibold))
                        .tracking(1.0)
                        .foregroundStyle(Palette.inkSecondary)
                }
                .padding(.top, 4)
            }

        case .details:
            VStack(alignment: .leading, spacing: 20) {
                Text("Number verified. Add your details to finish creating your profile.")
                    .font(AppFont.display(14))
                    .foregroundStyle(Palette.inkSecondary)

                underlineField(
                    label: "FULL NAME",
                    placeholder: "Your name",
                    text: $inputName,
                    field: .name,
                    capitalization: .words
                )

                underlineField(
                    label: "EMAIL (OPTIONAL)",
                    placeholder: "you@example.com",
                    text: $inputEmail,
                    field: .email,
                    keyboard: .emailAddress,
                    capitalization: .never
                )

                let canFinish = !inputName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                Button {
                    completeProfileCreation()
                } label: {
                    Text("CREATE PROFILE")
                        .font(AppFont.label(12, weight: .semibold))
                        .tracking(1.3)
                        .foregroundStyle(canFinish ? Palette.butter : Palette.inkMuted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(canFinish ? Palette.ink : Palette.canvasSubtle)
                }
                .disabled(!canFinish)
            }
        }
    }

    // MARK: - Signed In Profile (No manual Sync UI)

    private var signedInContent: some View {
        VStack(alignment: .leading, spacing: 22) {
            underlineField(
                label: "FULL NAME",
                placeholder: "Your name",
                text: $inputName,
                field: .name,
                capitalization: .words
            )

            underlineField(
                label: "EMAIL (OPTIONAL)",
                placeholder: "you@example.com",
                text: $inputEmail,
                field: .email,
                keyboard: .emailAddress,
                capitalization: .never
            )

            VStack(alignment: .leading, spacing: 4) {
                Text("PHONE NUMBER")
                    .font(AppFont.label(10, weight: .medium))
                    .tracking(1.1)
                    .foregroundStyle(Palette.inkSecondary)
                Text("\(countryCode) \(phoneNumber)")
                    .font(AppFont.number(18, weight: .medium))
                    .foregroundStyle(Palette.ink.opacity(0.65))
                    .padding(.vertical, 8)
            }

            Button {
                saveProfileEdits()
            } label: {
                HStack {
                    Text(savedBanner ? "SAVED" : "SAVE PROFILE")
                        .font(AppFont.label(12, weight: .semibold))
                        .tracking(1.3)
                    if savedBanner {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                    }
                }
                .foregroundStyle(Palette.butter)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(savedBanner ? Palette.slateDeep : Palette.ink)
            }

            Rectangle()
                .fill(Palette.hairline)
                .frame(height: 0.75)

            Button {
                signOut()
            } label: {
                Text("SIGN OUT")
                    .font(AppFont.label(11, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(Palette.inkSecondary)
                    .padding(.vertical, 6)
            }

            Button {
                showDeleteAccountAlert = true
            } label: {
                HStack {
                    Text("DELETE ACCOUNT")
                        .font(AppFont.label(11, weight: .semibold))
                        .tracking(1.1)
                    Spacer()
                    Image(systemName: "trash")
                        .font(.system(size: 12))
                }
                .foregroundStyle(Color(hex: 0xB84235))
                .padding(.vertical, 8)
            }
            .accessibilityLabel("Delete account")
        }
    }

    private func underlineField(
        label: String,
        placeholder: String,
        text: Binding<String>,
        field: Field,
        keyboard: UIKeyboardType = .default,
        capitalization: TextInputAutocapitalization = .sentences
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(AppFont.label(10, weight: .medium))
                .tracking(1.1)
                .foregroundStyle(Palette.inkSecondary)

            TextField(placeholder, text: text)
                .font(AppFont.display(18, weight: .medium))
                .foregroundStyle(Palette.ink)
                .keyboardType(keyboard)
                .textInputAutocapitalization(capitalization)
                .autocorrectionDisabled(keyboard == .emailAddress)
                .focused($focusedField, equals: field)
                .padding(.vertical, 9)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Palette.hairline).frame(height: 1)
                }
        }
    }

    // MARK: - Actions

    private func sendDummyOTP() {
        guard inputPhone.count >= 7 else {
            errorMessage = "Enter a valid phone number."
            return
        }
        errorMessage = nil
        withAnimation(.easeInOut(duration: 0.25)) {
            step = .otp
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            focusedField = .otp
        }
    }

    private func verifyDummyOTP() {
        guard inputOTP == ProfileKeys.demoOTP else {
            errorMessage = "Use demo OTP \(ProfileKeys.demoOTP)."
            return
        }
        errorMessage = nil
        withAnimation(.easeInOut(duration: 0.25)) {
            step = .details
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            focusedField = .name
        }
    }

    private func completeProfileCreation() {
        let trimmedName = inputName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        countryCode = inputCountryCode
        phoneNumber = inputPhone
        fullName = trimmedName
        email = inputEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        isSignedIn = true
    }

    private func saveProfileEdits() {
        fullName = inputName.trimmingCharacters(in: .whitespacesAndNewlines)
        email = inputEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        withAnimation(.easeOut(duration: 0.2)) {
            savedBanner = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            withAnimation(.easeIn(duration: 0.2)) {
                savedBanner = false
            }
        }
    }

    private func signOut() {
        isSignedIn = false
        step = .phone
        inputOTP = ""
        errorMessage = nil
    }

    private func deleteAccount() {
        // Delete all local data cleanly
        try? modelContext.delete(model: Expense.self)
        try? modelContext.delete(model: RecurringPayment.self)
        try? modelContext.delete(model: ExpenseCategory.self)
        try? modelContext.save()

        // Clear profile fields and Keychain session
        isSignedIn = false
        fullName = ""
        email = ""
        phoneNumber = ""
        inputName = ""
        inputEmail = ""
        inputPhone = ""
        inputOTP = ""
        step = .phone
        errorMessage = nil

        Task {
            await SupabaseClient.shared.signOut()
        }
        dismiss()
    }
}
