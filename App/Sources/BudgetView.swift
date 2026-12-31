import SwiftUI
import WalletCore

/// 고칠 생활비.
enum BudgetEdit: Identifiable {
    case monthly
    /// 기간 중간에 시작했거나 시작일을 바꾼 기간의, 마지막 날까지 쓸 돈.
    case firstMonth

    var id: Self { self }
}

/// 생활비 정하기. 기간 중간에 처음 정하면 그 기간의 마지막 날까지 쓸 돈을 이어서 묻는다(SPEC.md 3번).
struct BudgetView: View {
    let model: WalletModel
    @State var edit: BudgetEdit
    @State var input: AmountInput

    /// 이어서 묻는 동안 들고 있는 한 달 생활비. 두 번째 금액까지 받은 뒤 함께 저장한다.
    @State private var monthly: Int?
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss

    private var asksFirstMonthNext: Bool {
        edit == .monthly && model.plan.asksFirstMonth(today: model.today)
    }

    private var label: String {
        switch edit {
        case .monthly: "한 달에 쓸 돈"
        case .firstMonth:
            "\((special?.start ?? model.today).text(today: model.today))부터 \(lastDayText)까지 쓸 돈"
        }
    }

    /// 이번 기간에 한 달 생활비 대신 따로 정해 둔 금액.
    private var special: BudgetPlan.Period? { model.plan.firstMonth(on: model.today) }

    /// "12월 말일", "12월 24일"
    private var lastDayText: String {
        let end = model.cycle.end
        return end == end.lastOfMonth ? "\(end.month)월 말일" : "\(end.month)월 \(end.day)일"
    }

    private var notes: [String] {
        let next = model.plan.cycle(after: model.cycle)
        // 달력의 한 달이면 달 이름으로 부른다.
        let thisMonth = model.cycle.isCalendarMonth ? "\(model.today.month)월" : "이번 기간"
        let nextMonth =
            next.isCalendarMonth ? "\(next.start.month)월" : "\(next.start.month)월 \(next.start.day)일"
        switch edit {
        case .monthly:
            var notes = [
                model.plan.recurring.contains(where: \.isInBudget)
                    ? "월세, 휴대폰 요금처럼 따로 내는 돈은 빼고, 생활비에서 나가는 정기 결제는 넣어서 적어주세요"
                    : "월세, 휴대폰 요금, 구독료를 빼고 남는 돈을 적어주세요"
            ]
            if special != nil {
                notes.append(
                    "\(nextMonth)부터 이 금액으로 계산해요. \(thisMonth)은 \"\(model.cycle.endText)까지 쓸 돈\"으로 계산해요")
            }
            return notes
        case .firstMonth:
            if let special, special.start == model.cycle.start {
                return [
                    "생활비 시작일을 바꿔서 이번 기간만 따로 계산해요. \(nextMonth)부터는 한 달 생활비로 계산해요",
                    "\(special.start.month)월 \(special.start.day)일부터 이미 쓴 돈도 넣은 금액이에요",
                ]
            }
            var notes = ["\(thisMonth)은 이미 시작해서 따로 물어봐요. \(nextMonth)부터는 한 달 생활비로 계산해요"]
            let spentToday = model.ledger.spent(on: model.today)
            if special == nil, spentToday > 0 {
                notes.append("오늘 이미 쓴 \(spentToday.text(model.currency))도 넣어서 적어주세요")
            }
            return notes
        }
    }

    var body: some View {
        AmountScreen(
            title: "한 달 생활비", label: label, saveTitle: asksFirstMonthNext ? "다음" : "생활비 저장",
            companion: model.companion, input: $input, save: save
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
        if asksFirstMonthNext {
            monthly = input.amount
            input = AmountInput(model.currency)
            edit = .firstMonth
            return
        }
        do {
            switch edit {
            case .monthly: try model.setBudget(monthly: input.amount, firstMonth: nil)
            case .firstMonth: try model.setBudget(monthly: monthly, firstMonth: input.amount)
            }
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}

/// 생활비를 아직 정하지 않았을 때의 안내.
struct SetBudgetPrompt: View {
    let companion: Companion
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.blocks) {
            Text("한 달 생활비를 먼저 정해 주세요")
                .typeStyle(.rowTitle)
                .foregroundStyle(Palette.text)
            Button(action: action) {
                Text("생활비 정하기")
                    .typeStyle(.button)
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, Spacing.smallButton)
                    .frame(minHeight: Size.touch)
                    .background(
                        companion.accent,
                        in: RoundedRectangle(cornerRadius: Radius.box, style: .circular))
            }
            .buttonStyle(.plain)
        }
    }
}
