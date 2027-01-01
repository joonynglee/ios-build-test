import SwiftUI
import WalletCore

@main
struct WalletApp: App {
    private enum Launch {
        case ready(WalletModel, ScenePlayer, Opening)
        /// 저장된 기록을 열 수 없다. 빈 앱으로 시작하면 기록이 지워진 것처럼 보이므로 멈춘다.
        case failed
    }

    @State private var launch: Launch
    @State private var reminder: Reminder

    init() {
        _launch = State(initialValue: Self.start())
        _reminder = State(initialValue: Reminder())
        Notices.shared.start()
    }

    private static func start() -> Launch {
        #if DEBUG
            if let (model, player, opening) = SampleData.launch() {
                return .ready(model, player, opening)
            }
        #endif
        do {
            let store = try WalletStore()
            #if DEBUG
                if UserDefaults.standard.bool(forKey: "addOldRecord") { try store.addOldRecord() }
            #endif
            #if DEBUG
                let rateSource = SampleData.rateSource ?? RateService.frankfurter
            #else
                let rateSource = RateService.frankfurter
            #endif
            let saved = try store.read()
            let model = WalletModel(
                ledger: saved.ledger, plan: saved.plan,
                rates: store.rates(), companion: store.companion(), shown: store.shown(),
                store: store, rateSource: rateSource)
            // 마지막으로 본 단계로 시작한다. 그사이 단계가 바뀌었으면 홈이 지금 단계로 움직인다.
            let shape = model.openingShape
            let line = model.companion.lines(shape).randomElement() ?? ""
            let player = ScenePlayer(companion: model.companion, shape: shape, line: line)
            return .ready(model, player, Opening())
        } catch {
            return .failed
        }
    }

    var body: some Scene {
        WindowGroup {
            switch launch {
            case .ready(let model, let player, let opening):
                RootView(model: model, player: player, opening: opening)
                    .environment(reminder)
                    #if DEBUG
                        .overlay(alignment: .top) {
                            if ShareTestButtons.isOn { ShareTestButtons() }
                            if PayPayTestButtons.isOn { PayPayTestButtons() }
                        }
                    #endif
            case .failed:
                ContentUnavailableView(
                    "기록을 열 수 없어요", systemImage: "exclamationmark.triangle",
                    description: Text("앱을 완전히 껐다가 다시 켜 주세요. 저장된 기록은 지우지 않았어요."))
                .preferredColorScheme(.dark)
            }
        }
    }
}
