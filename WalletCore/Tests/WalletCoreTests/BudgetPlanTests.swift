import Foundation
import Testing

@testable import WalletCore

private func day(_ month: Int, _ day: Int) -> Day { Day(2026, month, day)! }

@Suite("생활비 정하기")
struct BudgetPlanTests {
    @Test("정하기 전에는 금액이 없다")
    func empty() {
        let plan = BudgetPlan()
        #expect(plan.monthlyAmount(on: day(6, 1)) == nil)
        #expect(plan.period(on: day(6, 1)) == nil)
        #expect(plan.firstMonth(on: day(6, 1)) == nil)
    }

    @Test("1일에 정하면 그 달부터 계속 쓴다")
    func fromFirstDay() {
        var plan = BudgetPlan()
        #expect(!plan.asksFirstMonth(today: day(6, 1)))
        plan.setMonthly(90_000, today: day(6, 1))

        #expect(plan.period(on: day(6, 30)) == .init(start: day(6, 1), amount: 90_000))
        #expect(plan.period(on: day(9, 15)) == .init(start: day(9, 1), amount: 90_000))
        #expect(plan.monthlyAmount(on: day(5, 31)) == nil)
    }

    @Test("금액을 바꾸면 이번 달부터 바뀌고 지난달은 그대로다")
    func change() {
        var plan = BudgetPlan()
        plan.setMonthly(90_000, today: day(6, 1))
        plan.setMonthly(80_000, today: day(7, 10))
        plan.setMonthly(70_000, today: day(7, 20))

        #expect(plan.monthlyAmount(on: day(6, 30)) == 90_000)
        #expect(plan.monthlyAmount(on: day(7, 1)) == 70_000)
        #expect(plan.monthly.count == 2)
        #expect(!plan.asksFirstMonth(today: day(7, 20)))
    }

    @Test("달 중간에 시작하면 그 달은 말일까지 쓸 돈으로, 다음 달부터는 한 달 생활비로 계산한다")
    func midMonth() {
        var plan = BudgetPlan()
        #expect(plan.asksFirstMonth(today: day(6, 29)))
        plan.setMonthly(90_000, today: day(6, 29))
        plan.setFirstMonth(6_000, today: day(6, 29))

        #expect(plan.period(on: day(6, 30)) == .init(start: day(6, 29), amount: 6_000))
        #expect(plan.monthlyAmount(on: day(6, 30)) == 90_000)
        #expect(plan.period(on: day(7, 1)) == .init(start: day(7, 1), amount: 90_000))
        #expect(plan.firstMonth(on: day(7, 1)) == nil)
    }

    @Test("말일까지 쓸 돈을 고쳐도 시작한 날은 그대로다")
    func changeFirstMonth() {
        var plan = BudgetPlan()
        plan.setMonthly(90_000, today: day(6, 20))
        plan.setFirstMonth(30_000, today: day(6, 20))
        plan.setFirstMonth(25_000, today: day(6, 25))

        #expect(plan.period(on: day(6, 25)) == .init(start: day(6, 20), amount: 25_000))
    }

    @Test("시작하기 전 날짜의 기록은 그 달 예산에서 빼지 않는다")
    func beforeStart() throws {
        let japan = TimeZone(secondsFromGMT: 9 * 3600)!
        // 2026-06-01 12:00 (일본)
        let june1 = Date(timeIntervalSince1970: 1_780_282_800)
        var ledger = Ledger()
        for (date, amount) in [(10, 5_000), (20, 1_000), (21, 400)] {
            _ = try ledger.enterPayment(
                amount: amount, method: .cash, purpose: "",
                occurredAt: june1 + Double(date - 1) * 86_400, timeZone: japan)
        }

        // 20일부터 11,000엔. 21일에는 10,000엔을 열흘로 나눈다.
        let status = ledger.budgetStatus(
            monthlyBudget: 11_000, today: day(6, 21), since: day(6, 20))
        #expect(status.todayShare == 1_000)
        #expect(status.leftToday == 600)
        #expect(status.spentThisMonth == 1_400)

        let preview = ledger.preview(
            price: 100, monthlyBudget: 11_000, today: day(6, 21), since: day(6, 20))
        #expect(preview.afterBuying.leftToday == 500)
        #expect(ledger.spent(on: day(6, 10)) == 5_000)
    }

    @Test("저장했다가 다시 읽어도 같다")
    func codable() throws {
        var plan = BudgetPlan()
        plan.setMonthly(90_000, today: day(6, 20))
        plan.setFirstMonth(30_000, today: day(6, 20))
        let data = try JSONEncoder().encode(plan)
        #expect(try JSONDecoder().decode(BudgetPlan.self, from: data) == plan)
    }

    /// 이 테스트가 깨지면 이미 저장된 생활비를 읽을 수 없게 된 것이다. 글자를 고치지 말고 옛 모양도 읽게 만든다.
    @Test("전에 저장한 모양을 계속 읽을 수 있다")
    func savedFormat() throws {
        let saved = """
            {"firstMonth":{"amount":30000,"start":{"day":20,"month":6,"year":2026}},
             "monthly":[{"amount":90000,"start":{"day":1,"month":6,"year":2026}}]}
            """
        var plan = BudgetPlan()
        plan.setMonthly(90_000, today: day(6, 20))
        plan.setFirstMonth(30_000, today: day(6, 20))
        #expect(try JSONDecoder().decode(BudgetPlan.self, from: Data(saved.utf8)) == plan)
    }
}
