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
                    thisCycle: model.cycle.nowText)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                isEditing = true
            } label: {
                SecondaryLabel(title: "목표 고치기", height: Size.bigButton)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.near)
        }
        .background { PageBackground() }
        .statusBar(isOnBrightScene: false)
        .pageTitle("목표")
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

    @Environment(\.dynamicTypeSize) private var typeSize

    private var goal: Goal { progress.goal }

    private var summary: String {
        let amount = goal.amount.text(currency)
        return progress.left == 0
            ? "\(amount)\(currency.particle("을", "를")) 다 모았어요"
            : "\(amount)까지 \(progress.left.text(currency)) 남았어요"
    }

    /// 늦었거나 생활비로 모자랄 때, 어떻게 하면 되는지.
    private var advice: (title: String, note: String)? {
        if progress.isLate {
            return (
                "\(goal.until.yearMonthText)까지 다 모으지 못했어요",
                "지금은 오늘 쓸 수 있는 돈에서 빼지 않아요.\n날짜를 늦추면 다시 나눠서 모을 수 있어요."
            )
        }
        guard progress.left > 0, progress.exceedsBudget else { return nil }
        return (progress.paceText(currency), "금액을 줄이거나 날짜를 늦출 수 있어요.")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sections) {
            CardStack {
                card
            } back: {
                BackCardRow(title: "언제까지") {
                    Text(goal.until.yearMonthText).typeStyle(.rowAmount).amountFits()
                }
                .frame(minHeight: Size.backRow)
                .backCard()
                .accessibilityElement(children: .combine)
            }
            if let advice {
                VStack(alignment: .leading, spacing: Spacing.tight) {
                    Text.sentence(advice.title)
                        .typeStyle(.section)
                        .foregroundStyle(Palette.text)
                        .accessibilityAddTraits(.isHeader)
                    Text.sentence(advice.note)
                        .typeStyle(.note)
                        .foregroundStyle(Palette.secondaryText)
                }
                .panel()
            }
            if !progress.isLate, progress.left > 0 {
                PanelRows {
                    ValueRow(
                        title: "\(thisCycle)에 모을 돈",
                        amount: progress.toSaveThisMonth.text(currency))
                    PanelLine()
                    ValueRow(title: "하루에 덜 쓸 돈", amount: progress.lessPerDay.text(currency))
                }
            }
            if !progress.months.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.near) {
                    Text("매달 남긴 생활비")
                        .typeStyle(.rowTitle)
                        .foregroundStyle(Palette.text)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, Spacing.textSide)
                    PanelRows {
                        ForEach(progress.months, id: \.cycle) { month in
                            if month.cycle != progress.months.first?.cycle { PanelLine() }
                            ValueRow(
                                title: month.cycle.text(today: today),
                                amount: month.saved.text(currency))
                        }
                    }
                }
            }
            Text(
                "\(thisCycle == "이번 달" ? "한 달" : "기간")이 끝나면 남은 생활비를 모은 돈으로 세어요.\n앱이 실제 돈을 옮기지는 않아요."
            )
            .typeStyle(.note)
            .foregroundStyle(Palette.secondaryText)
            .padding(.horizontal, Spacing.textSide)
        }
        .padding(.top, Spacing.near)
        .padding(.horizontal, Spacing.screen)
        .padding(.bottom, Spacing.listEnd)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: Spacing.blocks) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(goal.name)
                        .typeStyle(.label)
                        .foregroundStyle(Palette.cardText)
                    Amount(progress.saved.text(currency), style: .hero)
                }
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize {
                    IconView(icon: .suitcase, size: Size.cardIcon, isOnCard: true)
                }
            }
            RatioBar(ratio: CGFloat(progress.percent) / 100)
                .padding(.top, Spacing.rows)
            HStack(spacing: Spacing.near) {
                Text(
                    progress.left == 0 ? "다 모았어요" : "\(progress.left.text(currency)) 남았어요")
                Spacer(minLength: 0)
                Text("목표 \(goal.amount.text(currency))")
            }
            .typeStyle(.cardDetail)
            .amountFits()
            .foregroundStyle(Palette.cardDetail)
            .padding(.top, Spacing.underBar)
        }
        .waveCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(goal.name), \(progress.saved.text(currency)) 모았어요. \(summary), \(progress.percent)%")
    }
}

/// 이름과 금액 한 줄. 누를 수 없다.
struct ValueRow: View {
    let title: String
    let amount: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.near) {
                name
                Spacer(minLength: 0)
                value
            }
            VStack(alignment: .leading, spacing: 0) {
                name
                value
            }
        }
        .frame(maxWidth: .infinity, minHeight: Size.resultRow, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        Text(title)
            .typeStyle(.label)
            .foregroundStyle(Palette.value)
    }

    private var value: some View { Amount(amount, style: .rowAmount) }
}

extension View {
    /// 밀어서 여는 화면의 가운데 제목. 글꼴과 색을 다른 화면의 제목과 맞춘다.
    func pageTitle(_ title: String) -> some View {
        navigationBarTitleDisplayMode(.inline)
            .toolbarVisibility(.visible, for: .navigationBar)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .typeStyle(.bar)
                        .foregroundStyle(Palette.text)
                        .accessibilityAddTraits(.isHeader)
                }
            }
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
