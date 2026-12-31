import SwiftUI
import WalletCore

/// 빠진 결제 찾기. PayPay 리포트의 한 달 합계를 넣으면 앱 기록과 비교한다(SPEC.md 2번).
struct MissingView: View {
    let model: WalletModel
    private let compared: () -> Void

    @State private var month: Day
    @State private var input: AmountInput
    /// 비교할 금액. 넣기 전이거나 고치는 중이면 `nil`.
    @State private var paid: Int?
    @State private var refund: Int?

    /// - Parameter compared: 비교한 결과를 보여줬을 때 부른다.
    /// - Parameter paid: 넘기면 바로 비교한 결과를 보여준다. 화면을 찍을 때 쓴다.
    init(model: WalletModel, paid: AmountInput? = nil, compared: @escaping () -> Void = {}) {
        self.model = model
        self.compared = compared
        _input = State(initialValue: paid ?? AmountInput(.yen))
        _paid = State(initialValue: paid?.amount)
        _month = State(initialValue: model.today.firstOfMonth)
    }

    var body: some View {
        if let paid {
            CheckResult(model: model, month: month, paid: paid, refund: $refund) {
                self.paid = nil
            }
            .onAppear(perform: compared)
        } else {
            entry
        }
    }

    private var entry: some View {
        AmountScreen(
            title: "빠진 결제 찾기", label: "\(month.month)월 支払い額(Paid)", saveTitle: "비교하기",
            companion: model.companion, input: $input, save: { paid = input.amount }
        ) {
            VStack(alignment: .leading, spacing: Spacing.blocks) {
                monthBox
                ForEach(
                    [
                        "PayPay 利用レポート(Usage Report)에서 支払い額(Paid)를 보고 적어주세요",
                        "Outgoing Total은 보낸 돈이 섞여 있어서 아니에요",
                    ], id: \.self
                ) {
                    Text.sentence($0)
                        .typeStyle(.note)
                        .foregroundStyle(Palette.secondaryText)
                }
            }
        }
    }

    // MARK: 언제

    private var monthBox: some View {
        // 한 줄에 다 들어가지 않으면 달을 아랫줄로 내린다.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.near) {
                monthLabel
                Spacer(minLength: 0)
                monthPicker
            }
            VStack(alignment: .leading, spacing: 0) {
                monthLabel
                monthPicker
            }
            .padding(.vertical, Spacing.near)
        }
        .padding(.leading, Spacing.box)
        .padding(.trailing, Spacing.tight)
        .entryBox()
    }

    private var monthLabel: some View {
        Text("언제")
            .typeStyle(.body)
            .foregroundStyle(Palette.secondaryText)
            .accessibilityHidden(true)
    }

    private var monthPicker: some View {
        HStack(spacing: 0) {
            ArrowButton(
                icon: "chevron.left", name: "지난달로",
                action: month > model.firstReportMonth ? { move(to: month.previousMonth) } : nil)
            Text(month.yearMonthText)
                .typeStyle(.body)
                // "2026년 12월"처럼 긴 달이 잘리지 않게 한다.
                .fixedSize()
                .foregroundStyle(Palette.text)
                .frame(minWidth: Size.goalMonth)
                .accessibilityLabel("언제 \(month.yearMonthText)")
            ArrowButton(
                icon: "chevron.right", name: "다음 달로",
                action: month.isSameMonth(as: model.today) ? nil : { move(to: month.nextMonth) })
        }
    }

    /// 다른 달의 환불 금액을 그대로 쓰지 않는다.
    private func move(to new: Day) {
        month = new
        refund = nil
    }
}

// MARK: 비교 결과

private struct CheckResult: View {
    let model: WalletModel
    let month: Day
    let paid: Int
    @Binding var refund: Int?
    /// 支払い額를 고치러 돌아간다.
    let editPaid: () -> Void

    @State private var isAdding = false
    @State private var isEnteringRefund = false
    @State private var isEnteringSent = false
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss

    private var check: ReportCheck { model.check(paid: paid, refund: refund, month: month) }

    private var notes: [String] {
        var notes: [String] = []
        if check.unanswered > 0 {
            notes.append(
                "\"중복인가요?\"에 답하지 않은 결제가 \(check.unanswered)건 있어요. 내역에서 먼저 답해 주세요")
        }
        if check.finding == .same { return notes }
        if let start = check.startedOn {
            notes.append("\(start.month)월 \(start.day)일부터 앱을 썼어요. 그 전에 쓴 돈도 섞여 있을 수 있어요")
        }
        notes.append("PayPay카드 결제는 확정된 날에 합쳐져요. 월말에 쓴 돈이 다음 달에 들어갈 수 있어요")
        return notes
    }

    var body: some View {
        let check = self.check
        GeometryReader { proxy in
            VStack(spacing: 0) {
                titleBar
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(check.finding.message)
                            .typeStyle(.section)
                            .foregroundStyle(Palette.text)
                            .accessibilityAddTraits(.isHeader)
                        if check.difference != 0 {
                            Text(abs(check.difference).text(.yen))
                                .typeStyle(.hero)
                                .amountFits()
                                .foregroundStyle(Palette.text)
                                .padding(.top, Spacing.tight)
                        }
                        rows(check)
                            .padding(.top, Spacing.aboveButtons)
                        VStack(alignment: .leading, spacing: Spacing.near) {
                            ForEach(notes, id: \.self) {
                                Text.sentence($0)
                                    .typeStyle(.note)
                                    .foregroundStyle(Palette.secondaryText)
                            }
                        }
                        .padding(.top, Spacing.blocks)
                    }
                    .padding(.top, Spacing.underTitleBar)
                    .padding(.horizontal, Spacing.screen)
                    .padding(.bottom, Spacing.box)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                buttons(check)
                    .padding(.horizontal, Spacing.screen)
            }
            // 앞의 금액 화면과 닫기, 버튼의 자리가 같다.
            .padding(.top, Spacing.aboveTitleBar(safeAreaTop: proxy.safeAreaInsets.top))
            .padding(.bottom, Spacing.keypadBottom)
            .ignoresSafeArea()
        }
        .background(Palette.background)
        .fullScreenCover(isPresented: $isAdding) {
            AddPaymentView(
                model: model, input: AmountInput(.yen),
                day: month.isSameMonth(as: model.today) ? nil : month.lastOfMonth)
        }
        .fullScreenCover(isPresented: $isEnteringRefund) {
            RefundEntry(companion: model.companion, month: month, refund: $refund)
        }
        .fullScreenCover(isPresented: $isEnteringSent) { SentEntry(model: model, month: month) }
        .saveFailedAlert(isPresented: $saveFailed)
    }

    private var titleBar: some View {
        Text("\(month.month)월 비교")
            .typeStyle(.rowAmount)
            .foregroundStyle(Palette.text)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, minHeight: Size.touch)
            .overlay(alignment: .leading) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: Size.closeIcon, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .frame(width: Size.touch, height: Size.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("닫기")
            }
            .padding(.horizontal, Spacing.keypadSide)
    }

    private func rows(_ check: ReportCheck) -> some View {
        VStack(spacing: 0) {
            SettingRow(title: "支払い額(Paid)", value: paid.text(.yen), action: editPaid)
            SettingRow(title: "앱에 적힌 PayPay 결제", value: check.recorded.text(.yen), action: nil)
            SettingRow(title: "환불(返金)", value: refund?.text(.yen) ?? "있으면 적기") {
                isEnteringRefund = true
            }
            SettingRow(
                title: "보낸 돈 중 쓴 돈",
                value: model.ledger.sentSpending(in: month).extra.text(.yen)
            ) {
                isEnteringSent = true
            }
        }
    }

    /// 답하지 않은 중복이 있으면 차액이 틀릴 수 있어서, 먼저 답할 때까지 적는 버튼을 두지 않는다.
    @ViewBuilder private func buttons(_ check: ReportCheck) -> some View {
        VStack(spacing: Spacing.near) {
            if check.unanswered > 0 {
                close
            } else {
                switch check.finding {
                case .mayBeMissing:
                    Button(action: recordDifference) {
                        SecondaryLabel(
                            title: "모르겠어요, \(check.difference.text(.yen))을 미정으로 적기", isWide: true,
                            height: Size.saveButton)
                    }
                    .buttonStyle(.plain)
                    SaveButton(
                        title: "빠진 결제 직접 입력", companion: model.companion, isReady: true, action: add)
                case .mayBeRefund:
                    if check.difference > 0 {
                        Button(action: add) {
                            SecondaryLabel(
                                title: "빠진 결제 직접 입력", isWide: true, height: Size.saveButton)
                        }
                        .buttonStyle(.plain)
                    }
                    close
                case .same, .recordedMore: close
                }
            }
        }
    }

    private var close: some View {
        SaveButton(title: "확인", companion: model.companion, isReady: true) { dismiss() }
    }

    private func add() {
        model.refreshNow()
        isAdding = true
    }

    private func recordDifference() {
        model.refreshNow()
        do {
            try model.recordDifference(of: check)
        } catch Ledger.Failure.outdatedCheck {
            // 그사이 공유 화면이 적었다. 새 기록으로 다시 비교해 보여준다.
            model.reload()
        } catch {
            saveFailed = true
        }
    }
}

// MARK: 환불

private struct RefundEntry: View {
    let companion: Companion
    let month: Day
    @Binding var refund: Int?

    @State private var input = AmountInput(.yen)
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        AmountScreen(
            title: "환불", label: "\(month.month)월 환불(返金)", saveTitle: "환불 금액 넣기",
            companion: companion, input: $input,
            save: {
                refund = input.amount == 0 ? nil : input.amount
                dismiss()
            }, allowsZero: true
        ) {
            Text.sentence("리포트 아래쪽의 返金을 보고 적어주세요. 비교에만 쓰고 기록하지 않아요")
                .typeStyle(.note)
                .foregroundStyle(Palette.secondaryText)
        }
    }
}

// MARK: 보낸 돈

/// 보낸 돈의 합계를 먼저 묻고, 그중 내가 쓴 돈을 묻는다.
private struct SentEntry: View {
    let model: WalletModel
    let month: Day

    @State private var input = AmountInput(.yen)
    @State private var sent: Int?
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss

    private var counted: SentSpending { model.ledger.sentSpending(in: month) }

    private var isTooMuch: Bool { sent.map { counted.oneByOne + input.amount > $0 } ?? false }

    private var notes: [String] {
        guard let sent else { return ["리포트의 Sent를 보고 적어주세요"] }
        if isTooMuch {
            return ["보낸 돈 \((sent - counted.oneByOne).clamped.text(.yen))보다 많이 적을 수 없어요"]
        }
        var notes = ["더치페이처럼 내가 쓴 것과 같은 돈만 적어주세요. 없으면 0엔이에요"]
        if counted.oneByOne > 0 {
            notes.append("이미 지출로 반영한 송금 \(counted.oneByOne.text(.yen))은 빼고 적어주세요")
        }
        if counted.extra > 0 {
            notes.append("전에 적은 \(counted.extra.text(.yen)) 대신 이 금액으로 바꿔요")
        }
        if month.isSameMonth(as: model.today) { notes.append("보낸 날을 몰라서 남은 날에 나눠서 빼요") }
        return notes
    }

    var body: some View {
        AmountScreen(
            title: "보낸 돈 중 쓴 돈",
            label: sent.map { "보낸 돈 \($0.text(.yen)) 중 내가 쓴 돈" } ?? "\(month.month)월에 보낸 돈(Sent)",
            saveTitle: sent == nil ? "다음" : "쓴 돈 저장", companion: model.companion, input: $input,
            save: save, canSave: !isTooMuch, allowsZero: sent != nil
        ) {
            VStack(alignment: .leading, spacing: Spacing.near) {
                ForEach(notes, id: \.self) {
                    Text.sentence($0)
                        .typeStyle(.note)
                        .foregroundStyle(Palette.secondaryText)
                }
            }
        }
        .saveFailedAlert(isPresented: $saveFailed)
    }

    private func save() {
        guard let sent else {
            sent = input.amount
            input = AmountInput(.yen)
            return
        }
        model.refreshNow()
        do {
            try model.setExtraSentSpending(input.amount, ofSent: sent, month: month)
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}

extension Int {
    /// 0보다 작으면 0.
    fileprivate var clamped: Int { Swift.max(self, 0) }
}
