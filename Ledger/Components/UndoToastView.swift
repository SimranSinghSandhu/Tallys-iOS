import SwiftUI

struct DeletedExpenseSnapshot: Equatable {
    let id: UUID = UUID()
    let title: String
    let amount: Double
    let date: Date
    let category: ExpenseCategory?
    let createdAt: Date
    let receiptImageData: Data?

    init(
        title: String,
        amount: Double,
        date: Date,
        category: ExpenseCategory?,
        createdAt: Date,
        receiptImageData: Data? = nil
    ) {
        self.title = title
        self.amount = amount
        self.date = date
        self.category = category
        self.createdAt = createdAt
        self.receiptImageData = receiptImageData
    }

    var displayLabel: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return category?.name ?? "Entry"
    }

    static func == (lhs: DeletedExpenseSnapshot, rhs: DeletedExpenseSnapshot) -> Bool {
        lhs.id == rhs.id
    }
}

/// Subtle, low-key undo bar that sits calmly at the bottom for 5 seconds after deleting an entry.
struct UndoToastView: View {
    let snapshot: DeletedExpenseSnapshot
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text("Deleted \"\(snapshot.displayLabel)\"")
                .font(AppFont.display(13, weight: .regular))
                .foregroundStyle(Palette.lightInk.opacity(0.9))
                .lineLimit(1)

            Spacer(minLength: 4)

            Button(action: onUndo) {
                Text("UNDO")
                    .font(AppFont.label(11, weight: .semibold))
                    .tracking(0.9)
                    .foregroundStyle(Palette.butter)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Undo delete")
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .frame(height: 44)
        .background(Palette.slateDeep.opacity(0.94))
        .overlay(
            Rectangle()
                .strokeBorder(Palette.lightInk.opacity(0.12), lineWidth: 0.75)
        )
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

#Preview {
    VStack {
        Spacer()
        UndoToastView(
            snapshot: DeletedExpenseSnapshot(
                title: "Morning coffee",
                amount: 5.5,
                date: Date(),
                category: nil,
                createdAt: Date()
            ),
            onUndo: {}
        )
        .padding()
    }
    .background(Palette.canvas)
}
