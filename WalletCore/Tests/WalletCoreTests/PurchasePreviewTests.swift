import Foundation
import Testing

@testable import WalletCore

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!

/// 2026년 6월 `day`일 낮 12시(일본)의 거래.
private func june(
    _ day: Int, _ amount: Int, _ name: String = "가게", kind: Transaction.Kind = .payment,
    method: Transaction.Method = .payPay
) -> Transaction {
    // 2026-06-01 12:00 (일본)
    let noon = Date(timeIntervalSince1970: 1_780_282_800 + Double(day - 1) * 86_400)
    return Transaction(
        kind: kind, method: method, amount: amount, name: name, occurredAt: noon, timeZone: japan)!
}

private func day(_ day: Int) -> Day { Day(2026, 6, day)! }

@Suite("지르기 전 미리보기")
struct PurchasePreviewTests {
    /// 예산 60,000엔 중 1일에 40,000엔을 썼다. 21일이면 남은 예산 20,000엔, 오늘 포함 10일.
    private var ledger: Ledger {
        var ledger = Ledger()
        ledger.record(june(1, 40_000))
        return ledger
    }

    private func preview(_ price: Int, on date: Int = 21) -> PurchasePreview {
        ledger.preview(price: price, monthlyBudget: 60_000, today: day(date))
    }

    @Test("SPEC 시험값: 20,000엔, 10일 남음, 1,200엔이면 800엔, 3단계, 내일 2,088엔")
    func specExample() {
        #expect(day(21).daysLeftInMonth == 10)
        let now = ledger.budgetStatus(monthlyBudget: 60_000, today: day(21))
        #expect(now.todayShare == 2_000)
        #expect(now.spentToday == 0)

        let result = preview(1_200)
        #expect(result.afterBuying.leftToday == 800)
        #expect(result.afterBuying.walletShape == .slim)
        #expect(WalletShape.allCases.firstIndex(of: .slim) == 2)  // 3단계
        #expect(result.tomorrowShare == 2_088)
        #expect(result.overMonthlyBudget == 0)
    }

    @Test("SPEC 시험값: 미리보기를 해도 기록과 예산이 그대로다")
    func changesNothing() {
        let ledger = self.ledger
        let copy = ledger
        let before = ledger.budgetStatus(monthlyBudget: 60_000, today: day(21))
        _ = ledger.preview(price: 1_200, monthlyBudget: 60_000, today: day(21))
        _ = ledger.preview(price: 99_999, monthlyBudget: 60_000, today: day(21))
        #expect(ledger == copy)
        #expect(ledger.budgetStatus(monthlyBudget: 60_000, today: day(21)) == before)
    }

    @Test(
        "미리보기는 진짜로 기록한 결과와 항상 같다",
        arguments: [1, 499, 500, 1_200, 2_000, 2_001, 19_999, 20_000, 20_001, 80_000],
        [1, 2, 21, 29, 30])
    func matchesRecording(price: Int, date: Int) throws {
        // 오늘 쓴 돈, 환불, 반영한 이체, 내일 날짜의 기록이 섞여 있어도 같아야 한다.
        var ledger = self.ledger
        let paid = june(date, 700, "오늘 가게")
        let refund = june(date, 200, "오늘 가게", kind: .refund)
        let sent = june(date, 300, "친구", kind: .transferSent)
        [paid, refund, sent].forEach { ledger.record($0) }
        try ledger.applyRefund(refund.id, to: paid.id)
        try ledger.setTransferCounts(true, for: sent.id)
        if date < 30 { ledger.record(june(date + 1, 900, "내일 가게")) }

        let preview = ledger.preview(price: price, monthlyBudget: 60_000, today: day(date))
        #expect(ledger.record(june(date, price, "살 물건")) == .saved(.recorded))

        #expect(preview.afterBuying == ledger.budgetStatus(monthlyBudget: 60_000, today: day(date)))
        let tomorrow = Day(2026, 6, date + 1).map {
            ledger.budgetStatus(monthlyBudget: 60_000, today: $0).todayShare
        }
        #expect(preview.tomorrowShare == tomorrow)
    }

    @Test(
        "이번 달 남은 예산을 넘으면 얼마나 넘는지 나온다",
        arguments: [(19_999, 0), (20_000, 0), (20_001, 1), (25_000, 5_000)])
    func overMonthlyBudget(price: Int, over: Int) {
        #expect(preview(price).overMonthlyBudget == over)
    }

    @Test("이미 예산을 넘겼으면 이미 넘은 금액까지 합친다")
    func alreadyOver() {
        var ledger = self.ledger
        ledger.record(june(20, 21_000, "다른 가게"))
        let preview = ledger.preview(price: 500, monthlyBudget: 60_000, today: day(21))
        #expect(preview.overMonthlyBudget == 1_500)
        #expect(preview.afterBuying.overspentToday == 500)
        #expect(preview.afterBuying.walletShape == .skinny)
        #expect(preview.tomorrowShare == 0)
    }

    @Test("오늘 몫보다 비싸면 초과한 금액이 나온다")
    func overToday() {
        let result = preview(2_320)
        #expect(result.afterBuying.overspentToday == 320)
        #expect(result.afterBuying.walletShape == .skinny)
        #expect(result.tomorrowShare == 1_964)
    }

    @Test("말일에는 내일 몫이 없다")
    func lastDay() {
        #expect(preview(1_000, on: 29).tomorrowShare == 19_000)
        #expect(preview(1_000, on: 30).tomorrowShare == nil)
        #expect(preview(1_000, on: 30).afterBuying.leftToday == 19_000)
    }

    @Test("0엔이면 지금 상태와 같다")
    func zero() {
        #expect(
            preview(0).afterBuying == ledger.budgetStatus(monthlyBudget: 60_000, today: day(21)))
    }
}

@Suite("결제 수단")
struct PaymentMethodTests {
    @Test("어떤 수단이든 예산에서는 똑같이 빠지고, 저장했다 읽어도 남는다",
        arguments: Transaction.Method.allCases)
    func countsTheSame(method: Transaction.Method) throws {
        var ledger = Ledger()
        ledger.record(june(1, 500, method: method))
        #expect(ledger.budgetStatus(monthlyBudget: 60_000, today: day(1)).leftToday == 1_500)

        let copy = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        #expect(copy.entries.map(\.transaction.method) == [method])
        #expect(copy.entries.map(\.transaction.hour) == [12])
        #expect(copy.entries.map(\.transaction.minute) == [0])
    }
}
