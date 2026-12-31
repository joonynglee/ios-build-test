import SwiftUI
import WalletCore

/// 하루의 제목, 합계, 결제 목록. 결제가 없는 날은 아무것도 보여주지 않는다.
struct DaySection: View {
    let title: String
    let total: Int
    let payments: [Ledger.Entry]
    let currency: Currency
    let companion: Companion
    let open: (Ledger.Entry) -> Void

    var body: some View {
        if !payments.isEmpty {
            VStack(spacing: 0) {
                HStack {
                    Text(title)
                        .typeStyle(.section)
                        .foregroundStyle(Palette.text)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: Spacing.near)
                    Text(total.text(currency))
                        .typeStyle(.note)
                        .monospacedDigit()
                        .foregroundStyle(Palette.secondaryText)
                }
                PaymentRows(
                    payments: payments, currency: currency, companion: companion, open: open)
            }
        }
    }
}

struct PaymentRows: View {
    let payments: [Ledger.Entry]
    let currency: Currency
    let companion: Companion
    let open: (Ledger.Entry) -> Void

    var body: some View {
        ForEach(payments) { entry in
            Button {
                open(entry)
            } label: {
                PaymentRow(entry: entry, currency: currency, companion: companion)
            }
            .buttonStyle(.plain)
            .accessibilityHint(entry.purposeLabel == nil ? "용도 적기" : "용도 고치기")
        }
    }
}

private struct PaymentRow: View {
    let entry: Ledger.Entry
    /// 가계부 통화.
    let currency: Currency
    let companion: Companion

    private var transaction: WalletCore.Transaction { entry.transaction }

    private var detail: String {
        switch entry.state {
        case .askingDuplicate: return "중복인가요? 아직 예산에 넣지 않았어요"
        case .duplicate: return "중복이라 예산에 넣지 않아요"
        default: break
        }
        if transaction.origin == .recurring {
            return entry.isOutsideBudget ? "정기 결제, 생활비와 따로" : "정기 결제"
        }
        if transaction.isDayUnknown { return "빠진 결제 찾기로 적은 돈" }
        return transaction.name.isEmpty
            ? transaction.timeText : "\(transaction.name), \(transaction.timeText)"
    }

    /// 금액 아래에 작게 보여줄 말. 바꾼 금액이면 처음 적은 금액, 아직 바꾸지 못했으면 그 이유.
    private var amountNote: String? {
        guard let booked = entry.booked else { return "환율 기다리는 중" }
        return Money(booked, currency) == transaction.money ? nil : transaction.money.text
    }

    var body: some View {
        HStack(spacing: Spacing.near) {
            VStack(alignment: .leading, spacing: Spacing.lines) {
                HStack(spacing: Spacing.near) {
                    Text(entry.purposeLabel ?? "미정")
                        .typeStyle(.rowTitle)
                        .foregroundStyle(
                            entry.purposeLabel == nil ? Palette.secondaryText : Palette.text)
                    if entry.purposeLabel == nil {
                        Text("용도 적기")
                            .typeStyle(.smallStrong)
                            .foregroundStyle(companion.accentText)
                    }
                }
                Text(detail)
                    .typeStyle(.caption)
                    .foregroundStyle(Palette.caption)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: Spacing.near)
            VStack(alignment: .trailing, spacing: Spacing.lines) {
                Text(entry.booked?.text(currency) ?? transaction.money.text)
                    .typeStyle(.rowAmount)
                    .foregroundStyle(Palette.text)
                if let amountNote {
                    Text(amountNote)
                        .typeStyle(.caption)
                        .foregroundStyle(Palette.caption)
                }
            }
            .amountFits()
            .monospacedDigit()
        }
        .padding(.vertical, Spacing.rowPadding)
        .contentShape(Rectangle())
    }
}
