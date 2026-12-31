import Foundation
import Testing

@testable import WalletCore

// 문장 모양만 실제 알림과 같고, 가게와 금액과 거래 번호는 지어낸 값이다.
@Suite("PayPay 알림")
struct PayPayNotificationTests {
    private let japan = TimeZone(secondsFromGMT: 9 * 3600)!
    /// 2026-01-01 00:00:00 (일본)
    private let received = Date(timeIntervalSince1970: 1_767_193_200)

    private func reading(_ body: String) -> PayPayNotification.Reading {
        PayPayNotification.read(body, receivedAt: received, timeZone: japan)
    }

    private func read(_ body: String) -> Transaction? {
        guard case .transaction(let transaction) = reading(body) else { return nil }
        return transaction
    }

    private func body(
        amount: String = "2,480 円", number: String = "01234567890123456789",
        store: String = "サンプル商店"
    ) -> String {
        "取引が完了しました。\n金額：\(amount)\n取引番号：\(number)\n店舗名：\(store)"
    }

    @Test("금액, 거래 번호, 가게를 읽는다")
    func readsPayment() throws {
        let payment = try #require(read(body()))
        #expect(payment.kind == .payment)
        #expect(payment.method == .payPay)
        #expect(payment.amount == 2_480)
        #expect(payment.name == "サンプル商店")
        // 맨 앞의 0도 지워지지 않는다.
        #expect(payment.number == "01234567890123456789")
        #expect(payment.occurredAt == received)
        #expect(payment.day == Day(2026, 1, 1))
    }

    @Test(
        "금액의 쉼표와 띄어쓰기",
        arguments: [
            ("5円", 5), ("980 円", 980), ("1,100円", 1_100), ("1100円", 1_100),
            ("12,345 円", 12_345), ("1,234,567円", 1_234_567),
        ])
    func amounts(text: String, expected: Int) {
        #expect(read(body(amount: text))?.amount == expected)
    }

    @Test(
        "금액이 이상하면 추측하지 않는다",
        arguments: ["", "円", "0円", "1,10円", "1,円", ",100円", "1234,567円", "-500円", "1.5円", "1,100", "１００円"])
    func brokenAmounts(text: String) {
        #expect(reading(body(amount: text)) == .unreadable)
    }

    @Test("콜론이나 줄바꿈 문자가 달라도 읽는다")
    func punctuation() {
        let text =
            "取引が完了しました。\r\n 金額 : 2,480 円 \r\n取引番号: 01234\r\n店舗名:  Sample Cafe  "
        let payment = read(text)
        #expect(payment?.amount == 2_480)
        #expect(payment?.number == "01234")
        #expect(payment?.name == "Sample Cafe")
    }

    @Test("가게 이름 안의 콜론은 그대로 둔다")
    func colonInStoreName() {
        #expect(read(body(store: "Sample：Cafe: 1号店"))?.name == "Sample：Cafe: 1号店")
    }

    @Test("거래 번호가 없어도 결제는 놓치지 않는다")
    func missingNumber() {
        let payment = read("取引が完了しました。\n金額：500円\n店舗名：サンプル商店")
        #expect(payment?.amount == 500)
        #expect(payment != nil && payment?.number == nil)
    }

    @Test("돈이 오간 것 같은데 빠진 내용이 있으면 버리지 않고 알린다")
    func incompleteText() {
        #expect(reading("取引が完了しました。") == .unreadable)
        #expect(reading("金額：500円\n店舗名：サンプル商店") == .unreadable)
        #expect(reading("取引が完了しました。\n店舗名：サンプル商店") == .unreadable)
        #expect(reading("取引が完了しました。\n金額：500円\n店舗名：") == .unreadable)
    }

    @Test(
        "광고와 쿠폰은 금액이 적혀 있어도 무시한다",
        arguments: [
            // 2026-12-30에 실제로 받은 광고
            "令和のお賽銭·お年玉事情とは？\n最新のトレンドや子ども達の声をチェックしよう！",
            // 아래는 지어낸 문구
            "最大1,000円相当が当たるクーポン！\n今すぐチェック",
            "500円のお買い物で10%戻ってくる\n対象の店舗名はこちら",
            "金額に応じてポイントがもらえる",
            "",
        ])
    func promotions(text: String) {
        #expect(reading(text) == .ignored)
    }

    @Test("앞뒤에 제목과 시각이 붙어 있어도 읽는다")
    func surroundedByTitleAndDate() {
        let payment = read("PayPay\n" + body() + "\nJan 1, 2026 at 00:00")
        #expect(payment?.name == "サンプル商店")
        #expect(payment?.amount == 2_480)
    }

    @Test("같은 알림이 두 번 오면 한 번만, 번호가 다르면 각각 기록한다")
    func worksWithLedger() throws {
        var ledger = Ledger()
        let first = try #require(read(body()))
        ledger.record(first)
        #expect(ledger.record(try #require(read(body()))) == .alreadyRecorded(first.id))
        let next = try #require(read(body(number: "01234567890123456790")))
        #expect(ledger.record(next) == .saved(.recorded))
        #expect(ledger.entries.count == 2)
    }
}
