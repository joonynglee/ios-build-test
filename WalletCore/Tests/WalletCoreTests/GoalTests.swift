import Foundation
import Testing

@testable import WalletCore

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!
private let today = Day(2026, 12, 13)!
private let december = Day(2026, 12, 1)!

private func osaka(
    _ amount: Int = 60_000, start: Day = december, until: Day = Day(2027, 3, 1)!
) -> Goal { Goal(name: "오사카 여행", amount: amount, start: start, until: until)! }

/// 금액은 모두 지어낸 것이다.
private func spend(_ amount: Int, on day: Day, in ledger: inout Ledger) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = japan
    let noon = calendar.date(
        from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))!
    ledger.record(
        Transaction(
            kind: .payment, method: .cash, amount: amount, name: "가게", occurredAt: noon,
            timeZone: japan)!)
}

/// 12월 13일, 월 예산 90,000엔, 어제까지 33,000엔.
private func start(from month: Day = december) -> (ledger: Ledger, plan: BudgetPlan) {
    var ledger = Ledger()
    spend(33_000, on: Day(2026, 12, 5)!, in: &ledger)
    var plan = BudgetPlan()
    plan.setMonthly(90_000, today: month)
    return (ledger, plan)
}

@Suite("SPEC 11번의 꼭 넣을 테스트")
struct GoalTableTests {
    private func share(_ plan: BudgetPlan, _ ledger: Ledger) -> Int {
        ledger.budgetStatus(
            monthlyBudget: 90_000, today: today,
            reserve: plan.goalProgress(in: ledger, today: today)?.toSaveThisMonth ?? 0
        ).todayShare
    }

    @Test("목표가 없으면 오늘 몫은 3,000엔이다")
    func noGoal() {
        let (ledger, plan) = start()
        #expect(plan.goalProgress(in: ledger, today: today) == nil)
        #expect(share(plan, ledger) == 3_000)
    }

    @Test("60,000엔을 내년 3월까지, 모은 돈이 없으면 15,000엔을 모으고 하루 790엔을 덜 쓴다")
    func nothingSaved() throws {
        let (ledger, saved) = start()
        var plan = saved
        plan.setGoal(osaka())
        let progress = try #require(plan.goalProgress(in: ledger, today: today))
        #expect(progress.toSaveThisMonth == 15_000)
        #expect(progress.lessPerDay == 790)
        #expect(progress.months.isEmpty)
        #expect(share(plan, ledger) == 2_210)

        // 목표를 지우면 바로 원래대로 돌아온다.
        plan.setGoal(nil)
        #expect(share(plan, ledger) == 3_000)
    }

    @Test("23,400엔을 모았으면 9,150엔을 모으고 하루 482엔을 덜 쓴다")
    func someSaved() throws {
        var (ledger, plan) = start(from: Day(2026, 10, 1)!)
        spend(78_800, on: Day(2026, 10, 20)!, in: &ledger)
        spend(77_800, on: Day(2026, 11, 20)!, in: &ledger)
        plan.setGoal(osaka(start: Day(2026, 10, 1)!))
        let progress = try #require(plan.goalProgress(in: ledger, today: today))
        #expect(progress.months.map(\.saved) == [11_200, 12_200])
        #expect(progress.saved == 23_400)
        #expect(progress.left == 36_600)
        #expect(progress.percent == 39)
        #expect(progress.toSaveThisMonth == 9_150)
        #expect(progress.lessPerDay == 482)
        #expect(share(plan, ledger) == 2_518)
    }
}

@Suite("목표")
struct GoalTests {
    @Test("이번 달에 모을 돈은 올림해서, 그대로 모으면 마지막 달에 반드시 다 모인다")
    func roundsUp() throws {
        let (ledger, plan) = start()
        let progress = try #require(plan.progress(of: osaka(10_001), in: ledger, today: today))
        #expect(progress.toSaveThisMonth == 2_501)
        let last = try #require(
            plan.progress(of: osaka(10_001, until: december), in: ledger, today: today))
        #expect(last.toSaveThisMonth == 10_001)
    }

    @Test("예산보다 많이 쓴 달은 0엔으로 세고, 목표를 정하기 전 달은 세지 않는다")
    func monthsCounted() throws {
        var (ledger, plan) = start(from: Day(2026, 9, 1)!)
        spend(95_000, on: Day(2026, 10, 20)!, in: &ledger)
        spend(77_800, on: Day(2026, 11, 20)!, in: &ledger)
        plan.setGoal(osaka(start: Day(2026, 10, 1)!))
        let progress = try #require(plan.goalProgress(in: ledger, today: today))
        #expect(
            progress.months == [
                .init(cycle: Cycle(monthOf: Day(2026, 10, 1)!), saved: 0),
                .init(cycle: Cycle(monthOf: Day(2026, 11, 1)!), saved: 12_200),
            ])

        // 지난달 기록이 바뀌면 모은 돈도 맞춰진다.
        spend(2_200, on: Day(2026, 11, 30)!, in: &ledger)
        #expect(plan.goalProgress(in: ledger, today: today)?.saved == 10_000)
    }

    @Test("달 중간에 시작한 달은 말일까지 쓸 돈에서 남긴 만큼만 센다")
    func firstMonth() throws {
        var ledger = Ledger()
        spend(50_000, on: Day(2026, 11, 3)!, in: &ledger)
        spend(20_000, on: Day(2026, 11, 25)!, in: &ledger)
        var plan = BudgetPlan()
        plan.setMonthly(90_000, today: Day(2026, 11, 20)!)
        plan.setFirstMonth(26_000, today: Day(2026, 11, 20)!)
        plan.setGoal(osaka(start: Day(2026, 11, 20)!))
        #expect(plan.goalProgress(in: ledger, today: today)?.saved == 6_000)
    }

    @Test("다 모았으면 더 빼지 않는다")
    func finished() throws {
        var (ledger, plan) = start(from: Day(2026, 11, 1)!)
        spend(77_800, on: Day(2026, 11, 20)!, in: &ledger)
        plan.setGoal(osaka(12_200, start: Day(2026, 11, 1)!))
        let progress = try #require(plan.goalProgress(in: ledger, today: today))
        #expect(progress.left == 0)
        #expect(progress.percent == 100)
        #expect(progress.toSaveThisMonth == 0)
        #expect(progress.lessPerDay == 0)
        #expect(!progress.isLate)
    }

    @Test("정한 달이 지났는데 다 모으지 못했으면 더 빼지 않고 늦었다고 알려준다")
    func late() throws {
        var (ledger, plan) = start(from: Day(2026, 11, 1)!)
        spend(77_800, on: Day(2026, 11, 20)!, in: &ledger)
        plan.setGoal(osaka(start: Day(2026, 11, 1)!, until: Day(2026, 11, 1)!))
        let progress = try #require(plan.goalProgress(in: ledger, today: today))
        #expect(progress.isLate)
        #expect(progress.toSaveThisMonth == 0)
        #expect(progress.left == 47_800)
        // 지난 달까지로는 다시 정할 수 없고, 늦추면 된다.
        #expect(!plan.canSet(plan.goal!, in: ledger, today: today))
        #expect(plan.canSet(osaka(start: Day(2026, 11, 1)!), in: ledger, today: today))
    }

    @Test("이번 달 남은 생활비보다 많이 모아야 하면 정할 수 없다")
    func tooMuch() {
        var (ledger, plan) = start()
        // 이번 달 남은 생활비는 57,000엔이고, 넉 달로 나눈다.
        #expect(plan.canSet(osaka(228_000), in: ledger, today: today))
        #expect(!plan.canSet(osaka(228_001), in: ledger, today: today))
        #expect(plan.progress(of: osaka(228_001), in: ledger, today: today)?.exceedsBudget == true)

        // 이미 다 쓴 달에도 목표를 줄이거나 늦출 수는 있지만, 늘릴 수는 없다.
        plan.setGoal(osaka())
        spend(57_000, on: today, in: &ledger)
        #expect(plan.canSet(osaka(50_000), in: ledger, today: today))
        #expect(plan.canSet(osaka(until: Day(2027, 6, 1)!), in: ledger, today: today))
        #expect(!plan.canSet(osaka(70_000), in: ledger, today: today))
    }

    @Test("미리보기도 모을 돈을 뺀 몫을 쓰지만, 이번 달 예산을 넘었는지는 월 예산으로 본다")
    func preview() throws {
        var (ledger, _) = start()
        let preview = ledger.preview(
            price: 1_000, monthlyBudget: 90_000, today: today, reserve: 15_000)
        #expect(preview.afterBuying.leftToday == 1_210)
        #expect(preview.tomorrowShare == (90_000 - 15_000 - 34_000) / 18)
        #expect(
            ledger.preview(price: 57_000, monthlyBudget: 90_000, today: today, reserve: 15_000)
                .overMonthlyBudget == 0)
        spend(1_000, on: today, in: &ledger)
        #expect(
            preview.afterBuying
                == ledger.budgetStatus(monthlyBudget: 90_000, today: today, reserve: 15_000))
    }

    @Test("이름과 금액이 있어야 하고, 끝나는 달이 시작한 달보다 앞일 수 없다")
    func invalid() {
        #expect(Goal(name: "  ", amount: 1, start: december, until: december) == nil)
        #expect(Goal(name: "여행", amount: 0, start: december, until: december) == nil)
        #expect(
            Goal(name: "여행", amount: 1, start: december, until: Day(2026, 11, 1)!) == nil)
        #expect(Goal(name: " 여행 ", amount: 1, start: today, until: today)?.name == "여행")
    }

    @Test("생활비와 함께 저장되고, 목표를 넣기 전에 저장한 것도 읽는다")
    func saving() throws {
        var (_, plan) = start()
        let old = try JSONEncoder().encode(plan)
        #expect(try JSONDecoder().decode(BudgetPlan.self, from: old).goal == nil)
        plan.setGoal(osaka())
        let saved = try JSONEncoder().encode(plan)
        #expect(try JSONDecoder().decode(BudgetPlan.self, from: saved) == plan)
    }

    @Test("가계부 통화를 바꾸면 목표 금액은 오늘의 환율로 바뀌고, 이름과 달은 그대로다")
    func changeCurrency() throws {
        var (_, plan) = start()
        plan.setGoal(osaka())
        let request = RateRequest(from: .yen, to: .won, day: today)
        #expect(plan.ratesNeeded(toChangeTo: .won, today: today) == [request])
        var rates = ExchangeRates()
        rates.add(
            ExchangeRate(from: .yen, to: .won, value: Decimal(string: "8.2")!, day: today)!,
            for: today)
        try plan.changeCurrency(to: .won, today: today, rates: rates)
        #expect(plan.goal == osaka(492_000))
    }

    @Test("달 수를 센다")
    func months() {
        #expect(december.months(until: Day(2027, 3, 31)!) == 3)
        #expect(today.months(until: december) == 0)
        #expect(december.months(until: Day(2026, 11, 30)!) == -1)
        #expect(today.adding(months: 0) == december)
        #expect(today.adding(months: 3) == Day(2027, 3, 1)!)
    }

    @Test("목표는 9자리까지 넣을 수 있다")
    func longAmount() {
        var input = AmountInput(.won, maxDigits: Goal.maxDigits)
        for _ in 0..<10 { input.press(.digit(9)) }
        #expect(input.amount == 999_999_999)
    }
}
