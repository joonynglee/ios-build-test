import SwiftUI
import WalletCore

/// 하루의 제목, 합계, 결제 목록이 든 상자. 결제가 없는 날은 아무것도 보여주지 않는다.
struct DaySection: View {
    let title: String
    let total: Int
    let payments: [Ledger.Entry]
    let currency: Currency
    let open: (Ledger.Entry) -> Void

    var body: some View {
        if !payments.isEmpty {
            VStack(spacing: Spacing.tight) {
                HStack {
                    Text(title)
                        .typeStyle(.rowTitle)
                        .foregroundStyle(Palette.text)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: Spacing.near)
                    Text(total.text(currency))
                        .typeStyle(.note)
                        .foregroundStyle(Palette.secondaryText)
                }
                PaymentRows(payments: payments, currency: currency, open: open)
            }
            .panel()
        }
    }
}

struct PaymentRows: View {
    let payments: [Ledger.Entry]
    let currency: Currency
    let open: (Ledger.Entry) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(payments) { entry in
                Button {
                    open(entry)
                } label: {
                    PaymentRow(entry: entry, currency: currency)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(entry.spokenText(currency))
                .accessibilityHint(entry.purposeLabel == nil ? "용도 적기" : "용도 고치기")
            }
        }
    }
}

extension Ledger.Entry {
    /// 용도 아래의 말. 가게와 시각, 또는 보통 결제가 아닌 까닭.
    fileprivate var detail: String {
        switch state {
        case .askingDuplicate: return "중복인가요? 아직 예산에 넣지 않았어요"
        case .duplicate: return "중복이라 예산에 넣지 않아요"
        default: break
        }
        if transaction.origin == .recurring {
            return isOutsideBudget ? "정기 결제, 생활비와 따로" : "정기 결제"
        }
        if transaction.isDayUnknown { return "빠진 결제 찾기로 적은 돈" }
        return transaction.name.isEmpty
            ? transaction.timeText : "\(transaction.name), \(transaction.timeText)"
    }

    /// 홈의 좁은 카드에 쓰는 짧은 말.
    fileprivate var shortDetail: String {
        switch state {
        case .askingDuplicate: return "중복인가요?"
        case .duplicate: return "중복이라 뺐어요"
        default: break
        }
        return transaction.origin == .recurring && isOutsideBudget ? "생활비와 따로" : detail
    }

    fileprivate func amountText(_ currency: Currency) -> String {
        booked?.text(currency) ?? transaction.money.text
    }

    /// 금액 옆에 작게 보여줄 말. 바꾼 금액이면 처음 적은 금액, 아직 바꾸지 못했으면 그 이유.
    fileprivate func amountNote(_ currency: Currency) -> String? {
        guard let booked else { return "환율 기다리는 중" }
        return Money(booked, currency) == transaction.money ? nil : transaction.money.text
    }

    fileprivate var icon: PurposeIcon { PurposeIcon(purposeLabel ?? "") }

    /// 화면 읽기 기능이 한 번에 읽을 말.
    fileprivate func spokenText(_ currency: Currency) -> String {
        [purposeLabel ?? "미정", detail, amountText(currency), amountNote(currency)]
            .compactMap(\.self).joined(separator: ", ")
    }
}

private struct PaymentRow: View {
    let entry: Ledger.Entry
    /// 가계부 통화.
    let currency: Currency

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Spacing.rows) {
            if !typeSize.isAccessibilitySize {
                IconView(icon: entry.icon, size: Size.rowIcon)
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Spacing.near) {
                    Text(entry.purposeLabel ?? "미정")
                        .typeStyle(.rowTitle)
                        .foregroundStyle(
                            entry.purposeLabel == nil ? Palette.secondaryText : Palette.text)
                    if entry.purposeLabel == nil {
                        Text("용도 적기")
                            .typeStyle(.smallStrong)
                            .foregroundStyle(Palette.text)
                    }
                }
                Text(entry.detail)
                    .typeStyle(.caption)
                    .foregroundStyle(Palette.secondaryText)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 0) {
                Amount(entry.amountText(currency), style: .rowAmount)
                if let note = entry.amountNote(currency) {
                    Text(note)
                        .typeStyle(.caption)
                        .amountFits()
                        .foregroundStyle(Palette.secondaryText)
                }
            }
        }
        .padding(.vertical, Spacing.near)
        .contentShape(Rectangle())
    }
}

// MARK: 홈의 오늘 기록

/// 오늘 쓴 돈. 두 개까지는 나란히, 더 많으면 옆으로 넘긴다.
struct TodayRecords: View {
    let payments: [Ledger.Entry]
    let currency: Currency
    let open: (Ledger.Entry) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if payments.isEmpty {
                empty
            } else if payments.count == 1 || typeSize.isAccessibilitySize {
                PaymentRows(payments: payments, currency: currency, open: open)
                    .padding(.vertical, Spacing.near)
                    .padding(.horizontal, Spacing.panelSide)
                    .panelBackground()
            } else if payments.count == 2 {
                HStack(spacing: Spacing.cards) { tiles }
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: Spacing.cards) {
                        tiles.frame(width: Size.recordTileWidth)
                    }
                    .padding(.horizontal, Spacing.screen)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -Spacing.screen)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("오늘 쓴 돈")
    }

    private var tiles: some View {
        ForEach(payments) { entry in
            Button {
                open(entry)
            } label: {
                RecordTile(entry: entry, currency: currency)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(entry.spokenText(currency))
            .accessibilityHint(entry.purposeLabel == nil ? "용도 적기" : "용도 고치기")
        }
    }

    private var empty: some View {
        HStack(spacing: Spacing.box) {
            IconView(icon: .coins, size: Size.emptyIcon)
            VStack(alignment: .leading, spacing: 0) {
                Text("아직 쓴 돈이 없어요")
                    .typeStyle(.rowTitle)
                    .foregroundStyle(Palette.text)
                Text("결제하면 여기에 적혀요")
                    .typeStyle(.note)
                    .foregroundStyle(Palette.secondaryText)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, Spacing.cardTop)
        .padding(.horizontal, Spacing.panelSide)
        .panelBackground()
        .accessibilityElement(children: .combine)
    }
}

private struct RecordTile: View {
    let entry: Ledger.Entry
    let currency: Currency

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(entry.purposeLabel ?? "미정")
                .typeStyle(.rowTitle)
                .foregroundStyle(
                    entry.purposeLabel == nil ? Palette.secondaryText : Palette.text)
            Text(entry.purposeLabel == nil ? "용도 적기" : entry.shortDetail)
                .typeStyle(.caption)
                .foregroundStyle(
                    entry.purposeLabel == nil ? Palette.text : Palette.secondaryText)
            Spacer(minLength: 0)
            if let note = entry.amountNote(currency) {
                Text(note)
                    .typeStyle(.caption)
                    .foregroundStyle(Palette.secondaryText)
            }
            Amount(entry.amountText(currency), style: .result)
                // 금액이 길면 그림을 피해 줄인다.
                .padding(.trailing, Size.homeIcon)
        }
        .lineLimit(1)
        .padding(.vertical, Spacing.blocks)
        .padding(.horizontal, Spacing.panelTop)
        .frame(maxWidth: .infinity, minHeight: Size.recordTile, alignment: .leading)
        .background(alignment: .bottomTrailing) {
            IconView(icon: entry.icon, size: Size.homeIcon)
                .padding(Spacing.blocks)
        }
        .panelBackground(Radius.tile)
        .contentShape(Rectangle())
    }
}
