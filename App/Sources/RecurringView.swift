import SwiftUI
import WalletCore

/// 정기 결제 목록. 설정에서 밀어서 연다.
struct RecurringView: View {
    let model: WalletModel

    /// 열어 둔 입력 화면. `payment`가 `nil`이면 새로 등록한다.
    private struct Editing: Identifiable {
        let id = UUID()
        var payment: RecurringPayment?
    }

    @State private var editing: Editing?

    private var payments: [RecurringPayment] { model.plan.recurring }

    /// 한 달에 모두 얼마인지. 환율을 몰라 더할 수 없는 것이 있으면 `nil`.
    private var total: Int? {
        let amounts = payments.map { model.inLedgerCurrency($0.money) }
        return amounts.contains(nil) ? nil : amounts.compactMap(\.self).reduce(0, +)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("정기 결제")
                    .typeStyle(.title)
                    .foregroundStyle(Palette.text)
                    .accessibilityAddTraits(.isHeader)
                Text.sentence(
                    payments.isEmpty
                        ? "구독료처럼 매달 같은 날 나가는 돈을 등록하면, 그날 기록에 알아서 넣어요."
                        : total.map { "한 달에 모두 \($0.text(model.currency))" } ?? "그날 기록에 알아서 넣어요"
                )
                .typeStyle(.note)
                .foregroundStyle(Palette.secondaryText)
                .padding(.top, Spacing.tight)
                VStack(spacing: 0) {
                    ForEach(payments) { payment in
                        RecurringRow(payment: payment, today: model.today) {
                            editing = Editing(payment: payment)
                        }
                    }
                }
                .padding(.top, Spacing.box)
                Button {
                    editing = Editing()
                } label: {
                    SecondaryLabel(title: "정기 결제 추가")
                }
                .buttonStyle(.plain)
                .padding(.top, Spacing.box)
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.listEnd)
        }
        .background(Palette.background)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.visible, for: .navigationBar)
        .fullScreenCover(item: $editing) { RecurringEditView(model: model, editing: $0.payment) }
    }
}

private struct RecurringRow: View {
    let payment: RecurringPayment
    let today: Day
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.near) {
                VStack(alignment: .leading, spacing: Spacing.lines) {
                    Text(payment.name)
                        .typeStyle(.rowTitle)
                        .foregroundStyle(Palette.text)
                    Text(
                        "매달 \(monthlyDayText(payment.day)), \(payment.isInBudget ? "생활비에서" : "생활비와 따로")"
                    )
                    .typeStyle(.caption)
                    .foregroundStyle(Palette.caption)
                }
                Spacer(minLength: 0)
                Text(payment.money.text)
                    .typeStyle(.rowAmount)
                    .amountFits()
                    .foregroundStyle(Palette.text)
            }
            .padding(.vertical, Spacing.rowPadding)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("다음은 \(payment.nextDay.text(today: today))")
    }
}

/// 정기 결제 등록과 고치기. 금액, 이름, 매달 며칠, 생활비에서 나가는지를 정한다.
struct RecurringEditView: View {
    let model: WalletModel
    /// 고치는 것. 새로 등록할 때는 `nil`.
    private let old: RecurringPayment?

    @State private var input: AmountInput
    @State private var name: String
    @State private var day: Int
    @State private var isInBudget: Bool
    @State private var asksBudget = false
    @State private var asksDelete = false
    @State private var saveFailed = false
    @FocusState private var isTyping: Bool
    @Environment(\.dismiss) private var dismiss

    init(model: WalletModel, editing old: RecurringPayment? = nil) {
        self.model = model
        self.old = old
        _input = State(initialValue: old.map { AmountInput($0.money) } ?? AmountInput(model.currency))
        _name = State(initialValue: old?.name ?? "")
        _day = State(initialValue: old?.day ?? model.today.day)
        _isInBudget = State(initialValue: old?.isInBudget ?? false)
    }

    /// 지금 넣은 대로의 정기 결제. 금액이나 이름이 비었으면 `nil`.
    private var draft: RecurringPayment? { payment(named: name) }

    private func payment(named name: String) -> RecurringPayment? {
        RecurringPayment(
            id: old?.id ?? UUID(), name: name, money: input.money, day: day,
            isInBudget: isInBudget, today: model.today)
    }

    /// 처음 적을 날과, 생활비에 어떻게 넣는지.
    private var note: String {
        let first = payment(named: "정기 결제").map { model.firstDay(of: $0).text(today: model.today) }
        let start = first.map { "\($0)부터 적어요. " } ?? ""
        return start
            + (isInBudget
                ? "그날 쓴 돈에 들어가요."
                : "기록만 남기고, 생활비와 캐릭터는 그대로예요.")
    }

    /// 생활비에서 새로 나가게 된 돈인지. 그러면 생활비에 이미 넣어 두었는지 물어야 한다.
    private var isNewInBudget: Bool {
        isInBudget && old?.isInBudget != true && model.status != nil
    }

    private var amount: Int? { model.inLedgerCurrency(input.money) }

    var body: some View {
        AmountScreen(
            title: old == nil ? "정기 결제 추가" : "정기 결제 고치기", label: "매달 나가는 돈",
            saveTitle: "정기 결제 저장", companion: model.companion, input: $input,
            save: {
                isTyping = false
                if isNewInBudget { asksBudget = true } else { save(raisesBudget: false) }
            },
            delete: old == nil
                ? nil
                : {
                    isTyping = false
                    asksDelete = true
                },
            conversion: model.conversion(
                of: input, on: model.today, verb: "적어요", withoutRate: "저장해 두면 받은 뒤에 넣어요"),
            pickCurrency: { input.change(to: $0) }, canSave: draft != nil
        ) {
            VStack(alignment: .leading, spacing: Spacing.near) {
                TextBox(
                    label: "이름", placeholder: "영상 구독, 음악, 헬스장", text: $name, isTyping: $isTyping)
                DayBox(day: $day)
                ChoiceBox(
                    name: "생활비에서 나가는지", picked: $isInBudget, choices: [false, true],
                    title: { $0 ? "생활비에서" : "생활비와 따로" })
                Text(note)
                    .typeStyle(.caption)
                    .foregroundStyle(Palette.caption)
            }
        }
        .task(id: model.rateRequest(for: input, on: model.today)) {
            if let request = model.rateRequest(for: input, on: model.today) {
                await model.receiveRate(request)
            }
        }
        .alert("한 달 생활비를 정할 때 이 돈도 넣었나요?", isPresented: $asksBudget) {
            Button("넣었어요") { save(raisesBudget: false) }
            Button(amount.map { "뺐어요, \($0.text(model.currency)) 늘리기" } ?? "뺐어요") {
                save(raisesBudget: amount != nil)
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text(
                amount == nil
                    ? "환율을 아직 못 받았어요. 빼고 정했다면 저장한 뒤에 한 달 생활비를 직접 늘려 주세요."
                    : "빼고 정했다면 생활비를 그만큼 늘려서, 이 돈 때문에 생활비가 모자라지 않게 해요.")
        }
        .alert("이 정기 결제를 삭제할까요?", isPresented: $asksDelete) {
            Button("삭제", role: .destructive, action: delete)
            Button("취소", role: .cancel) {}
        } message: {
            Text(
                "앞으로 적지 않아요. 지난 기록은 그대로 남아요."
                    + (old?.isInBudget == true ? " 한 달 생활비도 그대로라, 줄이려면 직접 고쳐 주세요." : ""))
        }
        .saveFailedAlert(isPresented: $saveFailed)
    }

    private func save(raisesBudget: Bool) {
        guard let draft else { return }
        finish { try model.setRecurring(draft, raisesBudget: raisesBudget) }
    }

    private func delete() {
        guard let old else { return }
        finish { try model.removeRecurring(old.id) }
    }

    private func finish(_ change: () throws -> Void) {
        do {
            try change()
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}

/// 매달 며칠인지 고르는 칸.
private struct DayBox: View {
    @Binding var day: Int

    var body: some View {
        HStack(spacing: Spacing.near) {
            Text("날짜")
                .typeStyle(.body)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Menu {
                Picker("날짜", selection: $day) {
                    ForEach(1...RecurringPayment.lastDay, id: \.self) {
                        Text(monthlyDayText($0)).tag($0)
                    }
                }
            } label: {
                Text("매달 \(monthlyDayText(day))")
                    .typeStyle(.body)
                    .amountFits()
                    .foregroundStyle(Palette.text)
                    .padding(.horizontal, Spacing.blocks)
                    .padding(.vertical, Spacing.pillPadding)
                    .background(Palette.pill, in: Capsule())
                    .frame(minHeight: Size.touch)
                    .contentShape(Rectangle())
            }
            .menuOrder(.fixed)
            .buttonStyle(.plain)
            .accessibilityLabel("날짜, 매달 \(monthlyDayText(day))")
        }
        .padding(.leading, Spacing.box)
        .padding(.trailing, Spacing.pillSide)
        .entryBox()
    }
}
