import SwiftUI
import WalletCore

/// 홈 위에 여는 화면.
enum HomeCover: Identifiable {
    case beforeBuy, addPayment

    var id: Self { self }
}

struct HomeView: View {
    let model: WalletModel
    let player: ScenePlayer
    let opening: Opening
    /// 캐릭터 고르기가 홈을 덮고 있는지.
    let isCovered: Bool
    let pickCompanion: () -> Void
    let setBudget: () -> Void

    @State private var cover: HomeCover?
    /// "사기 전에 확인"에서 "생활비 정하기"를 눌렀는지. 그 화면이 다 닫힌 뒤에 연다.
    @State private var opensBudgetNext = false
    @State private var createsGoal: Bool
    @State private var showsGoal: Bool
    /// 용도를 적거나 고치려고 누른 기록.
    @State private var record: Ledger.Entry?
    /// 내역이나 설정을 보는 동안에는 `false`.
    @State private var isOnScreen = false
    /// 시트가 장면을 덮고 상태 표시줄까지 올라왔는지.
    @State private var sceneIsCovered = false
    /// 시트가 장면을 하나도 안 보이게 다 덮었는지.
    @State private var sceneIsGone = false
    /// 지금 보여주는 "오늘 쓸 수 있는 돈". 다른 화면이 덮고 있는 동안에는 바꾸지 않아서, 닫은 뒤에 굴러가는 것이 보인다.
    @State private var money: ShownMoney?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        model: WalletModel, player: ScenePlayer, opening: Opening, isCovered: Bool,
        pickCompanion: @escaping () -> Void, setBudget: @escaping () -> Void
    ) {
        self.model = model
        self.player = player
        self.opening = opening
        self.isCovered = isCovered
        self.pickCompanion = pickCompanion
        self.setBudget = setBudget
        _cover = State(initialValue: opening.cover)
        _createsGoal = State(initialValue: opening.createsGoal)
        _showsGoal = State(initialValue: opening.showsGoal)
        _money = State(initialValue: ShownMoney(model))
    }

    var body: some View {
        ScrollView {
            ZStack(alignment: .top) {
                scene
                    // 장면은 제자리에 있고, 시트가 위로 올라와 덮는다.
                    .visualEffect { content, proxy in
                        content.offset(y: -proxy.frame(in: .scrollView).minY)
                    }
                VStack(spacing: 0) {
                    Color.clear
                        .frame(height: SceneMetrics.sheetStart)
                        .allowsHitTesting(false)
                    sheet
                }
            }
        }
        .defaultScrollAnchor(opening.isAtBottom ? .bottom : .top)
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) {
            $0.contentOffset.y > SceneMetrics.sheetStart - SceneMetrics.bubbleTop
        } action: {
            sceneIsCovered = $1
        }
        .onScrollGeometryChange(for: Bool.self) {
            $0.contentOffset.y >= SceneMetrics.sheetStart + Radius.sheet
        } action: {
            sceneIsGone = $1
        }
        // iOS가 위쪽에 넣는 흐림 효과는 도트를 뭉갠다. 글자가 상태 표시줄 밑을 지날 때만 켠다.
        .scrollEdgeEffectHidden(!sceneIsCovered, for: .top)
        .ignoresSafeArea(edges: .top)
        .background(Palette.background)
        .fullScreenCover(item: $cover) {
            if opensBudgetNext {
                opensBudgetNext = false
                setBudget()
            }
        } content: {
            switch $0 {
            case .beforeBuy:
                BeforeBuyView(
                    model: model, player: player,
                    input: opening.amount ?? AmountInput(model.currency)
                ) {
                    opensBudgetNext = true
                }
            case .addPayment:
                AddPaymentView(model: model, input: opening.amount)
            }
        }
        .goalScreens(model: model, isCreating: $createsGoal, isShown: $showsGoal)
        .sheet(item: $record) { PurposeSheet(model: model, entry: $0) }
        // 다른 화면이 열려 있는 동안에는 바꾸지 않는다. 닫거나 돌아오면 여기서 지금 단계로 간다.
        .onAppear {
            isOnScreen = true
            showShape()
        }
        .onDisappear { isOnScreen = false }
        .onChange(of: cause) { showShape() }
    }

    /// 이 중 하나라도 바뀌면 캐릭터와 금액을 다시 맞춘다.
    private struct Cause: Equatable {
        let cover: HomeCover?
        let record: Ledger.Entry?
        let createsGoal: Bool
        let shape: WalletShape
        let money: ShownMoney?
        let scenePhase: ScenePhase
    }

    private var cause: Cause {
        Cause(
            cover: cover, record: record, createsGoal: createsGoal, shape: model.shape,
            money: ShownMoney(model), scenePhase: scenePhase)
    }

    /// 캐릭터와 금액을 지금 상태로 옮긴다.
    private func showShape() {
        guard isOnScreen, cover == nil, record == nil, !createsGoal else { return }
        player.show(model.shape, after: SceneMotion.homeWait)
        showMoney()
        // 뒤에서 켜졌을 때는 아직 사용자가 본 것이 아니다.
        if scenePhase == .active { model.rememberShown() }
    }

    private func showMoney() {
        let next = ShownMoney(model)
        guard next != money else { return }
        // 처음 정했거나 가계부 통화가 바뀌었으면 이어지는 숫자가 아니다.
        let rolls = !reduceMotion && money?.currency == next?.currency
        let roll = Animation.snappy(duration: SceneMetrics.amountRoll).delay(SceneMetrics.amountWait)
        withAnimation(rolls ? roll : nil) { money = next }
    }

    private var scene: some View {
        SceneView(
            player: player,
            isShown: cover == nil && !createsGoal && !isCovered && !sceneIsGone
        )
        .overlay(alignment: .topTrailing) {
            SceneButton(
                "캐릭터 바꾸기", systemImage: "arrow.right.arrow.left", action: pickCompanion)
        }
    }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let money = money ?? ShownMoney(model) {
                TodayMoney(money: money)
            } else {
                SetBudgetPrompt(companion: model.companion, action: setBudget)
            }
            HStack(spacing: Spacing.near) {
                // 생활비를 정하기 전에는 "생활비 정하기"가 가장 눈에 띄어야 한다.
                HomeButton(
                    "사기 전에 확인", style: model.status == nil ? .secondary : .main(model.companion)
                ) {
                    model.refreshNow()
                    cover = .beforeBuy
                }
                HomeButton("직접 입력", style: .secondary) {
                    model.refreshNow()
                    cover = .addPayment
                }
            }
            .padding(.top, Spacing.aboveButtons)
            if let status = model.status {
                MonthBudget(
                    status: status, currency: model.currency,
                    title: "\(model.cycle.text(today: model.today)) 생활비", daysLeft: model.daysLeft,
                    goal: model.goalProgress
                ) {
                    if model.plan.goal == nil { createsGoal = true } else { showsGoal = true }
                }
                .padding(.top, Spacing.blocks)
            }
            daySection("오늘", model.today)
            daySection("어제", model.today.yesterday)
        }
        .padding(.top, Spacing.sheetTop)
        .padding(.horizontal, Spacing.screen)
        .padding(.bottom, Spacing.listEnd)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sceneSheet()
    }

    private func daySection(_ title: String, _ day: Day) -> some View {
        DaySection(
            title: title, total: model.ledger.spent(on: day), payments: model.payments(on: day),
            currency: model.currency, companion: model.companion
        ) {
            record = $0
        }
        .padding(.top, Spacing.sections)
    }
}

// MARK: 오늘 쓸 수 있는 돈

/// 홈이 한꺼번에 바꿔 보여줄 것.
private struct ShownMoney: Equatable {
    let status: BudgetStatus
    let currency: Currency
    let isLastDay: Bool

    /// 생활비를 아직 정하지 않았으면 `nil`.
    @MainActor init?(_ model: WalletModel) {
        guard let status = model.status else { return nil }
        self.status = status
        currency = model.currency
        isLastDay = model.daysLeft == 1
    }
}

private struct TodayMoney: View {
    let money: ShownMoney

    @Environment(\.legibilityWeight) private var legibilityWeight

    private var status: BudgetStatus { money.status }
    private var currency: Currency { money.currency }
    private var isOver: Bool { status.overspentToday > 0 }

    /// 많이 남았을수록 굵다. 아이폰에서 "볼드체 텍스트"를 켰으면 가늘게 하지 않는다.
    private var weight: Font.Weight {
        let weight = status.walletShape.amountWeight
        return legibilityWeight == .bold && weight != .heavy ? .bold : weight
    }

    private var amount: Text {
        isOver ? .over(status.overspentToday.text(currency)) : Text(status.leftToday.text(currency))
    }

    private var explanation: String {
        guard isOver else {
            return
                "오늘 몫 \(status.todayShare.text(currency))에서 \(status.spentToday.text(currency)) 썼어요"
        }
        return money.isLastDay ? "내일 새 생활비로 다시 시작해요" : "내일 아침에 남은 생활비를 다시 나눠요"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            Text(isOver ? "오늘 몫을 넘었어요" : "오늘 쓸 수 있는 돈")
                .typeStyle(.body)
                .foregroundStyle(Palette.secondaryText)
            amount
                // 숫자가 굴러갈 방향을 정할 때만 쓴다. 금액 계산에는 쓰지 않는다.
                .contentTransition(.numericText(value: Double(status.leftToday)))
                .typeStyle(TypeStyle.hero.with(weight))
                .amountFits()
                .foregroundStyle(Palette.text)
            Text.sentence(explanation)
                .typeStyle(.note)
                .foregroundStyle(Palette.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: 버튼

private struct HomeButton: View {
    enum Style {
        case main(Companion), secondary

        var background: Color {
            switch self {
            case .main(let companion): companion.accent
            case .secondary: Palette.softSurface
            }
        }

        var text: Color {
            switch self {
            case .main: Palette.onAccent
            case .secondary: Palette.text
            }
        }
    }

    let title: String
    let style: Style
    let action: () -> Void

    init(_ title: String, style: Style, action: @escaping () -> Void) {
        self.title = title
        self.style = style
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .typeStyle(.button)
                .amountFits()
                .foregroundStyle(style.text)
                .padding(.horizontal, Spacing.near)
                .frame(maxWidth: .infinity, minHeight: Size.homeButton)
                .background(style.background, in: RoundedRectangle(cornerRadius: Radius.box, style: .circular))
        }
        .buttonStyle(.plain)
    }
}

// MARK: 이번 달 생활비

private struct MonthBudget: View {
    let status: BudgetStatus
    let currency: Currency
    /// "12월 생활비"
    let title: String
    let daysLeft: Int
    let goal: GoalProgress?
    /// 목표가 있으면 목표 화면을, 없으면 만드는 화면을 연다.
    let openGoal: () -> Void

    private var left: Text {
        status.leftThisMonth < 0
            ? .over((-status.leftThisMonth).text(currency))
            : Text(verbatim: "\(status.leftThisMonth.text(currency)) 남음")
    }

    /// 막대 길이. 그릴 때만 쓰는 비율이고 금액 계산에는 쓰지 않는다.
    private var leftRatio: CGFloat {
        guard status.monthlyBudget > 0, status.leftThisMonth > 0 else { return 0 }
        return CGFloat(status.leftThisMonth) / CGFloat(status.monthlyBudget)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.near) {
            // 목표 줄의 여백을 줄인 만큼 설명이 잘리지 않게 한다.
            budget.fixedSize(horizontal: false, vertical: true)
            GoalLine(goal: goal, currency: currency, open: openGoal)
                // 누르는 자리는 넓히고, 글자는 상자의 여백에 맞춘다.
                .padding(.bottom, -Spacing.near)
        }
        .padding(Spacing.box)
        .background(Palette.softSurface, in: RoundedRectangle(cornerRadius: Radius.box, style: .circular))
    }

    private var budget: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title)
                    .typeStyle(.note)
                    .amountFits()
                    .foregroundStyle(Palette.secondaryText)
                Spacer(minLength: Spacing.near)
                left
                    .typeStyle(.rowAmount)
                    .amountFits()
                    .foregroundStyle(Palette.text)
            }
            RatioBar(ratio: leftRatio)
                .padding(.top, Spacing.aboveBar)
            Text.sentence(
                "\(status.monthlyBudget.text(currency)) 중 \(status.spentThisMonth.text(currency)) 썼고, 오늘 포함 \(daysLeft)일 남았어요"
            )
            .typeStyle(.caption)
            .foregroundStyle(Palette.caption)
            .padding(.top, Spacing.near)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 생활비 상자 맨 아래의 목표 한 줄.
private struct GoalLine: View {
    let goal: GoalProgress?
    let currency: Currency
    let open: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: open) {
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 0) {
                        title
                        value
                    }
                } else {
                    HStack(spacing: Spacing.box) {
                        title.lineLimit(1)
                        Spacer(minLength: 0)
                        // 이름이 길면 이름을 줄이고 금액은 다 보여준다.
                        value.layoutPriority(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: Size.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var title: some View {
        Text(goal?.goal.name ?? "돈을 모으고 있나요?")
            .typeStyle(.small)
            .foregroundStyle(Palette.secondaryText)
    }

    private var value: some View {
        HStack(spacing: Spacing.tight) {
            if let goal, !goal.isLate, goal.left > 0 {
                Text("\(goal.goal.amount.text(currency)) 중")
                    .typeStyle(.note)
                    .foregroundStyle(Palette.caption)
            }
            Text(strong)
                .typeStyle(.smallStrong)
                .foregroundStyle(Palette.text)
        }
        .amountFits()
    }

    private var strong: String {
        guard let goal else { return "목표 만들기" }
        if goal.isLate { return "날짜 다시 정하기" }
        return goal.left == 0 ? "다 모았어요" : goal.saved.text(currency)
    }
}
