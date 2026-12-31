import AppIntents
import Foundation

// 단축어 앱에 나오는 두 가지 일. 어느 쪽으로 실행됐는지 헷갈리지 않게 하나로 합치지 않는다.

struct RecordPayPayNoticeIntent: AppIntent {
    static let title: LocalizedStringResource = "PayPay 알림 적기"
    static let description = IntentDescription("PayPay에서 온 결제 알림을 읽어 기록해요. 광고는 무시해요.")

    @Parameter(title: "알림 내용") var body: String
    /// 비워 두면 지금.
    @Parameter(title: "받은 시각") var receivedAt: Date?

    func perform() async throws -> some IntentResult {
        await PayPayEvents.received(body, at: receivedAt ?? .now)
        return .result()
    }
}

struct AskAfterPayPayIntent: AppIntent {
    static let title: LocalizedStringResource = "방금 결제했는지 묻기"
    static let description = IntentDescription("PayPay를 닫았을 때 금액을 물어봐요. 방금 적은 결제가 있으면 묻지 않아요.")

    func perform() async throws -> some IntentResult {
        await PayPayEvents.closed(at: .now)
        return .result()
    }
}
