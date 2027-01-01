import SwiftUI
import WalletCore

/// 하단 메뉴.
enum Screen { case home, history, settings }

/// 앱을 켰을 때 처음 보여줄 모습. 평소에는 늘 이대로이고, 화면을 찍을 때만 SampleData가 바꾼다.
struct Opening {
    var screen = Screen.home
    var cover: HomeCover?
    var budgetEdit: BudgetEdit?
    var showsGoal = false
    var showsRecurring = false
    var picksStartDay = false
    var createsGoal = false
    var picksCompanion = false
    /// 캐릭터 고르기에서 처음에 골라 둘 캐릭터.
    var companion: Companion?
    /// 열어 둔 화면에 미리 넣은 금액.
    var amount: AmountInput?
    var isAtBottom = false
    var findsMissing = false
    var history = HistoryMode.calendar
    /// 내역에서 이번 기간보다 몇 번 앞의 기간을 보여줄지.
    var monthsAgo = 0
}

struct RootView: View {
    let model: WalletModel
    let opening: Opening

    /// 홈의 장면. 캐릭터를 바꾸면 새로 만든다.
    @State private var player: ScenePlayer
    @State private var screen: Screen
    @State private var budgetEdit: BudgetEdit?
    @State private var picksCompanion: Bool
    /// 알림을 눌러 연 "빠진 결제 찾기".
    @State private var findsMissing = false
    @Environment(Reminder.self) private var reminder
    @Environment(\.scenePhase) private var scenePhase

    init(model: WalletModel, player: ScenePlayer, opening: Opening) {
        self.model = model
        self.opening = opening
        _player = State(initialValue: player)
        _picksCompanion = State(initialValue: opening.picksCompanion)
        _screen = State(initialValue: opening.screen)
        _budgetEdit = State(initialValue: opening.budgetEdit)
    }

    var body: some View {
        Group {
            if model.pickedCompanion == nil { pick } else { tabs }
        }
        .onChange(of: scenePhase, initial: true) {
            guard scenePhase == .active else { return }
            model.refreshNow()
            model.reload()
            model.payRecurring()
            Task { await model.settleRates() }
            Task { await reminder.refresh() }
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
                .receive(on: DispatchQueue.main)
        ) { _ in
            model.refreshNow()
            model.payRecurring()
        }
    }

    private var pick: some View {
        CompanionPickView(model: model, player: player, draft: opening.companion) { picked in
            // 단계가 바뀐 것이 아니므로 움직이지 않고 바로 지금 단계로 보여준다.
            player = ScenePlayer(
                sharing: picked, shape: model.shape,
                line: picked.companion.lines(model.shape).randomElement() ?? "")
        }
    }

    private var tabs: some View {
        TabView(selection: $screen) {
            Tab("홈", systemImage: "house.fill", value: .home) {
                NavigationStack {
                    HomeView(
                        model: model, player: player, opening: opening,
                        isCovered: picksCompanion
                    ) {
                        picksCompanion = true
                    } setBudget: {
                        screen = .settings
                        budgetEdit = .monthly
                    }
                    .noticeBar(model)
                }
                // 밝은 장면 때문에 상태 표시줄을 어둡게 할 때도 하단 메뉴는 어두운 유리로 둔다.
                .toolbarColorScheme(.dark, for: .tabBar)
            }
            Tab("내역", systemImage: "calendar", value: .history) {
                HistoryView(model: model, player: player, opening: opening)
                    .noticeBar(model)
                    .toolbarColorScheme(.dark, for: .tabBar)
            }
            Tab("설정", systemImage: "gearshape.fill", value: .settings) {
                NavigationStack {
                    SettingsView(model: model, opening: opening) {
                        picksCompanion = true
                    } editBudget: {
                        budgetEdit = $0
                    }
                }
                .toolbarColorScheme(.dark, for: .tabBar)
            }
        }
        .tint(Palette.text)
        .onChange(of: Notices.shared.wasReminderTapped, initial: true) {
            guard Notices.shared.wasReminderTapped else { return }
            Notices.shared.wasReminderTapped = false
            // 다른 화면을 덮어 둔 채면 적던 것이 사라지지 않게 그대로 둔다.
            guard budgetEdit == nil, !picksCompanion else { return }
            findsMissing = true
        }
        .fullScreenCover(isPresented: $findsMissing) { MissingView(model: model) }
        .fullScreenCover(item: $budgetEdit) {
            BudgetView(model: model, edit: $0, input: opening.amount ?? AmountInput(model.currency))
        }
        .fullScreenCover(isPresented: $picksCompanion) { pick }
    }
}
