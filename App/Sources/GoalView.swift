import SwiftUI
import WalletCore

/// 목표를 얼마나 모았는지. 홈과 설정에서 밀어서 연다.
struct GoalView: View {
    let model: WalletModel

    @State private var isEditing = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            if let progress = model.goalProgress {
                GoalDetails(
                    progress: progress, currency: model.currency, today: model.today,
                    thisCycle: model.cycle.nowText
                ) {
                    isEditing = true
                }
            }
        }
        .background(Palette.background)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("고치기") { isEditing = true }
            }
        }
        .fullScreenCover(isPresented: $isEditing) {
            // 목표를 지웠으면 보여줄 것이 없다.
            if model.plan.goal == nil { dismiss() }
        } content: {
            GoalEditView(model: model)
        }
    }
}

private struct GoalDetails: View {
    let progress: GoalProgress
    let currency: Currency
    let today: Day
    /// "이번 달", "이번 기간"
    let thisCycle: String
    let edit: () -> Void

    private var goal: Goal { progress.goal }

    private var summary: String {
        let amount = goal.amount.text(currency)
        return progress.left == 0
            ? "\(amount)\(currency.particle("을", "를")) 다 모았어요"
            : "\(amount)까지 \(progress.left.text(currency)) 남았어요"
    }

    /// 이번 달에 어떻게 하면 되는지. 다 모았으면 할 말이 없다.
    private var advice: (title: String, note: String)? {
        if progress.isLate {
            return (
                "\(goal.until.yearMonthText)까지 다 모으지 못했어요",
                "지금은 오늘 쓸 수 있는 돈에서 빼지 않아요.\n날짜를 늦추면 다시 나눠서 모을 수 있어요."
            )
        }
        guard progress.left > 0 else { return nil }
        let share =
            "\(thisCycle)에 모을 돈은 \(progress.toSaveThisMonth.text(currency))\(currency.particle("이에요", "예요"))."
        return (
            progress.paceText(currency),
            progress.exceedsBudget
                ? "\(share)\n금액을 줄이거나 날짜를 늦출 수 있어요."
                : "\(share)\n홈의 “오늘 쓸 수 있는 돈”은 이미 그만큼 뺀 금액이에요."
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.goalSections) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: Spacing.tight) {
                    Text(goal.name)
                        .typeStyle(.section)
                        .foregroundStyle(Palette.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(progress.saved.text(currency))
                        .typeStyle(.amount)
                        .amountFits()
                        .foregroundStyle(Palette.text)
                    Text.sentence(summary)
                        .typeStyle(.note)
                        .foregroundStyle(Palette.secondaryText)
                }
                RatioBar(ratio: CGFloat(progress.percent) / 100)
                    .padding(.top, Spacing.aboveButtons)
                HStack {
                    Text("\(progress.percent)%")
                    Spacer(minLength: Spacing.near)
                    Text("\(goal.until.yearMonthText)까지")
                }
                .typeStyle(.caption)
                .foregroundStyle(Palette.caption)
                .padding(.top, Spacing.near)
            }
            .accessibilityElement(children: .combine)
            if let advice {
                VStack(alignment: .leading, spacing: Spacing.tight) {
                    Text.sentence(advice.title)
                        .typeStyle(.section)
                        .foregroundStyle(Palette.text)
                        .accessibilityAddTraits(.isHeader)
                    Text.sentence(advice.note)
                        .typeStyle(.note)
                        .foregroundStyle(Palette.secondaryText)
                    if progress.isLate {
                        Button(action: edit) {
                            Text("날짜 늦추기")
                                .typeStyle(.button)
                                .foregroundStyle(Palette.text)
                                .padding(.horizontal, Spacing.smallButton)
                                .frame(minHeight: Size.touch)
                                .background(
                                    Palette.softSurface,
                                    in: RoundedRectangle(
                                        cornerRadius: Radius.box, style: .circular))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, Spacing.near)
                    }
                }
            }
            VStack(alignment: .leading, spacing: Spacing.blocks) {
                Text("매달 남긴 생활비")
                    .typeStyle(.section)
                    .foregroundStyle(Palette.text)
                    .accessibilityAddTraits(.isHeader)
                if !progress.months.isEmpty {
                    VStack(spacing: Spacing.rowPadding) {
                        ForEach(progress.months, id: \.cycle) { month in
                            HStack(spacing: Spacing.near) {
                                Text(month.cycle.text(today: today))
                                    .typeStyle(.rowTitle)
                                Spacer(minLength: 0)
                                Text(month.saved.text(currency))
                                    .typeStyle(.rowAmount)
                                    .amountFits()
                            }
                            .foregroundStyle(Palette.text)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                Text("\(thisCycle == "이번 달" ? "한 달" : "기간")이 끝나면 남은 생활비를 모은 돈으로 세어요.\n앱이 실제 돈을 옮기지는 않아요.")
                    .typeStyle(.caption)
                    .foregroundStyle(Palette.caption)
            }
        }
        .padding(.top, Spacing.blocks)
        .padding(.horizontal, Spacing.screen)
        .padding(.bottom, Spacing.listEnd)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension GoalProgress {
    /// "하루 790엔씩 덜 쓰면 돼요"
    func paceText(_ currency: Currency) -> String {
        if exceedsBudget { return "남은 생활비로는 모자라요" }
        return lessPerDay > 0
            ? "하루 \(lessPerDay.text(currency))씩 덜 쓰면 돼요" : "하루에 덜 쓸 돈이 거의 없어요"
    }
}

// MARK: 여는 길

extension View {
    /// 목표를 만드는 화면과 목표 화면을 연다. 홈과 설정이 같이 쓴다. `NavigationStack` 안에 있어야 한다.
    func goalScreens(model: WalletModel, isCreating: Binding<Bool>, isShown: Binding<Bool>)
        -> some View
    {
        modifier(GoalScreens(model: model, isCreating: isCreating, isShown: isShown))
    }
}

private struct GoalScreens: ViewModifier {
    let model: WalletModel
    @Binding var isCreating: Bool
    @Binding var isShown: Bool

    func body(content: Content) -> some View {
        content
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $isShown) { GoalView(model: model) }
            .fullScreenCover(isPresented: $isCreating) {
                // 저장하지 않고 닫았으면 목표가 아직 없다.
                if model.plan.goal != nil { isShown = true }
            } content: {
                GoalEditView(model: model)
            }
    }
}
