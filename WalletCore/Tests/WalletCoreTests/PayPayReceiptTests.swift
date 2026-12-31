import Foundation
import Testing

@testable import WalletCore

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!
/// 2026-12-31 13:40 (일본)
private let paidAt = Date(timeIntervalSince1970: 1_798_692_000)

// 글자의 모양만 실제 공유 이미지와 같고, 가게와 금액은 지어낸 값이다.
@Suite("PayPay 공유 이미지")
struct PayPayReceiptTests {
    /// 글자와 높이. 위에서부터 한 줄씩 겹치지 않게 놓는다.
    private func place(_ rows: [(String, Double)]) -> [PayPayReceipt.Line] {
        var top = 0.0
        return rows.map { text, height in
            defer { top += height + 10 }
            return PayPayReceipt.Line(text: text, top: top, height: height)
        }
    }

    /// `nil`로 넘긴 줄은 읽지 못한 것이다.
    private func screen(
        store: [(String, Double)] = [("サンプル商店", 30), ("サンプル商店新宿1丁目店", 18)],
        time: String? = "2026/12/31 13:40", amount: String? = "2,480 yen",
        mark: String? = "Payment Completed", details: [String] = []
    ) -> [PayPayReceipt.Line] {
        var rows = store
        if let time { rows.append((time, 16)) }
        if let amount { rows.append((amount, 50)) }
        if let mark { rows.append((mark, 20)) }
        rows += [("Pending Points", 16), ("24 pt (to be awarded 1/30)", 16)]
        return place(rows + details.map { ($0, 16.0) })
    }

    private func read(
        _ lines: [PayPayReceipt.Line], now: Date = paidAt + 30
    ) -> PayPayReceipt.Reading {
        PayPayReceipt.read(lines, now: now, timeZone: japan)
    }

    private func sure(_ lines: [PayPayReceipt.Line]) -> Transaction? {
        guard case .payment(let payment) = read(lines) else { return nil }
        return payment
    }

    private func draft(
        _ amount: Int?, sure: Bool = false, name: String? = "サンプル商店新宿1丁目店",
        at date: Date? = paidAt
    ) -> PayPayReceipt.Reading {
        .needsCheck(.init(amount: amount, isAmountSure: sure, name: name, occurredAt: date))
    }

    // MARK: SPEC의 표

    @Test("예시: 금액, 지점 이름, 결제 시각을 읽는다")
    func example() throws {
        let payment = try #require(sure(screen()))
        #expect(payment.kind == .payment)
        #expect(payment.method == .payPay)
        #expect(payment.origin == .shared)
        #expect(payment.money == Money(2_480, .yen))
        #expect(payment.name == "サンプル商店新宿1丁目店")
        #expect(payment.occurredAt == paidAt)
        #expect(payment.day == Day(2026, 12, 31))
        #expect(payment.hour == 13 && payment.minute == 40)
        #expect(payment.number == nil)
    }

    @Test("1,000 이상인데 쉼표가 없으면 금액을 묻는다")
    func missingComma() {
        #expect(read(screen(amount: "2480 yen")) == draft(nil))
    }

    @Test("단위를 못 읽었으면 금액을 채워 두고 맞는지 묻는다")
    func missingUnit() {
        #expect(read(screen(amount: "395")) == draft(395))
        #expect(read(screen(amount: "2,480")) == draft(2_480))
    }

    @Test("완료 표시가 없으면 결제가 아니다", arguments: [nil, "Refund Completed", "Payment"] as [String?])
    func missingMark(mark: String?) {
        #expect(read(screen(mark: mark)) == .notPayment)
    }

    @Test("날짜가 여러 개면 결제가 아니다")
    func manyDates() {
        #expect(read(screen(details: ["2026/12/30 09:10"])) == .notPayment)
        #expect(read(screen(details: ["Sample 2026/12/30"])) == .notPayment)
    }

    @Test("금액을 못 읽었으면 포인트를 금액으로 적지 않는다")
    func pointsAreNotAmount() {
        #expect(read(screen(amount: nil)) == draft(nil))
        // 포인트가 완료 표시 위에 있어도 마찬가지다.
        #expect(read(screen(amount: "24 pt")) == draft(nil))
    }

    // MARK: 금액

    @Test(
        "금액의 모양",
        arguments: [
            ("5 yen", 5), ("999 yen", 999), ("1,000 yen", 1_000), ("2,480yen", 2_480),
            ("12,345 yen", 12_345), ("9,999,999 yen", 9_999_999),
        ])
    func amounts(text: String, expected: Int) {
        #expect(sure(screen(amount: text))?.amount == expected)
    }

    @Test(
        "금액이 이상하면 채우지 않고 묻는다",
        arguments: [
            "0 yen", "yen", "2,48 yen", "2,4800 yen", ",480 yen", "0,480 yen", "0480 yen", "24 80 yen",
            "2,480 ven", "2.480 yen", "-2,480 yen", "10,000,000 yen", "99999999999999999999 yen",
            "２,４８０ yen",
        ])
    func brokenAmounts(text: String) {
        #expect(read(screen(amount: text)) == draft(nil), "\(text)")
    }

    @Test("시각과 완료 표시 사이에 숫자가 여러 개면 가장 큰 글자가 금액이다")
    func biggest() {
        let store = ("サンプル商店", 18.0)
        let time = ("2026/12/31 13:40", 16.0)
        let mark = ("Payment Completed", 20.0)
        let lines = place([store, time, ("120 pt", 14), ("2,480 yen", 50), mark])
        #expect(sure(lines)?.amount == 2_480)
        // 무엇인지 모르는 다른 엔 금액이 있으면 묻는다.
        let other = place([store, time, ("120 yen", 14), ("2,480 yen", 50), mark])
        #expect(read(other) == draft(2_480, name: "サンプル商店"))
        // 크기가 같으면 어느 쪽인지 모른다.
        let same = place([store, time, ("120 yen", 50), ("2,480 yen", 50), mark])
        #expect(read(same) == draft(nil, name: "サンプル商店"))
    }

    @Test("펼친 상세 내역의 합계가 같으면 확실하고, 다르거나 읽을 수 없으면 묻는다")
    func total() {
        #expect(sure(screen(details: ["Total", "2,480 yen"]))?.amount == 2_480)
        #expect(sure(screen(details: ["2,000 yen", "480 yen", "2,480 yen"]))?.amount == 2_480)
        #expect(read(screen(details: ["Total 2,430 yen"])) == draft(2_480))
        #expect(read(screen(details: ["8,480 yen"])) == draft(2_480))
        #expect(read(screen(details: ["2480 yen"])) == draft(2_480))
    }

    // MARK: 가게

    @Test("가게 이름은 작은 줄이고, 한 줄뿐이면 그 이름이다")
    func store() {
        #expect(sure(screen(store: [("サンプル商店", 30)]))?.name == "サンプル商店")
        #expect(sure(screen(store: [("サンプル店", 18), ("サンプル", 30)]))?.name == "サンプル店")
        #expect(sure(screen(store: [("100 yen サンプル", 30)]))?.name == "100 yen サンプル")
    }

    @Test("가게 줄이 없거나, 셋 이상이거나, 크기가 같으면 이름만 묻는다")
    func uncertainStore() {
        let unknown = draft(2_480, sure: true, name: nil)
        #expect(read(screen(store: [])) == unknown)
        #expect(read(screen(store: [("가", 30), ("나", 18), ("다", 18)])) == unknown)
        #expect(read(screen(store: [("가", 30), ("나", 30)])) == unknown)
    }

    // MARK: 결제 시각

    @Test("시각을 읽지 못했으면 결제가 아니다", arguments: [nil, "2026/12/31", "13:40", "2026/12/31 13:4O"] as [String?])
    func missingTime(time: String?) {
        #expect(read(screen(time: time)) == .notPayment)
    }

    @Test("없는 날짜나 시각이면 시각만 묻는다", arguments: ["2026/13/31 13:40", "2026/11/31 13:40", "2026/12/31 25:40"])
    func brokenTime(time: String) {
        #expect(read(screen(time: time)) == draft(2_480, sure: true, at: nil))
    }

    // 시뮬레이터의 글자 읽기가 실제로 이렇게 돌려줬다(2026-12-31).
    @Test("날짜와 시각이 붙어 읽혀도 알아본다")
    func joinedTime() {
        #expect(sure(screen(time: "2026/12/3113:40"))?.occurredAt == paidAt)
    }

    @Test("붙어 읽힌 숫자를 나누는 방법이 하나뿐이면 그대로 읽는다", arguments: [
        ("2026/12/0113:40", 30), ("2026/12/113:40", nil), ("2026/12/413:40", 27),
    ] as [(String, Int?)])
    func joinedShortDay(time: String, daysAgo: Int?) {
        let date = daysAgo.map { paidAt - Double($0) * 86_400 }
        #expect(sure(screen(time: time))?.occurredAt == date)
    }

    @Test("붙어 읽힌 숫자를 두 가지로 나눌 수 있거나 없는 시각이면 시각을 묻는다",
        arguments: ["2026/12/113:40", "2026/12/3125:40", "2026/12/3213:40"])
    func unclearJoinedTime(time: String) {
        #expect(read(screen(time: time)) == draft(2_480, sure: true, at: nil))
    }

    /// "2026/12/113:40"은 1일 13:40이나 11일 3:40이다.
    @Test("두 가지로 읽힐 때 공유한 시각보다 나중인 쪽은 빼고, 하나만 남으면 묻지 않는다")
    func futureReading() throws {
        let first = paidAt - 30 * 86_400  // 12월 1일 13:40
        let second = paidAt - 20 * 86_400 - 10 * 3_600  // 12월 11일 3:40
        let lines = screen(time: "2026/12/113:40")
        let asks = draft(2_480, sure: true, at: nil)

        for now in [first, first + 60, second - 1] {
            guard case .payment(let payment) = read(lines, now: now) else {
                Issue.record("하나만 남았는데 물었다: \(now)")
                continue
            }
            #expect(payment.occurredAt == first)
        }
        #expect(read(lines, now: second) == asks, "둘 다 지난 시각이면 묻는다")
        #expect(read(lines, now: first - 1) == asks, "둘 다 나중이면 잘못 읽은 것이다")
    }

    @Test("지금보다 나중이면 잘못 읽은 것으로 본다")
    func future() {
        #expect(read(screen(), now: paidAt - 1) == draft(2_480, sure: true, at: nil))
        guard case .payment = read(screen(), now: paidAt) else {
            Issue.record("지금 결제한 것은 읽어야 한다")
            return
        }
    }

    @Test("예전 결제를 나중에 공유해도 결제한 날에 들어간다")
    func oldPayment() {
        guard case .payment(let payment) = read(screen(), now: paidAt + 40 * 86_400) else {
            Issue.record("읽지 못함")
            return
        }
        #expect(payment.day == Day(2026, 12, 31))
    }

    // MARK: 줄

    @Test("줄의 순서가 섞여 있어도 위치로 읽고, 빈 줄과 앞뒤 빈칸은 무시한다")
    func order() {
        var lines = screen()
        lines.append(.init(text: "  ", top: 1, height: 5))
        #expect(sure(lines.reversed())?.amount == 2_480)
        #expect(sure(lines.reversed())?.name == "サンプル商店新宿1丁目店")
        #expect(sure(screen(amount: " 2,480 yen ", mark: " Payment Completed "))?.amount == 2_480)
    }

    @Test("글자가 없거나 다른 화면이면 결제가 아니다")
    func otherScreens() {
        #expect(read([]) == .notPayment)
        #expect(read(place([("오늘 날씨", 30), ("2026/12/31 13:40", 16)])) == .notPayment)
    }

    @Test("몇 줄을 읽지 못해도 틀린 금액을 확실하다고 하지 않는다")
    func missingLines() {
        let lines = screen(details: ["Total", "2,480 yen"])
        for skipped in 0..<(1 << lines.count) {
            let left = lines.indices.filter { skipped & (1 << $0) == 0 }.map { lines[$0] }
            switch read(left) {
            case .payment(let payment):
                #expect(payment.amount == 2_480)
                #expect(payment.occurredAt == paidAt)
            case .needsCheck(let draft):
                #expect(draft.amount == nil || draft.amount == 2_480)
            case .notPayment: break
            }
        }
    }

    @Test("같은 이미지를 두 번 공유하면 한 번만 반영하고 묻는다")
    func sharedTwice() throws {
        var ledger = Ledger()
        let first = try #require(sure(screen()))
        ledger.record(first)
        #expect(
            ledger.record(try #require(sure(screen())))
                == .saved(.askingDuplicate(of: first.id)))
        #expect(ledger.spent(on: Day(2026, 12, 31)!) == 2_480)
    }
}
