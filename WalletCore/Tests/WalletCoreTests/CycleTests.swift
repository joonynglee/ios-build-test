import Foundation
import Testing

@testable import WalletCore

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!

private func d(_ month: Int, _ day: Int, _ year: Int = 2026) -> Day { Day(year, month, day)! }

private func noon(_ day: Day) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = japan
    return calendar.date(
        from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))!
}

private func spend(_ amount: Int, on day: Day, in ledger: inout Ledger) {
    guard amount > 0 else { return }
    _ = try! ledger.enterPayment(
        amount: amount, method: .cash, purpose: "", occurredAt: noon(day), timeZone: japan,
        isSeparate: true)
}

/// 12월 13일, 생활비 90,000엔, 어제까지 33,000엔. SPEC.md 11번의 예와 같다.
private func december() -> (BudgetPlan, Ledger, Day) {
    var plan = BudgetPlan()
    plan.setMonthly(90_000, today: d(10, 1))
    var ledger = Ledger()
    spend(80_000, on: d(10, 20), in: &ledger)
    spend(77_800, on: d(11, 20), in: &ledger)
    spend(33_000, on: d(12, 5), in: &ledger)
    return (plan, ledger, d(12, 13))
}

@Suite("날짜 세기")
struct DayMathTests {
    @Test("하루씩 넘긴 것과 한 번에 더한 것이 같고, 거꾸로도 같다")
    func adding() {
        let start = d(1, 1, 2023)
        var day = start
        // 2024년 2월 29일을 지난다.
        for count in 0...1_200 {
            #expect(start.adding(days: count) == day)
            #expect(day.adding(days: -count) == start)
            #expect(start.days(until: day) == count)
            #expect(day.days(until: start) == -count)
            day = day == day.lastOfMonth ? day.nextMonth : Day(day.year, day.month, day.day + 1)!
        }
    }
}

@Suite("생활비 기간")
struct CycleTests {
    private func plan(_ startDay: Int) -> BudgetPlan {
        var plan = BudgetPlan()
        plan.setStartDay(startDay, in: Ledger(), today: d(1, 1))
        return plan
    }

    @Test("처음에는 달력의 한 달이다")
    func usual() {
        let cycle = BudgetPlan().cycle(on: d(2, 10))
        #expect(cycle == Cycle(start: d(2, 1), end: d(2, 28)))
        #expect(cycle.isCalendarMonth && cycle.days == 28)
    }

    @Test("25일로 정하면 25일부터 다음 달 24일까지다. 해를 넘겨도 같다")
    func payday() {
        let plan = plan(25)
        #expect(plan.startDay == 25)
        #expect(plan.cycle(on: d(12, 24)) == Cycle(start: d(11, 25), end: d(12, 24)))
        let next = Cycle(start: d(12, 25), end: d(1, 24, 2027))
        #expect(plan.cycle(on: d(12, 25)) == next)
        #expect(plan.cycle(on: d(1, 24, 2027)) == next)
        #expect(!next.isCalendarMonth && next.days == 31)
        #expect(plan.cycle(before: next).end == d(12, 24))
        #expect(plan.cycle(after: next).start == d(1, 25, 2027))
    }

    @Test("말일로 정하면 짧은 달에서도 말일에 시작한다")
    func lastDay() {
        let plan = plan(CycleStart.lastDay)
        #expect(plan.cycle(on: d(2, 27)) == Cycle(start: d(1, 31), end: d(2, 27)))
        #expect(plan.cycle(on: d(2, 28)) == Cycle(start: d(2, 28), end: d(3, 30)))
        #expect(plan.cycle(on: d(4, 30)) == Cycle(start: d(4, 30), end: d(5, 30)))
    }

    @Test("고를 수 있는 날은 1일부터 28일과 말일이다")
    func choices() {
        #expect(CycleStart.choices.count == 29)
        #expect(!CycleStart.choices.contains(29) && !CycleStart.choices.contains(30))
    }

    @Test("기간 중간에 생활비를 처음 정하면 마지막 날까지 쓸 돈도 묻는다")
    func asks() {
        var plan = plan(25)
        #expect(!plan.asksFirstMonth(today: d(12, 25)))
        #expect(plan.asksFirstMonth(today: d(12, 26)))
        plan.setMonthly(90_000, today: d(12, 26))
        plan.setFirstMonth(30_000, today: d(12, 26))
        #expect(plan.period(on: d(1, 24, 2027)) == .init(start: d(12, 26), amount: 30_000))
        #expect(plan.period(on: d(1, 25, 2027)) == .init(start: d(1, 25, 2027), amount: 90_000))
    }
}

@Suite("생활비 시작일 바꾸기")
struct StartDayTests {
    @Test("이번 기간을 새 시작일 전날까지로 줄이고, 오늘 쓸 수 있는 돈은 그대로다")
    func shorter() throws {
        var (plan, ledger, today) = december()
        #expect(plan.status(of: ledger, on: today)?.todayShare == 3_000)
        plan.setStartDay(25, in: ledger, today: today)

        #expect(plan.cycle(on: today) == Cycle(start: d(12, 1), end: d(12, 24)))
        #expect(plan.cycle(on: d(12, 25)) == Cycle(start: d(12, 25), end: d(1, 24, 2027)))
        let status = try #require(plan.status(of: ledger, on: today))
        #expect(status.todayShare == 3_000)
        // 24일까지 열이틀 동안 하루 3,000엔씩, 쓴 돈까지 더해 69,000엔.
        #expect(status.leftThisMonth == 36_000)
        #expect(plan.firstMonth(on: today)?.amount == 69_000)
        #expect(plan.status(of: ledger, on: d(12, 25))?.monthlyBudget == 90_000)
        #expect(plan.monthlyAmount(on: today) == 90_000)
    }

    @Test("새 시작일이 이미 지났으면 다음 달까지 늘린다")
    func longer() {
        var (plan, ledger, today) = december()
        plan.setStartDay(10, in: ledger, today: today)
        #expect(plan.cycle(on: today) == Cycle(start: d(12, 1), end: d(1, 9, 2027)))
        #expect(plan.cycle(on: d(1, 1, 2027)) == plan.cycle(on: today))
        #expect(plan.status(of: ledger, on: today)?.todayShare == 3_000)
    }

    @Test("오늘이 새 시작일이면 이번 기간이 다음 달 전날까지 이어진다")
    func sameDay() {
        var (plan, ledger, today) = december()
        plan.setStartDay(13, in: ledger, today: today)
        #expect(plan.cycle(on: today).end == d(1, 12, 2027))
        #expect(plan.status(of: ledger, on: today)?.todayShare == 3_000)
    }

    @Test("지난 기간의 결과는 바뀌지 않는다")
    func pastStays() {
        var (plan, ledger, today) = december()
        plan.setGoal(Goal(name: "여행", amount: 60_000, start: d(10, 1), until: d(3, 1, 2027)))
        let october = ledger.analysis(ofMonth: d(10, 5), today: today, plan: plan)
        let november = ledger.analysis(ofMonth: d(11, 5), today: today, plan: plan)
        let saved = plan.goalProgress(in: ledger, today: today)?.months

        plan.setStartDay(25, in: ledger, today: today)
        #expect(ledger.analysis(ofMonth: d(10, 5), today: today, plan: plan) == october)
        #expect(ledger.analysis(ofMonth: d(11, 5), today: today, plan: plan) == november)
        #expect(plan.goalProgress(in: ledger, today: today)?.months == saved)
        #expect(saved?.map(\.saved) == [10_000, 12_200])
        #expect(plan.cycle(on: d(11, 30)).isCalendarMonth)
    }

    @Test("목표가 있어도 오늘 쓸 수 있는 돈은 그대로다")
    func withGoal() throws {
        var (plan, ledger, today) = december()
        plan.setGoal(Goal(name: "여행", amount: 60_000, start: today, until: d(3, 1, 2027)))
        func share() throws -> Int {
            let reserve = try #require(plan.goalProgress(in: ledger, today: today)).toSaveThisMonth
            return try #require(plan.status(of: ledger, on: today, reserve: reserve)).todayShare
        }
        #expect(try share() == 2_210)
        for day in [25, 10, 5, 31, 25] {
            plan.setStartDay(day, in: ledger, today: today)
            #expect(try share() == 2_210)
        }
    }

    @Test("같은 기간 안에 원래대로 되돌리면 처음과 똑같다")
    func revert() {
        var (plan, ledger, today) = december()
        let before = plan
        plan.setStartDay(25, in: ledger, today: today)
        plan.setStartDay(10, in: ledger, today: today)
        plan.setStartDay(1, in: ledger, today: today)
        #expect(plan == before)

        // 기간 중간에 시작해서 따로 정한 금액이 있을 때도 같다.
        plan = BudgetPlan()
        plan.setMonthly(90_000, today: today)
        plan.setFirstMonth(38_000, today: today)
        let started = plan
        plan.setStartDay(20, in: ledger, today: today)
        #expect(plan.firstMonth(on: today) == .init(start: today, amount: 14_000))
        plan.setStartDay(1, in: ledger, today: today)
        #expect(plan == started)
    }

    @Test("생활비를 정하기 전에는 지난 기간까지 모두 새 시작일로 본다")
    func beforeBudget() {
        var plan = BudgetPlan()
        plan.setStartDay(25, in: Ledger(), today: d(12, 13))
        #expect(plan.cycle(on: d(6, 1)) == Cycle(start: d(5, 25), end: d(6, 24)))
        #expect(plan.period(on: d(12, 13)) == nil)
    }

    @Test("늘린 기간이 원래 기간을 지난 뒤에는 되돌리지 않고 이어서 바꾼다")
    func tooLateToRevert() {
        var (plan, ledger, today) = december()
        plan.setStartDay(10, in: ledger, today: today)
        let later = d(1, 5, 2027)
        let share = plan.status(of: ledger, on: later)?.todayShare
        let isUndone = plan.setStartDay(1, in: ledger, today: later)
        #expect(!isUndone)
        #expect(plan.cycle(on: later) == Cycle(start: d(12, 1), end: d(1, 31, 2027)))
        #expect(plan.status(of: ledger, on: later)?.todayShare == share)
        #expect(plan.cycle(on: d(2, 3, 2027)).isCalendarMonth)
    }

    @Test("이미 생활비를 넘겼으면 넘긴 만큼 그대로 이어진다")
    func overspent() throws {
        var (plan, ledger, today) = december()
        spend(60_000, on: d(12, 6), in: &ledger)
        plan.setStartDay(25, in: ledger, today: today)
        let status = try #require(plan.status(of: ledger, on: today))
        #expect(status.todayShare == 0)
        #expect(status.leftThisMonth == -3_000)
    }

    @Test("길이가 달라진 기간은 끝난 뒤 비교하지 않는다")
    func noComparison() {
        var (plan, ledger, today) = december()
        plan.setStartDay(25, in: ledger, today: today)
        // 24일짜리 12월과 30일짜리 11월, 31일짜리 다음 기간과 24일짜리 12월.
        #expect(
            ledger.analysis(ofMonth: d(12, 13), today: d(12, 26), plan: plan).comparison == nil)
        spend(500, on: d(12, 26), in: &ledger)
        #expect(
            ledger.analysis(ofMonth: d(12, 26), today: d(12, 26), plan: plan).comparison == nil)
        // 진행 중일 때는 같은 날 수끼리 비교한다.
        let now = ledger.analysis(ofMonth: today, today: today, plan: plan).comparison
        #expect(now?.previousDay == d(11, 13))
    }

    @Test("25일에 시작하는 기간끼리는 같은 날 수까지 비교한다")
    func comparison() throws {
        var plan = BudgetPlan()
        plan.setStartDay(25, in: Ledger(), today: d(9, 1))
        plan.setMonthly(90_000, today: d(9, 25))
        var ledger = Ledger()
        spend(1_000, on: d(9, 25), in: &ledger)
        spend(4_000, on: d(10, 28), in: &ledger)
        spend(9_000, on: d(11, 10), in: &ledger)
        spend(3_000, on: d(11, 27), in: &ledger)

        let now = try #require(
            ledger.analysis(ofMonth: d(11, 28), today: d(11, 28), plan: plan).comparison)
        #expect((now.day, now.previousDay) == (d(11, 28), d(10, 28)))
        #expect((now.spent, now.previousSpent) == (3_000, 4_000))
        let last = ledger.analysis(ofMonth: d(11, 1), today: d(11, 28), plan: plan)
        #expect(last.comparison?.spent == 13_000)
        #expect(last.kept?.total == 31)
        #expect(ledger.history(of: plan.cycle(on: d(11, 1))).total == 13_000)
    }

    @Test("목표는 그 달 말일까지 끝나는 기간으로 나눈다")
    func goalMonths() throws {
        var plan = BudgetPlan()
        plan.setStartDay(25, in: Ledger(), today: d(9, 1))
        plan.setMonthly(90_000, today: d(12, 25))
        let today = d(12, 25)
        #expect(plan.firstGoalMonth(today: today) == d(1, 1, 2027))
        // 1월 24일, 2월 24일, 3월 24일에 끝나는 세 기간.
        let goal = Goal(name: "여행", amount: 30_000, start: today, until: d(3, 1, 2027))!
        #expect(plan.progress(of: goal, in: Ledger(), today: today)?.toSaveThisMonth == 10_000)
        let soon = Goal(name: "여행", amount: 30_000, start: today, until: d(1, 1, 2027))!
        #expect(plan.progress(of: soon, in: Ledger(), today: today)?.toSaveThisMonth == 30_000)
        #expect(plan.canSet(soon, in: Ledger(), today: today))
    }

    @Test("미리보기의 내일 몫도 기간의 마지막 날까지로 나눈다")
    func preview() throws {
        var (plan, ledger, today) = december()
        plan.setStartDay(25, in: ledger, today: today)
        let rates = ExchangeRates()
        let preview = try #require(
            plan.preview(price: Money(3_000, .yen), in: ledger, today: today, rates: rates))
        #expect(preview.afterBuying.leftToday == 0)
        #expect(preview.tomorrowShare == 3_000)
        #expect(
            plan.preview(price: Money(1, .yen), in: ledger, today: d(12, 24), rates: rates)?
                .tomorrowShare == nil)
    }

    @Test("가계부 통화를 바꾸면 따로 정한 금액도 바뀌고, 기간은 그대로다")
    func currency() throws {
        var (plan, ledger, today) = december()
        plan.setStartDay(25, in: ledger, today: today)
        var rates = ExchangeRates()
        for request in plan.ratesNeeded(toChangeTo: .won, today: today) {
            rates.add(ExchangeRate(from: .yen, to: .won, value: 10, day: request.day)!, for: request.day)
        }
        let cycles = [d(11, 3), today, d(12, 30)].map { plan.cycle(on: $0) }
        try plan.changeCurrency(to: .won, today: today, rates: rates)
        #expect(plan.period(on: today)?.amount == 690_000)
        #expect(plan.period(on: d(11, 3))?.amount == 900_000)
        #expect(plan.period(on: d(12, 30))?.amount == 900_000)
        #expect([d(11, 3), today, d(12, 30)].map { plan.cycle(on: $0) } == cycles)
        plan.setStartDay(1, in: ledger, today: today)
        #expect(plan.period(on: today)?.amount == 900_000)
    }

    @Test("저장했다가 다시 읽어도 같다")
    func codable() throws {
        var (plan, ledger, today) = december()
        plan.setStartDay(25, in: ledger, today: today)
        plan.setRecurring(
            RecurringPayment(
                name: "음악", money: Money(980, .yen), day: 31, isInBudget: true, today: today)!)
        plan.payRecurring(into: &ledger, today: d(12, 31), timeZone: japan)
        let read = try JSONDecoder().decode(BudgetPlan.self, from: JSONEncoder().encode(plan))
        #expect(read == plan)
    }

    @Test("시작일을 아무 때나 바꿔도 날이 겹치거나 빠지지 않고, 지난 기간과 오늘 몫은 그대로다", arguments: 1...150)
    func random(seed: Int) throws {
        var dice = Dice(state: UInt64(41_000 + seed))
        var today = Day(2026, dice.roll(1...12), dice.roll(1...28))!
        let first = today
        var plan = BudgetPlan()
        if dice.chance(50) {
            plan.setStartDay(
                CycleStart.choices.randomElement(using: &dice)!, in: Ledger(), today: today)
        }
        plan.setMonthly(dice.roll(30_000...200_000), today: today)
        if dice.chance(50) { plan.setFirstMonth(dice.roll(5_000...100_000), today: today) }
        var ledger = Ledger()
        /// 끝난 기간과 그때의 결과.
        var undone = 0
        var ended: [(cycle: Cycle, period: BudgetPlan.Period?, status: BudgetStatus?)] = []

        for _ in 0..<200 {
            if dice.chance(6) {
                let before = try #require(plan.status(of: ledger, on: today))
                // 되돌리는 일도 자주 나오게 몇 개 중에서만 고른다.
                let isUndone = plan.setStartDay(
                    [1, 10, 25, 31, dice.roll(1...28)].randomElement(using: &dice)!, in: ledger,
                    today: today)
                let after = try #require(plan.status(of: ledger, on: today))
                if isUndone { undone += 1 } else { #expect(after.todayShare == before.todayShare) }
                #expect(after.spentThisMonth == before.spentThisMonth)
            }
            if dice.chance(3) { plan.setMonthly(dice.roll(30_000...200_000), today: today) }
            if dice.chance(60) { spend(dice.roll(1...6_000), on: today, in: &ledger) }

            let cycle = plan.cycle(on: today)
            #expect(cycle.contains(today) && today.days(until: cycle.end) <= 31)
            #expect(plan.cycle(on: cycle.start) == cycle && plan.cycle(on: cycle.end) == cycle)
            #expect(plan.cycle(after: cycle).start == cycle.end.adding(days: 1))
            #expect(plan.cycle(before: cycle).end == cycle.start.yesterday)
            #expect(try #require(plan.period(on: today)).start >= cycle.start)
            if today == cycle.end {
                ended.append((cycle, plan.period(on: today), plan.status(of: ledger, on: today)))
            }
            today = today.adding(days: 1)
        }
        for old in ended {
            #expect(plan.cycle(on: old.cycle.start) == old.cycle)
            #expect(plan.cycle(on: old.cycle.end) == old.cycle)
            #expect(plan.period(on: old.cycle.end) == old.period)
            #expect(plan.status(of: ledger, on: old.cycle.end) == old.status)
        }
        #expect(ended.first?.cycle.contains(first) == true)
        #expect(
            try JSONDecoder().decode(BudgetPlan.self, from: JSONEncoder().encode(plan)) == plan)
    }

    @Test("하루 몫만큼 매일 쓰면 기간의 마지막 날에 정확히 0이 된다", arguments: [1, 10, 25, 31])
    func endsAtZero(startDay: Int) throws {
        var plan = BudgetPlan()
        plan.setStartDay(startDay, in: Ledger(), today: d(1, 1))
        var today = plan.cycle(on: d(2, 15)).start
        plan.setMonthly(50_000, today: today)
        var ledger = Ledger()
        let end = plan.cycle(on: today).end
        while today <= end {
            spend(try #require(plan.status(of: ledger, on: today)).todayShare, on: today, in: &ledger)
            today = today.adding(days: 1)
        }
        #expect(plan.status(of: ledger, on: end)?.leftThisMonth == 0)
    }
}
