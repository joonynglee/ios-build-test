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
    /// 카드가 상태 표시줄까지 올라왔는지.
    @State private var sceneIsCovered = false
    /// 장면이 화면 밖으로 다 나갔는지.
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
                    // 아래로 당기면 장면이 늘어나서 위쪽에 빈틈이 생기지 않는다.
                    .visualEffect { content, proxy in
                        let pull = max(0, proxy.frame(in: .scrollView).minY)
                        return
                            content
                            .scaleEffect(1 + pull / max(1, proxy.size.height), anchor: .top)
                            .offset(y: -pull)
                    }
                VStack(spacing: 0) {
                    Color.clear
                        .frame(height: layout.cardTop)
                        .allowsHitTesting(false)
                    cards
                }
            }
        }
        .defaultScrollAnchor(opening.isAtBottom ? .bottom : .top)
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) { [layout] in
            $0.contentOffset.y > layout.cardTop - SceneMetrics.statusBar
        } action: {
            sceneIsCovered = $1
        }
        .onScrollGeometryChange(for: Bool.self) { [layout] in
            $0.contentOffset.y >= layout.height
        } action: {
            sceneIsGone = $1
        }
        // iOS가 위쪽에 넣는 흐림 효과는 도트를 뭉갠다. 글자가 상태 표시줄 밑을 지날 때만 켠다.
        .scrollEdgeEffectHidden(!sceneIsCovered, for: .top)
        .ignoresSafeArea(edges: .top)
        .fadesUnderTabBar()
        .background { PageBackground() }
        .statusBar(
            isOnBrightScene: isOnScreen && !sceneIsCovered
                && model.companion.isSceneBright(player.shape))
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
                AddPaymentView(model: model, input: opening.amount) { day in
                    // 오늘과 어제 기록은 홈에 바로 나타난다. 더 앞의 날짜만 어디에 적었는지 알려준다.
                    if day < model.today.yesterday { model.tellSaved(on: day) }
                }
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
        withAnimation(rolls ? Motion.homeRoll : nil) { money = next }
    }

    private var layout: SceneLayout { model.companion.scene }

    private var scene: some View {
        SceneView(
            player: player,
            isShown: cover == nil && !createsGoal && !isCovered && !sceneIsGone,
            height: layout.height, bubbleTop: layout.bubbleTop, lift: layout.shift
        )
        .overlay(alignment: .topTrailing) {
            SceneButton(
                "캐릭터 바꾸기", systemImage: "arrow.right.arrow.left", top: layout.bubbleTop,
                action: pickCompanion)
        }
    }

    private var cards: some View {
        VStack(alignment: .leading, spacing: Spacing.blocks) {
            if let money = money ?? ShownMoney(model) {
                CardStack {
                    TodayMoney(money: money)
                } back: {
                    MonthBudget(
                        status: money.status, currency: money.currency,
                        title: "\(model.cycle.text(today: model.today)) 생활비",
                        daysLeft: model.daysLeft, tone: money.tone)
                }
            } else {
                SetBudgetPrompt(action: setBudget).waveCard()
            }
            HStack(spacing: Spacing.cards) {
                HomeButton(
                    // 생활비를 정하기 전에는 "생활비 정하기"가 가장 눈에 띄어야 한다.
                    title: "사기 전에 확인", isMain: model.status != nil
                ) {
                    model.refreshNow()
                    cover = .beforeBuy
                }
                HomeButton(title: "직접 입력", isMain: false) {
                    model.refreshNow()
                    cover = .addPayment
                }
            }
            TodayRecords(payments: model.payments(on: model.today), currency: model.currency) {
                record = $0
            }
            if model.status != nil {
                GoalLine(goal: model.goalProgress, currency: model.currency) {
                    if model.plan.goal == nil { createsGoal = true } else { showsGoal = true }
                }
            }
            DaySection(
                title: "어제", total: model.ledger.spent(on: model.today.yesterday),
                payments: model.payments(on: model.today.yesterday), currency: model.currency
            ) {
                record = $0
            }
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.bottom, Spacing.listEnd)
        // 기록이 늘거나 지워지면 아래에 있는 것이 자리를 부드럽게 옮긴다.
        .glides(
            Motion.page,
            value: [model.today, model.today.yesterday].map { model.payments(on: $0).map(\.id) })
    }
}

// MARK: 오늘 쓸 수 있는 돈

/// 홈이 한꺼번에 바꿔 보여줄 것.
private struct ShownMoney: Equatable {
    let status: BudgetStatus
    let currency: Currency

    /// 생활비를 아직 정하지 않았으면 `nil`.
    @MainActor init?(_ model: WalletModel) {
        guard let status = model.status else { return nil }
        self.status = status
        currency = model.currency
    }

    var tone: CardTone { CardTone(status) }
}

private struct TodayMoney: View {
    let money: ShownMoney

    private var status: BudgetStatus { money.status }
    private var currency: Currency { money.currency }
    private var isOver: Bool { status.overspentToday > 0 }

    private var title: String { isOver ? "오늘 몫을 넘었어요" : "오늘 쓸 수 있는 돈" }

    private var amount: String {
        (isOver ? status.overspentToday : status.leftToday).text(currency)
    }

    /// 남은 비율. 보여줄 때만 쓴다.
    private var percent: Int {
        guard status.todayShare > 0 else { return 0 }
        return max(0, status.leftToday * 100 / status.todayShare)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Spacing.near) {
                Text(title)
                    .typeStyle(.label)
                    .foregroundStyle(Palette.cardText)
                    .contentTransition(.opacity)
                Spacer(minLength: 0)
                if !isOver {
                    Text("\(percent)% 남음")
                        .contentTransition(.numericText(value: Double(percent)))
                        .typeStyle(.cardDetail)
                        .lineLimit(1)
                        .foregroundStyle(Palette.cardDetail)
                }
            }
            Amount(amount, style: .hero, isOver: isOver)
                .padding(.top, Spacing.lines)
                // 숫자가 굴러갈 방향을 정할 때만 쓴다. 금액 계산에는 쓰지 않는다.
                .contentTransition(.numericText(value: Double(status.leftToday)))
            RatioBar(ratio: CGFloat(percent) / 100)
                .padding(.top, Spacing.aboveBar)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.near) {
                    spent
                    Spacer(minLength: 0)
                    share
                }
                VStack(alignment: .leading, spacing: 0) {
                    spent
                    share
                }
            }
            .typeStyle(.cardDetail)
            .foregroundStyle(Palette.cardDetail)
            .padding(.top, Spacing.underBar)
        }
        .waveCard(money.tone, delay: Motion.homeWait)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(title) \(amount)\(isOver ? " 초과" : ""). 오늘 몫 \(status.todayShare.text(currency))에서 \(status.spentToday.text(currency)) 썼어요"
        )
    }

    private var spent: some View { 
        Text("\(status.spentToday.text(currency)) 썼어요")
            .lineLimit(1)
            .contentTransition(.numericText(value: Double(status.spentToday)))
    }
    private var share: some View {
        Text("오늘 몫 \(status.todayShare.text(currency))").lineLimit(1)
    }
}

// MARK: 이번 달 생활비

private struct MonthBudget: View {
    let status: BudgetStatus
    let currency: Currency
    /// "12월 생활비"
    let title: String
    let daysLeft: Int
    let tone: CardTone

    private var isOver: Bool { status.leftThisMonth < 0 }
    private var left: String { abs(status.leftThisMonth).text(currency) }

    /// 막대 길이. 그릴 때만 쓰는 비율이고 금액 계산에는 쓰지 않는다.
    private var leftRatio: CGFloat {
        guard status.monthlyBudget > 0, status.leftThisMonth > 0 else { return 0 }
        return CGFloat(status.leftThisMonth) / CGFloat(status.monthlyBudget)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.near) {
            BackCardRow(title: title) {
                Amount(isOver ? left : "\(left) 남음", style: .rowAmount, isOver: isOver)
                    .contentTransition(.numericText(value: Double(status.leftThisMonth)))
            }
            RatioBar(
                ratio: leftRatio, height: Size.thinBar, fill: Fill.bar, track: Palette.backTrack)
        }
        .backCard(tone, delay: Motion.homeWait)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(title) \(left) \(isOver ? "초과" : "남음"). \(status.monthlyBudget.text(currency)) 중 \(status.spentThisMonth.text(currency)) 썼고, 오늘 포함 \(daysLeft)일 남았어요"
        )
    }
}

// MARK: 버튼과 목표

private struct HomeButton: View {
    let title: String
    let isMain: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if isMain { PrimaryLabel(title: title) } else { SecondaryLabel(title: title) }
        }
        .buttonStyle(.press)
    }
}

/// 목표 한 줄. 아직 없으면 만들 수 있다.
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
                    HStack(spacing: Spacing.near) {
                        title.lineLimit(1)
                        Spacer(minLength: 0)
                        // 이름이 길면 이름을 줄이고 금액은 다 보여준다.
                        value.layoutPriority(1)
                    }
                }
            }
            .padding(.horizontal, Spacing.panelSide)
            .frame(maxWidth: .infinity, minHeight: Size.field, alignment: .leading)
            .panelBackground(Radius.tile)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var title: some View {
        Text(goal?.goal.name ?? "돈을 모으고 있나요?")
            .typeStyle(.label)
            .foregroundStyle(Palette.text)
    }

    private var value: some View {
        HStack(spacing: Spacing.tight) {
            if let goal, !goal.isLate, goal.left > 0 {
                Text("\(goal.goal.amount.text(currency)) 중")
                    .typeStyle(.caption)
                    .foregroundStyle(Palette.secondaryText)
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
