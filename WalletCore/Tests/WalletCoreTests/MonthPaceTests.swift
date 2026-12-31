import Foundation
import Testing

@testable import WalletCore

// 금액은 모두 지어낸 것이다.

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!
private let today = d(12, 13)

private func d(_ month: Int, _ day: Int, _ year: Int = 2026) -> Day { Day(year, month, day)! }

@discardableResult
private func spend(
    _ amount: Int, on day: Day, kind: Transaction.Kind = .payment, in ledger: inout Ledger
) -> UUID {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = japan
    let noon = calendar.date(
        from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))!
    let new = Transaction(
        kind: kind, method: .cash, amount: amount, name: "", occurredAt: noon, timeZone: japan)!
    ledger.record(new)
    return new.id
}

/// `start`부터 하루에 하나씩. 0이면 안 쓴 날이다.
private func ledger(_ daily: [Int], from start: Day = d(12, 1)) -> Ledger {
    var ledger = Ledger()
    for (index, amount) in daily.enumerated() where amount > 0 {
        spend(amount, on: start.adding(days: index), in: &ledger)
    }
    return ledger
}

private func plan(_ amount: Int = 90_000, from start: Day = d(10, 1)) -> BudgetPlan {
    var plan = BudgetPlan()
    plan.setMonthly(amount, today: start)
    return plan
}

extension Ledger {
    /// `day`가 든 기간의 결과. 넘긴 날은 날짜만 순서대로.
    fileprivate func pace(_ day: Day, on today: Day, _ plan: BudgetPlan) -> (
        over: [Int], kept: MonthAnalysis.Kept?, tomorrow: Int?
    ) {
        let pace = pace(of: plan.cycle(on: day), today: today, plan: plan)
        return (pace.overDays.sorted().map(\.day), pace.kept, pace.tomorrowShare)
    }
}

/// SPEC 12번의 시험값. 1일~12일과 오늘(13일).
private let december = [
    2_860, 1_290, 2_330, 750, 8_120, 2_980, 3_680, 540, 4_200, 1_430, 2_360, 2_460, 1_580,
]

@Suite("하루 몫과 비교: 이번 달")
struct ThisMonthPaceTests {
    @Test("SPEC 12번의 시험값")
    func example() {
        let pace = ledger(december).pace(today, on: today, plan())
        #expect(pace.over == [5, 6, 7, 9])
        #expect(pace.kept == .init(days: 8, total: 12))
        #expect(pace.tomorrow == 3_078)
    }

    @Test("하루 몫을 딱 맞게 쓰면 지킨 날이고, 1엔 더 쓰면 넘긴 날이다")
    func border() {
        // 90,000 ÷ 31 = 2,903엔
        #expect(ledger([2_903]).pace(d(12, 1), on: d(12, 1), plan()).over == [])
        #expect(ledger([2_904]).pace(d(12, 1), on: d(12, 1), plan()).over == [1])
    }

    @Test("오늘 넘긴 것은 진하게 하지만, 지킨 날은 어제까지만 센다")
    func overToday() {
        var spent = december
        spent[12] = 9_000
        let pace = ledger(spent).pace(today, on: today, plan())
        #expect(pace.over == [5, 6, 7, 9, 13])
        #expect(pace.kept == .init(days: 8, total: 12))
        // (90,000 - 42,000) ÷ 18일
        #expect(pace.tomorrow == 2_666)
    }

    @Test("목표가 있으면 홈처럼 이번 달에 모을 돈을 뺀 하루 몫과 비교한다")
    func goal() throws {
        var plan = plan(from: d(12, 1))
        plan.setGoal(Goal(name: "여행", amount: 60_000, start: d(12, 1), until: d(3, 1, 2027))!)
        let ledger = ledger(december)
        let pace = ledger.pace(today, on: today, plan)
        // 15,000엔을 뺀 1일의 하루 몫은 2,419엔이라 1일도 넘긴 날이 된다.
        #expect(pace.over == [1, 5, 6, 7, 9, 11, 12])
        #expect(pace.kept == .init(days: 5, total: 12))
        // (90,000 - 15,000 - 34,580) ÷ 18일
        #expect(pace.tomorrow == 2_245)

        let reserve = try #require(plan.goalProgress(in: ledger, today: today)).toSaveThisMonth
        let preview = plan.preview(
            price: Money(0, .yen), in: ledger, today: today, reserve: reserve,
            rates: ExchangeRates())
        #expect(pace.tomorrow == preview?.tomorrowShare)
    }

    @Test("날짜를 모르는 돈은 홈처럼 적은 날부터 하루 몫에서 빠지고, 그날 쓴 돈으로는 세지 않는다")
    func dayUnknown() throws {
        var ledger = ledger([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 3_000])
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = japan
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 15))!
        let check = ledger.check(paid: 38_000, month: today, plan: plan())
        try ledger.recordDifference(of: check, plan: plan(), now: now, timeZone: japan)
        // (90,000 - 38,000) ÷ 19일 = 2,736엔
        let pace = ledger.pace(today, on: today, plan())
        #expect(pace.over == [13])
        #expect(pace.kept == .init(days: 12, total: 12))
        #expect(pace.tomorrow == 2_722)  // (90,000 - 41,000) ÷ 18일
    }

    @Test("환불받으면 원래 결제한 날이 넘긴 날에서 빠진다")
    func refund() throws {
        var ledger = ledger([1_000, 1_000, 1_000])
        let shoes = spend(8_000, on: d(12, 4), in: &ledger)
        #expect(ledger.pace(today, on: today, plan()).over == [4])
        let refund = spend(8_000, on: d(12, 6), kind: .refund, in: &ledger)
        if ledger.entries.last?.state != .refunded(payment: shoes) {
            try ledger.applyRefund(refund, to: shoes)
        }
        #expect(ledger.pace(today, on: today, plan()).over == [])
    }

    @Test("어제까지가 사흘이 안 되면 지킨 날을 말하지 않는다")
    func tooEarly() {
        let spent = ledger([1_000, 1_000, 1_000])
        #expect(spent.pace(d(12, 3), on: d(12, 3), plan()).kept == nil)
        #expect(spent.pace(d(12, 4), on: d(12, 4), plan()).kept == .init(days: 3, total: 3))
    }

    @Test("지킨 날이 없거나, 기록이 없거나, 이번 달 예산을 넘겼으면 지킨 날을 말하지 않는다")
    func nothingToSay() {
        let always = ledger([5_000, 5_000, 5_000]).pace(d(12, 4), on: d(12, 4), plan())
        #expect(always.over == [1, 2, 3])
        #expect(always.kept == nil)
        #expect(always.tomorrow != nil)

        let empty = Ledger().pace(today, on: today, plan())
        #expect(empty.over == [])
        #expect(empty.kept == nil)
        #expect(empty.tomorrow == nil)

        let broke = ledger([1_000, 1_000, 1_000, 90_000]).pace(d(12, 5), on: d(12, 5), plan())
        #expect(broke.over == [4])
        #expect(broke.kept == nil)
        #expect(broke.tomorrow == nil)
    }

    @Test("예산을 딱 다 썼으면 지킨 날은 말하고, 내일 몫은 0엔이라 보여주지 않는다")
    func allSpent() {
        let pace = ledger([1_000, 1_000, 1_000, 87_000]).pace(d(12, 5), on: d(12, 5), plan())
        #expect(pace.kept == .init(days: 3, total: 4))
        #expect(pace.tomorrow == nil)
    }

    @Test("말일에는 내일 몫이 없고, 그 전날에는 있다")
    func lastDay() {
        let spent = ledger(december)
        #expect(spent.pace(d(12, 30), on: d(12, 30), plan()).tomorrow == 55_420)
        #expect(spent.pace(d(12, 31), on: d(12, 31), plan()).tomorrow == nil)
        #expect(spent.pace(d(12, 31), on: d(12, 31), plan()).kept == .init(days: 26, total: 30))
    }

    @Test("달 중간에 시작했으면 시작한 날부터 본다")
    func startedMidMonth() {
        var plan = plan(from: d(12, 10))
        plan.setFirstMonth(22_000, today: d(12, 10))
        // 22일 동안 하루 1,000엔. 10일은 딱 맞게, 11일은 넘게, 12일은 적게 썼다.
        var spent = ledger([1_000, 1_100, 500], from: d(12, 10))
        spend(50_000, on: d(12, 3), in: &spent)
        let pace = spent.pace(today, on: today, plan)
        #expect(pace.over == [11])
        #expect(pace.kept == .init(days: 2, total: 3))
        #expect(pace.tomorrow == 1_077)  // 19,400 ÷ 18일

        // 시작하기 전의 기록만 있으면 보여줄 것이 없다.
        let before = ledger([50_000]).pace(today, on: today, plan)
        #expect(before.over == [] && before.kept == nil && before.tomorrow == nil)
        // 시차 때문에 오늘이 시작한 날보다 앞이어도 멈추지 않는다.
        #expect(spent.pace(d(12, 9), on: d(12, 9), plan).over == [])
    }

    @Test("생활비를 정하지 않았으면 비교하지 않는다")
    func noBudget() {
        let pace = ledger(december).pace(today, on: today, BudgetPlan())
        #expect(pace.over == [] && pace.kept == nil && pace.tomorrow == nil)
    }

    @Test("시작일이 25일이면 25일부터 다음 달 24일까지로 본다")
    func startDay() {
        var plan = BudgetPlan()
        plan.setStartDay(25, in: Ledger(), today: d(11, 25))
        plan.setMonthly(90_000, today: d(11, 25))
        // 90,000 ÷ 30일 = 3,000엔
        let pace = ledger([3_000, 3_001, 100, 100], from: d(11, 25))
            .pace(d(12, 1), on: d(12, 1), plan)
        #expect(pace.over == [26])
        #expect(pace.kept == .init(days: 5, total: 6))
        #expect(pace.tomorrow == 3_643)  // 83,799 ÷ 23일
    }
}

@Suite("하루 몫과 비교: 끝난 달")
struct PastMonthPaceTests {
    @Test("그 달의 생활비로만 비교하고, 문장과 내일 몫은 없다")
    func december() {
        let spent = ledger(WalletCoreTests.december)
        let january = d(1, 5, 2027)
        let pace = spent.pace(today, on: january, plan())
        #expect(pace.over == [5, 6, 7, 9])
        #expect(pace.kept == nil)
        #expect(pace.tomorrow == nil)

        var withGoal = plan()
        withGoal.setGoal(
            Goal(name: "여행", amount: 60_000, start: d(12, 1), until: d(3, 1, 2027))!)
        #expect(spent.pace(today, on: january, withGoal).over == [5, 6, 7, 9])
    }

    @Test("넘긴 날과 분석의 지킨 날을 더하면 그 달의 날 수다")
    func matchesAnalysis() throws {
        let spent = ledger(WalletCoreTests.december)
        let january = d(1, 5, 2027)
        let analysis = spent.analysis(ofMonth: today, today: january, plan: plan())
        let kept = try #require(analysis.kept)
        #expect(kept.total == 31)
        #expect(kept.days + spent.pace(today, on: january, plan()).over.count == 31)
    }

    @Test("생활비가 없던 달과, 시작하기 전의 날에는 넘긴 날이 없다")
    func noBudget() {
        let spent = ledger([50_000, 50_000], from: d(11, 3))
        #expect(spent.pace(d(11, 1), on: today, BudgetPlan()).over == [])
        #expect(spent.pace(d(11, 1), on: today, plan(from: d(12, 1))).over == [])
        var midMonth = plan(from: d(11, 4))
        midMonth.setFirstMonth(30_000, today: d(11, 4))
        #expect(spent.pace(d(11, 1), on: today, midMonth).over == [4])
    }
}
