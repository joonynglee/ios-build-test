import Foundation
import Testing

@testable import WalletCore

// 금액은 모두 지어낸 것이다.

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!

private func d(_ month: Int, _ day: Int, _ year: Int = 2026) -> Day { Day(year, month, day)! }

private func noon(_ day: Day) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = japan
    return calendar.date(
        from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))!
}

private func make(
    _ amount: Int, on day: Day, _ name: String = "", kind: Transaction.Kind = .payment,
    method: Transaction.Method = .payPay, after: Double = 0,
    origin: Transaction.Origin = .notification
) -> Transaction {
    Transaction(
        kind: kind, method: method, amount: amount, name: name, occurredAt: noon(day) + after,
        timeZone: japan, origin: origin)!
}

private func plan(_ amount: Int = 90_000, from start: Day = d(10, 1), startDay: Int = 1)
    -> BudgetPlan
{
    var plan = BudgetPlan()
    plan.setStartDay(startDay, in: Ledger(), today: start)
    plan.setMonthly(amount, today: start)
    return plan
}

extension Ledger {
    fileprivate mutating func sent(
        _ amount: Int, of sent: Int, month: Day, plan: BudgetPlan, on today: Day
    ) throws {
        try setExtraSentSpending(
            amount, ofSent: sent, month: month, plan: plan, now: noon(today), timeZone: japan)
    }

    @discardableResult
    fileprivate mutating func recordGap(paid: Int, month: Day, plan: BudgetPlan, on today: Day)
        throws -> Entry
    {
        let check = self.check(paid: paid, month: month, plan: plan)
        let id = try recordDifference(of: check, plan: plan, now: noon(today), timeZone: japan)
        return entries.first { $0.id == id }!
    }
}

@Suite("빠진 결제 찾기: 비교")
struct ReportCheckTests {
    /// 12월에 PayPay로 48,800엔.
    private func december() -> Ledger {
        var ledger = Ledger()
        ledger.record(make(30_000, on: d(12, 3), "가"))
        ledger.record(make(18_800, on: d(12, 9), "나"))
        return ledger
    }

    private func check(_ paid: Int, refund: Int? = nil) -> ReportCheck {
        december().check(paid: paid, refund: refund, month: d(12, 13), plan: plan())
    }

    @Test("예시: 50,000엔과 48,800엔의 차액은 1,200엔이고, 빠졌다고 단정하지 않는다")
    func example() {
        let check = self.check(50_000)
        #expect(check.month == d(12, 1))
        #expect(check.recorded == 48_800)
        #expect(check.difference == 1_200)
        #expect(check.finding == .mayBeMissing)
        #expect(check.finding.message == "빠진 결제가 있을 수 있어요")
    }

    @Test("차액이 환불 금액과 같으면 어느 쪽이 많든 환불 때문일 수 있다고 한다")
    func refund() {
        for paid in [50_000, 47_600] {
            let check = self.check(paid, refund: 1_200)
            #expect(check.finding == .mayBeRefund)
            #expect(check.finding.message == "환불 때문일 수 있어요")
        }
    }

    @Test("환불 금액이 차액과 다르거나 0이거나 적지 않았으면 환불 이야기를 하지 않는다")
    func otherRefund() {
        for refund in [nil, 0, 1_199, 5_000] {
            #expect(check(50_000, refund: refund).finding == .mayBeMissing)
            #expect(check(47_600, refund: refund).finding == .recordedMore)
        }
    }

    @Test("금액이 같으면 환불이 있어도 같다고 한다")
    func same() {
        #expect(check(48_800).finding == .same)
        #expect(check(48_800, refund: 1_200).finding == .same)
        #expect(check(48_800, refund: 0).finding == .same)
    }

    @Test("PayPay 결제만 센다. 현금, 기타, 송금, 다른 달은 넣지 않는다")
    func onlyPayPay() throws {
        var ledger = december()
        ledger.record(make(700, on: d(12, 4), method: .cash))
        ledger.record(make(800, on: d(12, 4), method: .other))
        ledger.record(make(900, on: d(11, 30)))
        ledger.record(make(900, on: d(1, 1, 2027)))
        let sent = make(3_000, on: d(12, 5), kind: .transferSent)
        ledger.record(sent)
        try ledger.setTransferCounts(true, for: sent.id)
        #expect(ledger.check(paid: 0, month: d(12, 1), plan: plan()).recorded == 48_800)
    }

    @Test("환불받은 결제도 처음 금액으로 센다. 支払い額가 환불을 뺀 금액이면 차액이 환불 금액과 같아진다")
    func refundedPayment() {
        var ledger = december()
        ledger.record(make(18_800, on: d(12, 10), "나", kind: .refund))
        let check = ledger.check(paid: 30_000, refund: 18_800, month: d(12, 1), plan: plan())
        #expect(check.recorded == 48_800)
        #expect(check.finding == .mayBeRefund)
    }

    @Test("답하지 않은 중복은 합계에 넣지 않고 몇 건인지 알려준다. 중복이라고 답하면 세지 않는다")
    func duplicates() throws {
        var ledger = december()
        let again = make(18_800, on: d(12, 9), "나", after: 60)
        ledger.record(again)
        var check = ledger.check(paid: 48_800, month: d(12, 1), plan: plan())
        #expect(check.recorded == 48_800)
        #expect(check.unanswered == 1)

        try ledger.confirmDuplicate(again.id)
        check = ledger.check(paid: 48_800, month: d(12, 1), plan: plan())
        #expect(check.unanswered == 0)

        try ledger.confirmSeparate(again.id)
        #expect(ledger.check(paid: 0, month: d(12, 1), plan: plan()).recorded == 67_600)
    }

    @Test("생활비 시작일이 25일이어도 달력의 한 달로 비교한다")
    func calendarMonth() {
        var ledger = Ledger()
        for (day, amount) in [(d(11, 30), 1), (d(12, 1), 20), (d(12, 31), 300)] {
            ledger.record(make(amount, on: day))
        }
        let check = ledger.check(paid: 0, month: d(12, 28), plan: plan(startDay: 25))
        #expect(check.recorded == 320)
    }

    @Test("가계부가 원이어도 엔으로 비교한다")
    func otherBookCurrency() {
        var ledger = Ledger(currency: .won)
        ledger.record(make(480, on: d(12, 3)))
        #expect(ledger.check(paid: 480, month: d(12, 1), plan: plan()).finding == .same)
    }

    @Test("달 중간에 시작했으면 그 전에 쓴 돈이 섞일 수 있다고 알 수 있다")
    func startedMidMonth() {
        var started = plan(from: d(12, 13))
        started.setFirstMonth(60_000, today: d(12, 13))
        func startedOn(_ month: Day) -> Day? {
            Ledger().check(paid: 0, month: month, plan: started).startedOn
        }
        #expect(startedOn(d(11, 1)) == d(12, 13))
        #expect(startedOn(d(12, 1)) == d(12, 13))
        #expect(startedOn(d(1, 1, 2027)) == nil)
        #expect(Ledger().check(paid: 0, month: d(12, 1), plan: BudgetPlan()).startedOn == nil)
        #expect(Ledger().check(paid: 0, month: d(10, 1), plan: plan()).startedOn == nil)
    }
}

@Suite("빠진 결제 찾기: 차액을 미정으로 적기")
struct ReportDifferenceTests {
    /// 12월 13일, 생활비 90,000엔, 어제까지 33,000엔, 오늘 900엔. 오늘 몫 3,000엔.
    private let today = d(12, 13)
    private func december() -> Ledger {
        var ledger = Ledger()
        ledger.record(make(33_000, on: d(12, 5)))
        ledger.record(make(900, on: today))
        return ledger
    }

    @Test("이번 달 차액은 오늘 쓴 돈이 아니라 남은 날에 나눈다")
    func thisMonth() throws {
        var ledger = december()
        let entry = try ledger.recordGap(paid: 35_800, month: today, plan: plan(), on: today)

        #expect(entry.transaction.amount == 1_900)
        #expect(entry.transaction.method == .payPay)
        #expect(entry.purposeLabel == nil)
        let status = try #require(plan().status(of: ledger, on: today))
        #expect(status.todayShare == 2_900)  // (90,000 - 34,900) ÷ 19일
        #expect(status.spentToday == 900)
        #expect(status.leftThisMonth == 54_200)
        #expect(ledger.spent(on: today) == 900)
        #expect(ledger.check(paid: 35_800, month: today, plan: plan()).finding == .same)
    }

    @Test("생활비 기간의 첫날에 적어도 남은 날에 나눈다")
    func firstDay() throws {
        var ledger = Ledger()
        try ledger.recordGap(paid: 3_100, month: d(12, 1), plan: plan(), on: d(12, 1))
        let status = try #require(plan().status(of: ledger, on: d(12, 1)))
        #expect(status.todayShare == 86_900 / 31)
        #expect(status.spentToday == 0)
    }

    @Test("지난달 차액은 지난달만 고치고 이번 달 예산은 그대로다")
    func lastMonth() throws {
        var ledger = december()
        let day = d(1, 5, 2027)
        let before = plan().status(of: ledger, on: day)
        let entry = try ledger.recordGap(paid: 40_000, month: d(12, 1), plan: plan(), on: day)

        #expect(entry.transaction.day == d(12, 31))
        #expect(plan().status(of: ledger, on: day) == before)
        #expect(plan().status(of: ledger, on: d(12, 31))?.leftThisMonth == 50_000)
    }

    @Test("시작일이 25일이면, 1월에 적은 12월 차액은 12월 24일에 두어 지금 기간을 바꾸지 않는다")
    func lastMonthWithStartDay() throws {
        let budget = plan(startDay: 25)
        var ledger = december()
        let day = d(1, 5, 2027)
        let before = budget.status(of: ledger, on: day)
        let entry = try ledger.recordGap(paid: 40_000, month: d(12, 1), plan: budget, on: day)

        #expect(entry.transaction.day == d(12, 24))
        #expect(budget.status(of: ledger, on: day) == before)
        #expect(ledger.check(paid: 40_000, month: d(12, 1), plan: budget).finding == .same)
    }

    @Test("시작일을 바꿔 이번 기간이 지난달을 모두 품으면 이번 기간의 남은 날에 나눈다")
    func longCycle() throws {
        var budget = plan()
        var ledger = Ledger()
        budget.setStartDay(25, in: ledger, today: d(12, 26))
        let day = d(1, 5, 2027)
        #expect(budget.cycle(on: day) == Cycle(start: d(12, 1), end: d(1, 24, 2027)))
        let before = try #require(budget.status(of: ledger, on: day))
        try ledger.recordGap(paid: 5_000, month: d(12, 1), plan: budget, on: day)
        let after = try #require(budget.status(of: ledger, on: day))
        #expect(after.leftThisMonth == before.leftThisMonth - 5_000)
        #expect(after.spentToday == 0)
    }

    @Test("차액이 없거나 앱 기록이 더 많거나 아직 오지 않은 달이면 적지 않는다")
    func notAllowed() {
        for (paid, month) in [(33_900, today), (100, today), (100, d(1, 1, 2027))] {
            var ledger = december()
            let before = ledger
            #expect(throws: Ledger.Failure.notAllowed) {
                try ledger.recordGap(paid: paid, month: month, plan: plan(), on: today)
            }
            #expect(ledger == before)
        }
    }

    @Test("비교한 뒤 기록이 바뀌었으면 적지 않는다")
    func outdated() throws {
        var ledger = december()
        let check = ledger.check(paid: 35_800, month: today, plan: plan())
        ledger.record(make(1_900, on: today, "찾은 결제"))
        let before = ledger
        #expect(throws: Ledger.Failure.outdatedCheck) {
            try ledger.recordDifference(
                of: check, plan: plan(), now: noon(today), timeZone: japan)
        }
        #expect(ledger == before)
    }

    @Test("한 건의 결제가 아니므로 같은 금액의 결제와 중복인지 묻지 않고, PayPay를 닫으면 그대로 묻는다")
    func notAPayment() throws {
        var ledger = Ledger()
        try ledger.recordGap(paid: 500, month: today, plan: plan(), on: today)
        #expect(ledger.shouldAskAfterClosingPayPay(at: noon(today) + 60))
        for origin in [Transaction.Origin.shared, .reply, .notification, .manual, .recurring] {
            var next = ledger
            #expect(next.record(make(500, on: today, after: 60, origin: origin)) == .saved(.recorded))
        }
        // 차액을 나중에 적어도 같다.
        var other = Ledger()
        other.record(make(500, on: today))
        let entry = try other.recordGap(paid: 1_000, month: today, plan: plan(), on: today)
        #expect(entry.state == .recorded)
    }

    @Test("시각을 모르므로 끼니를 나누지 않고 답한 말을 그대로 보여준다")
    func purpose() throws {
        var ledger = Ledger()
        let id = try ledger.recordGap(paid: 500, month: today, plan: plan(), on: today).id
        for answer in ["저녁", "식사", "카페"] {
            try ledger.setPurpose(answer, for: id)
            #expect(ledger.entries[0].purposeLabel == answer)
        }
    }

    @Test("날짜를 고치면 그날 쓴 돈이 되고, 용도만 고치면 그대로 날짜를 모른다")
    func edit() throws {
        var ledger = Ledger()
        let id = try ledger.recordGap(paid: 500, month: today, plan: plan(), on: today).id
        try ledger.editPayment(
            id, amount: 500, method: .payPay, purpose: "카페", occurredAt: nil, timeZone: japan)
        #expect(ledger.entries[0].transaction.isDayUnknown)
        #expect(ledger.spent(on: today) == 0)

        try ledger.editPayment(
            id, amount: 500, method: .payPay, purpose: "카페", occurredAt: noon(d(12, 11)),
            timeZone: japan)
        #expect(!ledger.entries[0].transaction.isDayUnknown)
        #expect(ledger.spent(on: d(12, 11)) == 500)
    }

    @Test("원 가계부에서는 환율로 바꿔 넣는다")
    func otherBookCurrency() throws {
        var ledger = Ledger(currency: .won)
        let entry = try ledger.recordGap(paid: 500, month: today, plan: plan(), on: today)
        #expect(entry.transaction.money == Money(500, .yen))
        #expect(entry.booking == .waitingForRate)
    }

    @Test("저장했다가 읽어도 날짜를 모르는 금액으로 남는다")
    func saved() throws {
        var ledger = Ledger()
        try ledger.recordGap(paid: 500, month: today, plan: plan(), on: today)
        let read = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        #expect(read == ledger)
        #expect(read.entries[0].transaction.isDayUnknown)
    }
}

@Suite("빠진 결제 찾기: 송금 중 지출로 칠 금액")
struct SentSpendingTests {
    private let today = d(12, 13)

    @Test("예시: 10,000엔 중 3,000엔을 정하면 예산에서 3,000엔만 빠지고 차액은 그대로 1,200엔이다")
    func example() throws {
        var ledger = Ledger()
        ledger.record(make(48_800, on: d(12, 5)))
        let before = try #require(plan().status(of: ledger, on: today))
        try ledger.sent(3_000, of: 10_000, month: today, plan: plan(), on: today)

        let after = try #require(plan().status(of: ledger, on: today))
        #expect(after.leftThisMonth == before.leftThisMonth - 3_000)
        #expect(after.spentToday == 0)
        #expect(after.todayShare == (90_000 - 51_800) / 19)
        #expect(ledger.check(paid: 50_000, month: today, plan: plan()).difference == 1_200)
        #expect(ledger.sentSpending(in: today) == SentSpending(oneByOne: 0, extra: 3_000))
    }

    @Test("다시 정하면 더하지 않고 바꾸고, 0이면 없앤다")
    func replace() throws {
        var ledger = Ledger()
        for amount in [3_000, 5_000, 1_000] {
            try ledger.sent(amount, of: 10_000, month: today, plan: plan(), on: today)
            #expect(ledger.sentSpending(in: today).extra == amount)
            #expect(ledger.entries.count == 1)
        }
        let before = ledger
        try ledger.sent(1_000, of: 10_000, month: today, plan: plan(), on: d(12, 20))
        #expect(ledger == before)
        try ledger.sent(0, of: 10_000, month: today, plan: plan(), on: today)
        #expect(ledger.entries.isEmpty)
    }

    @Test("한 건씩 반영한 송금을 따로 알려주고, 합계는 보낸 돈을 넘을 수 없다")
    func limit() throws {
        var ledger = Ledger()
        let friend = make(4_000, on: d(12, 5), "친구", kind: .transferSent)
        ledger.record(friend)
        ledger.record(make(2_000, on: d(12, 6), "친구", kind: .transferSent))
        try ledger.setTransferCounts(true, for: friend.id)
        try ledger.sent(6_000, of: 10_000, month: today, plan: plan(), on: today)
        #expect(ledger.sentSpending(in: today) == SentSpending(oneByOne: 4_000, extra: 6_000))

        let before = ledger
        #expect(throws: Ledger.Failure.exceedsSent) {
            try ledger.sent(6_001, of: 10_000, month: today, plan: plan(), on: today)
        }
        #expect(throws: Ledger.Failure.notAllowed) {
            try ledger.sent(-1, of: 10_000, month: today, plan: plan(), on: today)
        }
        #expect(ledger == before)
    }

    @Test("달마다 따로 정하고, 지난달 것은 이번 달 예산을 바꾸지 않는다")
    func months() throws {
        var ledger = Ledger()
        try ledger.sent(3_000, of: 9_000, month: d(11, 1), plan: plan(), on: today)
        #expect(plan().status(of: ledger, on: today) == plan().status(of: Ledger(), on: today))
        #expect(plan().status(of: ledger, on: d(11, 30))?.leftThisMonth == 87_000)
        try ledger.sent(2_000, of: 9_000, month: today, plan: plan(), on: today)
        #expect(ledger.sentSpending(in: d(11, 1)).extra == 3_000)
        #expect(ledger.sentSpending(in: today).extra == 2_000)
    }
}

@Suite("날짜를 모르는 금액의 내역과 분석")
struct DayUnknownHistoryTests {
    @Test("하루하루의 금액에는 없고 한 달 합계에만 있다")
    func history() throws {
        var ledger = Ledger()
        ledger.record(make(900, on: d(12, 13)))
        try ledger.recordGap(paid: 2_100, month: d(12, 1), plan: plan(), on: d(12, 13))
        try ledger.sent(500, of: 500, month: d(12, 1), plan: plan(), on: d(12, 13))
        let history = ledger.history(ofMonth: d(12, 1))
        #expect(history.daily.reduce(0, +) == 900)
        #expect(history.dayUnknown == 1_700)
        #expect(history.total == 2_600)
        #expect(history.total(through: d(12, 31)) == 900)
    }

    @Test("차액에서 돌려받은 돈도 하루하루의 금액을 바꾸지 않는다")
    func refund() throws {
        var ledger = Ledger()
        let id = try ledger.recordGap(
            paid: 1_200, month: d(12, 1), plan: plan(), on: d(12, 13)).id
        let refund = make(200, on: d(12, 14), kind: .refund)
        ledger.record(refund)
        try ledger.applyRefund(refund.id, to: id)
        let history = ledger.history(ofMonth: d(12, 1))
        #expect(history.daily.allSatisfy { $0 == 0 })
        #expect(history.total == 1_000)
    }

    @Test("끝난 달끼리 비교할 때만 넣고, 지킨 날을 셀 때는 뺀다")
    func analysis() throws {
        var ledger = Ledger()
        for month in [10, 11, 12] { ledger.record(make(1_000, on: d(month, 1))) }
        let kept = ledger.analysis(ofMonth: d(11, 1), today: d(12, 5), plan: plan()).kept
        try ledger.recordGap(paid: 81_000, month: d(11, 1), plan: plan(), on: d(12, 5))

        let november = ledger.analysis(ofMonth: d(11, 1), today: d(12, 5), plan: plan())
        #expect(november.comparison?.spent == 81_000)
        #expect(november.comparison?.previousSpent == 1_000)
        #expect(november.uses.reduce(0) { $0 + $1.amount } == 81_000)
        #expect(november.kept == kept)

        let december = ledger.analysis(ofMonth: d(12, 1), today: d(12, 5), plan: plan())
        #expect(december.comparison?.previousSpent == 1_000)
    }
}

@Suite("빠진 결제 찾기를 무작위로")
struct RandomReportTests {
    @Test("차액을 적으면 같아지고, 오늘 쓴 돈과 다른 기간의 예산은 그대로다", arguments: 1...150)
    func random(seed: UInt64) throws {
        var dice = Dice(state: seed)

        let budget = plan(startDay: CycleStart.choices[dice.roll(0...28)])
        let today = d(11, 1).adding(days: dice.roll(0...90))
        var ledger = Ledger()
        for _ in 0..<dice.roll(0...20) {
            let day = d(10, 1).adding(days: dice.roll(0...d(10, 1).days(until: today)))
            let method = Transaction.Method.allCases[dice.roll(0...2)]
            ledger.record(make(dice.roll(1...9_000), on: day, "가게 \(dice.roll(1...99))", method: method))
        }
        let month = today.firstOfMonth.adding(days: -dice.roll(0...1)).firstOfMonth
        let recorded = ledger.check(paid: 0, month: month, plan: budget).recorded
        let gap = dice.roll(1...20_000)
        let before = try #require(budget.status(of: ledger, on: today))
        let entry = try ledger.recordGap(
            paid: recorded + gap, month: month, plan: budget, on: today)
        let after = try #require(budget.status(of: ledger, on: today))

        #expect(entry.transaction.day.isSameMonth(as: month))
        #expect(ledger.check(paid: recorded + gap, month: month, plan: budget).finding == .same)
        #expect(after.spentToday == before.spentToday)
        let isNow = month.isSameMonth(as: today)
        #expect(after.leftThisMonth == before.leftThisMonth - (isNow ? gap : 0))
        // 하루하루와 합계가 따로 놀지 않는다.
        let cycle = budget.cycle(on: entry.transaction.day)
        let history = ledger.history(of: cycle)
        #expect(history.dayUnknown == gap)
        #expect(history.days.allSatisfy { history.spent(on: $0) == ledger.spent(on: $0) })
        if isNow { #expect(history.total == after.spentThisMonth) }
    }
}
