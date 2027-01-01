import SwiftUI
import WalletCore

/// 목표 만들기와 고치기. 모을 돈, 이름, 언제까지를 정한다. 목표가 있으면 그 목표를 고친다.
struct GoalEditView: View {
    /// 이번 달을 포함해 고를 수 있는 달 수와, 처음에 골라 두는 달 수.
    private static let maxMonths = 36
    private static let usualMonths = 4

    let model: WalletModel
    /// 고치는 목표. 새로 만들 때는 `nil`.
    private let goal: Goal?

    @State private var input: AmountInput
    @State private var name: String
    @State private var until: Day
    @State private var asksDelete = false
    @State private var saveFailed = false
    @FocusState private var isTyping: Bool
    @Environment(\.dismiss) private var dismiss

    init(model: WalletModel) {
        self.model = model
        let goal = model.plan.goal
        self.goal = goal
        let thisMonth = model.plan.firstGoalMonth(today: model.today)
        _input = State(
            initialValue: goal.map {
                AmountInput(Money($0.amount, model.currency), maxDigits: Goal.maxDigits)
            } ?? AmountInput(model.currency, maxDigits: Goal.maxDigits))
        _name = State(initialValue: goal?.name ?? "")
        // 정한 달이 지난 목표는 이번 달부터 다시 고른다.
        _until = State(
            initialValue: goal.map { max($0.until, thisMonth) }
                ?? thisMonth.adding(months: Self.usualMonths - 1))
    }

    /// 지금 넣은 대로의 목표. 이름을 적기 전에도 하루에 덜 쓸 돈을 보여주려고 임시 이름을 넣는다.
    private var draft: Goal? {
        Goal(
            name: hasName ? name : "목표", amount: input.amount, start: goal?.start ?? model.today,
            until: until)
    }

    private var hasName: Bool { !name.allSatisfy(\.isWhitespace) }

    private var canSave: Bool { hasName && draft.map { model.canSet($0) } == true }

    var body: some View {
        AmountScreen(
            title: goal == nil ? "목표 만들기" : "목표 고치기", label: "모을 돈", saveTitle: "목표 저장",
            icon: .suitcase, input: $input, save: { save(draft) },
            delete: goal == nil
                ? nil
                : {
                    isTyping = false
                    asksDelete = true
                },
            canSave: canSave, detailsHeight: Size.goalDetails
        ) {
            VStack(alignment: .leading, spacing: Spacing.near) {
                TextBox(
                    label: "이름", placeholder: "여행, 노트북, 비상금", labelWidth: Size.fieldLabel,
                    text: $name, isTyping: $isTyping)
                untilBox
                if let draft { result(draft) }
            }
        }
        .alert("이 목표를 삭제할까요?", isPresented: $asksDelete) {
            Button("삭제", role: .destructive) { save(nil) }
            Button("취소", role: .cancel) {}
        } message: {
            Text("오늘 쓸 수 있는 돈이 원래대로 돌아와요. 기록은 지우지 않아요.")
        }
        .saveFailedAlert(isPresented: $saveFailed)
    }

    // MARK: 언제까지

    private var untilBox: some View {
        // 한 줄에 다 들어가지 않으면 달을 아랫줄로 내린다.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.near) {
                untilLabel
                Spacer(minLength: 0)
                untilPicker
            }
            VStack(alignment: .leading, spacing: 0) {
                untilLabel
                untilPicker
            }
            .padding(.vertical, Spacing.near)
        }
        .padding(.leading, Spacing.panelSide)
        .padding(.trailing, Spacing.tight)
        .entryBox()
    }

    private var untilLabel: some View {
        Text("언제까지")
            .typeStyle(.label)
            .foregroundStyle(Palette.secondaryText)
            .accessibilityHidden(true)
    }

    private var untilPicker: some View {
        let thisMonth = model.plan.firstGoalMonth(today: model.today)
        let last = thisMonth.adding(months: Self.maxMonths - 1)
        return HStack(spacing: 0) {
            ArrowButton(
                icon: "chevron.left", name: "한 달 앞으로",
                action: until > thisMonth ? { until = until.previousMonth } : nil)
            Text(until.yearMonthText)
                .typeStyle(.rowTitle)
                // "2026년 12월"처럼 긴 달이 잘리지 않게 한다.
                .fixedSize()
                .foregroundStyle(Palette.text)
                .frame(minWidth: Size.goalMonth)
                .accessibilityLabel("언제까지 \(until.yearMonthText)")
            ArrowButton(
                icon: "chevron.right", name: "한 달 뒤로",
                action: until < last ? { until = until.nextMonth } : nil)
        }
    }

    // MARK: 결과

    @ViewBuilder private func result(_ draft: Goal) -> some View {
        if let progress = model.progress(of: draft) {
            Group {
                if !model.canSet(draft) {
                    plain("\(model.cycle.nowText) 남은 생활비보다 많아요.\n금액을 줄이거나 날짜를 늦춰 주세요.")
                } else if progress.left == 0 {
                    plain("이미 다 모은 금액이에요.")
                } else {
                    VStack(alignment: .leading, spacing: Spacing.lines) {
                        Text.sentence(progress.paceText(model.currency))
                            .typeStyle(.section)
                            .foregroundStyle(Palette.text)
                            .contentTransition(.numericText())
                            .glides(Motion.number, value: progress.paceText(model.currency))
                        Text(
                            progress.exceedsBudget
                                ? "금액을 줄이거나 날짜를 늦출 수 있어요" : "오늘 쓸 수 있는 돈에서 그만큼 미리 빼 둘게요"
                        )
                        .typeStyle(.note)
                        .foregroundStyle(Palette.secondaryText)
                    }
                }
            }
            .padding(.top, Spacing.near)
            .padding(.horizontal, Spacing.textSide)
            .accessibilityElement(children: .combine)
        }
    }

    private func plain(_ text: String) -> some View {
        Text(text)
            .typeStyle(.rowTitle)
            .foregroundStyle(Palette.text)
    }

    /// `nil`이면 목표를 지운다.
    private func save(_ new: Goal?) {
        do {
            try model.setGoal(new)
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}
