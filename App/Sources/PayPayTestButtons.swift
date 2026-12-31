#if DEBUG
    import SwiftUI

    /// `-paypayTest YES`로 켜면 나오는, 단축어가 할 일을 대신 부르는 버튼. 시뮬레이터에서만 쓴다. 가게와 금액은 지어냈다.
    struct PayPayTestButtons: View {
        static var isOn: Bool { UserDefaults.standard.bool(forKey: "paypayTest") }

        /// 같은 결제가 두 번 온 것처럼 할 수 있게 거래 번호를 그대로 둔다.
        private static let notice = """
            取引が完了しました。
            金額：1,480 円
            取引番号：01234567890123456789
            店舗名：サンプル食堂
            """

        var body: some View {
            HStack(spacing: Spacing.tight) {
                button("결제 알림") { await PayPayEvents.received(Self.notice, at: .now) }
                button("광고 알림") { await PayPayEvents.received("クーポン 1,000円", at: .now) }
                // 앞의 테스트가 방금 적은 결제가 있어도 묻도록 한 시간 전에 닫은 것으로 한다.
                button("PayPay 닫음") { await PayPayEvents.closed(at: .now - 3_600) }
            }
            .padding(.top, SceneMetrics.bubbleTop)
        }

        private func button(_ title: String, _ action: @escaping @MainActor () async -> Void) -> some View {
            Button(title) {
                Task {
                    _ = await Notices.ask()
                    await action()
                }
            }
            .foregroundStyle(Palette.sceneInk)
            .padding(Spacing.near)
            .background(Palette.scenePaper)
        }
    }
#endif
