import SwiftUI
import SwiftData

struct RecurringPaymentsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \RecurringPayment.createdAt, order: .reverse) private var payments: [RecurringPayment]
    @Query(sort: \ExpenseCategory.sortOrder) private var categories: [ExpenseCategory]

    let defaultCurrencyCode: String
    var showsBackButton: Bool = true

    @State private var showingAddPayment = false
    @State private var editingPayment: RecurringPayment?

    private var activeCount: Int {
        payments.filter { $0.isActive && !$0.isEnded }.count
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            VStack(spacing: 0) {
                // Muted plum header matching SettingsDrawer's Loans & Bills band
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

                        Text(activeCount == 1 ? "1 ACTIVE" : "\(activeCount) ACTIVE")
                            .font(AppFont.label(10, weight: .medium))
                            .tracking(1.0)
                            .foregroundStyle(Palette.lightInkMuted)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("AUTO PAYMENTS")
                            .font(AppFont.label(10, weight: .medium))
                            .tracking(1.2)
                            .foregroundStyle(Palette.lightInkMuted)

                        Text("Loans & Bills")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(Palette.lightInk)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.plum.ignoresSafeArea(edges: .top))

                if payments.isEmpty {
                    emptyState
                } else {
                    List {
                        ForEach(payments) { payment in
                            paymentRow(payment)
                                .listRowInsets(EdgeInsets())
                                .listRowSeparator(.hidden)
                                .listRowBackground(Palette.canvas)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        let id = payment.id
                                        modelContext.delete(payment)
                                        try? modelContext.save()
                                        Task { await SyncService.deleteRemote(table: "recurring_payments", id: id) }
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                    .tint(Color(hex: 0xC44536))
                                }
                        }

                        Color.clear
                            .frame(height: 82)
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                            .listRowBackground(Palette.canvas)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(Palette.canvas)
                }
            }
            .background(Palette.canvas.ignoresSafeArea())

            // Clean borderless '+' button matching CategoryDetailView
            Button {
                showingAddPayment = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 52, height: 52)
                    .contentShape(Rectangle())
                    .shadow(color: Palette.canvas.opacity(0.9), radius: 6, x: 0, y: 0)
            }
            .buttonStyle(.plain)
            .padding(.trailing, 18)
            .padding(.bottom, 14)
            .accessibilityLabel("Add recurring loan or bill")
        }
        .toolbar(.hidden, for: .navigationBar)
        .background(Group { if showsBackButton { SwipeBackEnabler() } })
        .sheet(isPresented: $showingAddPayment) {
            AddRecurringPaymentSheet(
                categories: categories,
                defaultCurrencyCode: defaultCurrencyCode,
                paymentToEdit: nil
            )
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $editingPayment) { payment in
            AddRecurringPaymentSheet(
                categories: categories,
                defaultCurrencyCode: defaultCurrencyCode,
                paymentToEdit: payment
            )
            .presentationDragIndicator(.visible)
        }
    }

    /// Clean minimalist row harmonized to the plum header + calm sage canvas (no clashing category slabs).
    private func paymentRow(_ payment: RecurringPayment) -> some View {
        let currency = payment.effectiveCurrencyCode(defaultCode: defaultCurrencyCode)
        let isLive = payment.isActive && !payment.isEnded
        let statusLabel = payment.isEnded ? "ENDED" : (payment.isActive ? "ACTIVE" : "PAUSED")
        let statusColor: Color = payment.isEnded
            ? Palette.inkMuted
            : (payment.isActive ? Palette.plum : Palette.inkSecondary)

        return Button {
            editingPayment = payment
        } label: {
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 14) {
                    // Harmonized plum-tinted icon square
                    ZStack {
                        Rectangle()
                            .fill(isLive ? Palette.plum.opacity(0.16) : Palette.ink.opacity(0.06))
                            .frame(width: 40, height: 40)
                        Image(systemName: payment.category?.iconName ?? "repeat")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(isLive ? Palette.plum : Palette.inkMuted)
                    }
                    .padding(.top, 2)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(payment.displayTitle)
                                .font(AppFont.display(16, weight: .semibold))
                                .foregroundStyle(isLive ? Palette.ink : Palette.inkSecondary)
                                .lineLimit(1)

                            Text(statusLabel)
                                .font(AppFont.label(8, weight: .semibold))
                                .tracking(0.8)
                                .foregroundStyle(statusColor)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .overlay(
                                    Rectangle()
                                        .strokeBorder(statusColor.opacity(0.35), lineWidth: 0.75)
                                )
                        }

                        // Date range with years
                        Text("\(payment.startDate.formatted(.dateTime.day().month(.abbreviated).year()))  →  \(payment.endDate.formatted(.dateTime.day().month(.abbreviated).year()))")
                            .font(AppFont.display(12, weight: .regular))
                            .foregroundStyle(Palette.inkSecondary)

                        // Cadence & category breadcrumb
                        HStack(spacing: 6) {
                            Text("EVERY \(payment.ordinalBillingDay.uppercased())")
                                .font(AppFont.label(9, weight: .semibold))
                                .tracking(0.7)
                                .foregroundStyle(Palette.inkMuted)

                            if let catName = payment.category?.displayBreadcrumb {
                                Text("·")
                                    .foregroundStyle(Palette.inkMuted)
                                Text(catName)
                                    .font(AppFont.label(9, weight: .medium))
                                    .tracking(0.7)
                                    .foregroundStyle(Palette.inkMuted)
                                    .lineLimit(1)
                            }
                        }

                        if let next = payment.nextOccurrenceDate {
                            Text("NEXT  \(next.formatted(.dateTime.day().month(.abbreviated).year()).uppercased())")
                                .font(AppFont.label(9, weight: .semibold))
                                .tracking(0.8)
                                .foregroundStyle(Palette.plum)
                                .padding(.top, 1)
                        }
                    }

                    Spacer(minLength: 8)

                    MoneyText(
                        amount: payment.amount,
                        currencyCode: currency,
                        size: 18,
                        weight: .semibold,
                        color: isLive ? Palette.ink : Palette.inkMuted,
                        fractionOpacity: 0.36
                    )
                    .padding(.top, 1)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .opacity(isLive ? 1.0 : 0.78)

                Rectangle()
                    .fill(Palette.hairline)
                    .frame(height: 0.75)
                    .padding(.leading, 74)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "repeat")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(Palette.plum.opacity(0.45))
            Text("NO RECURRING BILLS YET")
                .font(AppFont.label(11, weight: .semibold))
                .tracking(1.1)
                .foregroundStyle(Palette.inkSecondary)
            Text("Tap + below to schedule a monthly loan or bill.")
                .font(AppFont.display(14))
                .foregroundStyle(Palette.inkMuted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}
