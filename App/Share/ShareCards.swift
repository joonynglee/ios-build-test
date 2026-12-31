import SwiftUI
import WalletCore

// 공유 화면의 카드. 그림은 docs/screens/next/share.png의 1-나와 2~5.

struct ReadingCard: View {
    var body: some View {
        HStack(spacing: Spacing.blocks) {
            ProgressView()
            Text("이미지를 읽고 있어요")
                .typeStyle(.body)
                .foregroundStyle(Palette.text)
        }
        .cardInside()
    }
}

/// 1. 용도까지 적었다. 지금 단계의 캐릭터와 오늘 남은 돈을 함께 보여준다.
struct RecordedCard: View {
    let wallet: WalletModel
    let entry: Ledger.Entry
    let purpose: String
    let fix: () -> Void
    let undo: () -> Void
    let close: () -> Void

    /// 생활비를 정하기 전이면 `nil`.
    private var left: Text? {
        guard let status = wallet.status else { return nil }
        if entry.booked == nil { return .sentence("환율을 받으면 예산에 넣어요") }
        if status.overspentToday > 0 {
            return Text("오늘 \(Text.over(status.overspentToday.text(wallet.currency)))")
        }
        return .sentence("오늘 \(status.leftToday.text(wallet.currency)) 남았어요")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SceneStrip(companion: wallet.companion, shape: wallet.shape)
                .id(wallet.shape)
            VStack(alignment: .leading, spacing: 0) {
                PaymentText(wallet: wallet, transaction: entry.transaction)
                Text("\(purpose.withDirectionParticle) 기록했어요")
                    .typeStyle(.sheetTitle)
                    .foregroundStyle(Palette.text)
                    .padding(.top, Spacing.blocks)
                if let left {
                    left
                        .typeStyle(.note)
                        .foregroundStyle(Palette.secondaryText)
                        .padding(.top, Spacing.tight)
                }
                HStack(spacing: Spacing.near) {
                    Button(action: fix) { SecondaryLabel(title: "고치기") }
                    Button(action: undo) { SecondaryLabel(title: "되돌리기") }
                }
                .buttonStyle(.plain)
                .padding(.top, Spacing.aboveSave)
                SaveButton(
                    title: "확인", companion: wallet.companion, isReady: true, action: close
                )
                .padding(.top, Spacing.near)
            }
            .cardInside(top: Spacing.aboveButtons)
        }
    }
}

/// 2. 처음 보거나 매번 묻는 가게. 금액은 이미 저장했고 용도만 묻는다.
struct AskPurposeCard: View {
    let wallet: WalletModel
    let entry: Ledger.Entry
    let fix: () -> Void
    let cancel: () -> Void
    let save: (String) -> Void

    @State private var purpose = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CancelButton(action: cancel)
            HStack(alignment: .bottom, spacing: Spacing.near) {
                PaymentText(wallet: wallet, transaction: entry.transaction)
                Spacer(minLength: 0)
                Button {
                    isTyping = false
                    fix()
                } label: {
                    Text("고치기")
                        .typeStyle(.button)
                        .lineLimit(1)
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, Spacing.box)
                        .frame(minHeight: Size.touch)
                        .background(Palette.softSurface, in: Capsule())
                }
                .buttonStyle(.plain)
                .fixedSize()
            }
            Text("어디에 쓰셨어요?")
                .typeStyle(.sheetTitle)
                .foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Spacing.aboveButtons)
            PurposePicker(
                purpose: $purpose, suggestions: wallet.ledger.purposeSuggestions(for: entry.id),
                isTyping: $isTyping
            )
            .padding(.top, Spacing.box)
            SaveButton(
                title: "용도 저장", companion: wallet.companion, isReady: !purpose.isBlank
            ) {
                isTyping = false
                save(purpose)
            }
            .padding(.top, Spacing.aboveButtons)
            Text("고르지 않고 닫으면 미정으로 저장해요")
                .typeStyle(.caption)
                .foregroundStyle(Palette.caption)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, Spacing.blocks)
        }
        .cardInside(top: Spacing.box)
    }
}

/// 3. 확실히 읽지 못했다. 눌러야 저장한다.
struct CheckCard: View {
    let wallet: WalletModel
    let draft: PayPayReceipt.Draft
    let cancel: () -> Void
    let fix: () -> Void
    let accept: (Int, Date) -> Void

    private var title: String {
        switch (draft.amount, draft.occurredAt) {
        case (nil, nil): "금액과 시각을 적어 주세요"
        case (nil, _): "금액을 적어 주세요"
        case (_, nil): "결제한 시각을 적어 주세요"
        default: draft.isAmountSure ? "이대로 적을까요?" : "금액이 맞나요?"
        }
    }

    private var detail: String {
        let parts = draft.unsure.map {
            switch $0 {
            case .amount: "금액"
            case .time: "시각"
            case .name: "가게 이름"
            }
        }
        return "이미지에서 \(parts.joined(separator: ", "))을 확실히 읽지 못했어요"
    }

    private var place: String? {
        let time = draft.occurredAt.map { wallet.timeText($0) }
        let parts = [draft.name, time].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CancelButton(action: cancel)
            CardTitle(title: title, detail: detail)
            if let amount = draft.amount {
                AmountText(money: Money(amount, .yen))
                    .padding(.top, Spacing.aboveButtons)
            }
            if let place {
                Text.sentence(place)
                    .typeStyle(.note)
                    .foregroundStyle(Palette.secondaryText)
                    .padding(.top, draft.amount == nil ? Spacing.aboveButtons : 0)
            }
            HStack(spacing: Spacing.near) {
                if let amount = draft.amount, let date = draft.occurredAt {
                    Button(action: fix) {
                        SecondaryLabel(title: "고치기", height: Size.saveButton)
                    }
                    .buttonStyle(.plain)
                    SaveButton(title: "맞아요", companion: wallet.companion, isReady: true) {
                        accept(amount, date)
                    }
                } else {
                    SaveButton(
                        title: "적기", companion: wallet.companion, isReady: true, action: fix)
                }
            }
            .padding(.top, Spacing.aboveSave)
        }
        .cardInside(top: Spacing.box)
    }
}

/// 4. 이미 적은 것 같다. 답하기 전에는 예산에 넣지 않는다.
struct DuplicateCard: View {
    let wallet: WalletModel
    let entry: Ledger.Entry
    let original: Ledger.Entry
    /// "따로 산 거예요"면 `true`.
    let answer: (Bool) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    /// 큰 글자에서는 "따로 산 거예요"가 반쪽 버튼에 들어가지 않아서 위아래로 놓는다.
    private var buttons: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.near))
            : AnyLayout(HStackLayout(spacing: Spacing.near))
    }

    private var detail: String {
        let other = original.transaction
        let when =
            other.origin == .recurring
            ? "정기 결제로" : "\(wallet.timeText(wallet.date(of: other)))에 쓴"
        let particle = other.currency.particle("을", "를")
        return "\(when) \(other.money.text)\(particle) 이미 적었어요. 답하기 전에는 예산에 넣지 않아요"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CardTitle(title: "중복인가요?", detail: detail)
            AmountText(money: entry.transaction.money)
                .padding(.top, Spacing.aboveButtons)
            PlaceText(wallet: wallet, transaction: entry.transaction)
            buttons {
                Button { answer(false) } label: { SecondaryLabel(title: "중복이에요") }
                Button { answer(true) } label: { SecondaryLabel(title: "따로 산 거예요") }
            }
            .buttonStyle(.plain)
            .padding(.top, Spacing.aboveSave)
        }
        .cardInside()
    }
}

/// 5. 알려주기만 한다.
struct NoticeCard: View {
    let title: String
    let detail: String
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CardTitle(title: title, detail: detail)
            Button(action: close) { SecondaryLabel(title: "닫기", height: Size.saveButton) }
                .buttonStyle(.plain)
                .padding(.top, Spacing.aboveSave)
        }
        .cardInside()
    }
}

// MARK: 부품

/// 장면의 가운데만 보여주는 띠. 공유 화면은 메모리가 적고 금방 닫혀서 멈춘 그림을 쓴다.
private struct SceneStrip: View {
    let companion: Companion
    let shape: WalletShape
    @State private var line: String

    init(companion: Companion, shape: WalletShape) {
        self.companion = companion
        self.shape = shape
        _line = State(initialValue: companion.lines(shape).randomElement() ?? "")
    }

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: SceneMetrics.stripHeight)
            .overlay(alignment: .top) {
                Image(decorative: companion.imageName(shape))
                    .interpolation(.none)
                    .resizable()
                    .frame(width: SceneMetrics.width, height: SceneMetrics.height)
                    .offset(y: -SceneMetrics.stripTop)
            }
            .clipped()
            .overlay(alignment: .top) {
                SpeechBubble(text: line)
                    .padding(.top, SceneMetrics.stripBubbleTop)
            }
    }
}

/// 가게와 시각, 그 아래 큰 금액.
private struct PaymentText: View {
    let wallet: WalletModel
    let transaction: WalletCore.Transaction

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlaceText(wallet: wallet, transaction: transaction)
            AmountText(money: transaction.money)
        }
    }
}

private struct PlaceText: View {
    let wallet: WalletModel
    let transaction: WalletCore.Transaction

    var body: some View {
        let time = wallet.timeText(wallet.date(of: transaction))
        Text.sentence(transaction.name.isEmpty ? time : "\(transaction.name), \(time)")
            .typeStyle(.note)
            .foregroundStyle(Palette.secondaryText)
    }
}

private struct AmountText: View {
    let money: Money

    var body: some View {
        Text(money.text)
            .typeStyle(.amount)
            .amountFits()
            .foregroundStyle(Palette.text)
    }
}

private struct CardTitle: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            Text(title)
                .typeStyle(.sheetTitle)
                .foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
            Text.sentence(detail)
                .typeStyle(.note)
                .foregroundStyle(Palette.secondaryText)
        }
    }
}

private struct CancelButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("취소")
                .typeStyle(.body)
                .foregroundStyle(Palette.text)
                .frame(minWidth: Size.touch, minHeight: Size.touch, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.bottom, Spacing.aboveCaption)
    }
}

extension View {
    fileprivate func cardInside(top: CGFloat = Spacing.sheetInside) -> some View {
        padding(.top, top)
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.aboveSave)
    }
}

extension WalletModel {
    /// "13:40", 오늘이 아니면 "12월 28일 13:40".
    fileprivate func timeText(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let part = calendar.dateComponents([.hour, .minute], from: date)
        let time = String(format: "%02d:%02d", part.hour ?? 0, part.minute ?? 0)
        let day = Day(date, in: timeZone)
        return day == today ? time : "\(day.text(today: today)) \(time)"
    }
}
