import Foundation
import Testing

@testable import WalletCore

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!

private func d(_ month: Int, _ day: Int, _ year: Int = 2026) -> Day { Day(year, month, day)! }

private func time(_ day: Day, _ hour: Int = 12) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = japan
    return calendar.date(
        from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour))!
}

private func subscription(
    _ name: String = "음악", _ amount: Int = 980, day: Int, inBudget: Bool = true,
    today: Day, id: UUID = UUID(), currency: Currency = .yen
) -> RecurringPayment {
    RecurringPayment(
        id: id, name: name, money: Money(amount, currency), day: day, isInBudget: inBudget,
        today: today)!
}

@Suite("정기 결제")
struct RecurringTests {
    private var plan = BudgetPlan()
    private var ledger = Ledger()

    init() { plan.setMonthly(90_000, today: d(12, 1)) }

    private func days() -> [Day] { ledger.entries.map(\.transaction.day) }

    @discardableResult
    private mutating func open(_ today: Day) -> Int {
        plan.payRecurring(into: &ledger, today: today, timeZone: japan)
    }

    @Test("그날이 되면 한 번만 기록하고, 이름을 용도로 보여준다")
    mutating func once() {
        plan.setRecurring(subscription(day: 20, today: d(12, 13)))
        #expect(plan.recurring[0].nextDay == d(12, 20))
        #expect(open(d(12, 19)) == 0)
        #expect(open(d(12, 20)) == 1)
        #expect(open(d(12, 20)) == 0)
        #expect(open(d(1, 19, 2027)) == 0)
        #expect(ledger.entries[0].purposeLabel == "음악")
        #expect(ledger.entries[0].transaction.origin == .recurring)
        #expect(ledger.spent(on: d(12, 20)) == 980)
        #expect(plan.recurring[0].nextDay == d(1, 20, 2027))
    }

    @Test("등록한 날이 나가는 날이면 오늘부터, 이미 지났으면 다음 달부터 기록한다")
    mutating func registering() {
        plan.setRecurring(subscription(day: 13, today: d(12, 13)))
        plan.setRecurring(subscription("영상", 1_490, day: 10, today: d(12, 13)))
        #expect(open(d(12, 13)) == 1)
        #expect(days() == [d(12, 13)])
        #expect(plan.recurring[1].nextDay == d(1, 10, 2027))
    }

    @Test("몇 달 만에 열어도 빠진 달마다 그 날짜로 한 번씩 기록한다")
    mutating func catchUp() {
        plan.setRecurring(subscription(day: 31, today: d(12, 1)))
        #expect(open(d(4, 30, 2027)) == 5)
        #expect(
            days() == [
                d(12, 31), d(1, 31, 2027), d(2, 28, 2027), d(3, 31, 2027), d(4, 30, 2027),
            ])
    }

    @Test("따로 내는 돈은 기록만 하고 예산, 합계, 분석에는 넣지 않는다")
    mutating func outsideBudget() throws {
        plan.setRecurring(subscription(day: 13, inBudget: false, today: d(12, 13)))
        let before = plan.status(of: ledger, on: d(12, 13))
        open(d(12, 13))
        #expect(ledger.entries.count == 1 && ledger.entries[0].isOutsideBudget)
        #expect(ledger.entries[0].booked == 980)
        #expect(plan.status(of: ledger, on: d(12, 13)) == before)
        #expect(ledger.spent(on: d(12, 13)) == 0)
        #expect(ledger.history(ofMonth: d(12, 13)).total == 0)
        #expect(
            ledger.analysis(ofMonth: d(12, 13), today: d(12, 13), plan: plan).uses.isEmpty)
        // 저장했다 읽어도 그대로다.
        let saved = try JSONEncoder().encode(ledger)
        #expect(try JSONDecoder().decode(Ledger.self, from: saved) == ledger)
    }

    @Test("구독 여섯 개가 한꺼번에 나가면 오늘 몫을 넘고, 다음 날 다시 나눈다")
    mutating func sixAtOnce() throws {
        for index in 1...6 {
            plan.setRecurring(subscription("구독 \(index)", day: 13, today: d(12, 13)))
        }
        #expect(open(d(12, 13)) == 6)
        // 금액이 모두 같아도 서로 다른 구독이다.
        #expect(ledger.entries.allSatisfy { $0.state == .recorded })
        let today = try #require(plan.status(of: ledger, on: d(12, 13)))
        #expect(today.todayShare == 4_736)
        #expect(today.spentToday == 5_880)
        #expect(today.walletShape == .skinny)
        #expect(plan.status(of: ledger, on: d(12, 14))?.walletShape == .plump)
    }

    @Test("같은 날 같은 금액의 알림이나 직접 입력이 있으면 두 번 빼지 않고 묻는다")
    mutating func duplicate() throws {
        plan.setRecurring(subscription(day: 13, today: d(12, 13)))
        open(d(12, 13))
        let alert = Transaction(
            kind: .payment, method: .payPay, amount: 980, name: "MUSIC", occurredAt: time(d(12, 13), 21),
            timeZone: japan, number: "1", origin: .notification)!
        #expect(ledger.record(alert) == .saved(.askingDuplicate(of: ledger.entries[0].id)))
        #expect(ledger.spent(on: d(12, 13)) == 980)

        let result = try ledger.enterPayment(
            amount: 980, method: .cash, purpose: "라멘", occurredAt: time(d(12, 13)), timeZone: japan)
        guard case .looksDuplicate = result else { return #expect(Bool(false)) }
        // 날짜나 금액이 다르면 묻지 않는다.
        for (amount, day) in [(980, d(12, 14)), (981, d(12, 13))] {
            #expect(
                try ledger.enterPayment(
                    amount: amount, method: .cash, purpose: "", occurredAt: time(day),
                    timeZone: japan) == .saved)
        }
    }

    @Test("이미 적은 결제가 있으면 정기 결제 쪽을 묻는 상태로 둔다")
    mutating func duplicateBefore() throws {
        _ = try ledger.enterPayment(
            amount: 980, method: .other, purpose: "음악", occurredAt: time(d(12, 13)), timeZone: japan)
        plan.setRecurring(subscription(day: 13, today: d(12, 13)))
        open(d(12, 13))
        #expect(ledger.entries[1].state == .askingDuplicate(of: ledger.entries[0].id))
        #expect(ledger.spent(on: d(12, 13)) == 980)
        try ledger.confirmSeparate(ledger.entries[1].id)
        #expect(ledger.spent(on: d(12, 13)) == 1_960)
    }

    @Test("이번 달에 이미 나갔으면 날짜를 뒤로 고쳐도 이번 달에 또 기록하지 않는다")
    mutating func editDay() {
        let id = UUID()
        plan.setRecurring(subscription(day: 10, today: d(12, 1), id: id))
        #expect(open(d(12, 13)) == 1)
        plan.setRecurring(subscription("음악 가족", 1_480, day: 20, today: d(12, 13), id: id))
        #expect(plan.recurring.count == 1)
        #expect(plan.recurring[0].nextDay == d(1, 20, 2027))
        #expect(open(d(12, 31)) == 0)
        #expect(open(d(1, 20, 2027)) == 1)
        // 지난 기록은 그대로다.
        #expect(ledger.entries.map(\.transaction.amount) == [980, 1_480])
    }

    @Test("지난 날짜로 고쳐도 거슬러 올라가 기록하지 않는다")
    mutating func editToPast() {
        let id = UUID()
        plan.setRecurring(subscription(day: 25, today: d(12, 1), id: id))
        plan.setRecurring(subscription(day: 5, today: d(12, 13), id: id))
        #expect(open(d(12, 31)) == 0)
        #expect(plan.recurring[0].nextDay == d(1, 5, 2027))
    }

    @Test("기록을 지워도 다시 적지 않고, 정기 결제를 지우면 더 적지 않는다")
    mutating func deleting() throws {
        plan.setRecurring(subscription(day: 13, today: d(12, 13)))
        open(d(12, 13))
        try ledger.deletePayment(ledger.entries[0].id)
        #expect(open(d(12, 14)) == 0)
        plan.removeRecurring(plan.recurring[0].id)
        #expect(open(d(3, 1, 2027)) == 0)
        #expect(ledger.entries.isEmpty)
    }

    @Test("원으로 내는 구독은 그날 환율로 바꾸고, 가계부 통화를 바꿔도 등록한 금액은 그대로다")
    mutating func won() throws {
        plan.setRecurring(subscription(day: 13, today: d(12, 13), currency: .won))
        var rates = ExchangeRates()
        rates.add(
            ExchangeRate(from: .won, to: .yen, value: Decimal(string: "0.122")!, day: d(12, 13))!,
            for: d(12, 13))
        plan.payRecurring(into: &ledger, today: d(12, 13), timeZone: japan, rates: rates)
        #expect(ledger.spent(on: d(12, 13)) == 120)

        var toWon = ExchangeRates()
        for request in plan.ratesNeeded(toChangeTo: .won, today: d(12, 13)) {
            toWon.add(ExchangeRate(from: .yen, to: .won, value: 8, day: request.day)!, for: request.day)
        }
        try plan.changeCurrency(to: .won, today: d(12, 13), rates: toWon)
        #expect(plan.recurring[0].money == Money(980, .won))
    }

    @Test("환율을 모르면 기록만 해 두고 받은 뒤에 넣는다")
    mutating func waitingForRate() {
        plan.setRecurring(subscription(day: 13, today: d(12, 13), currency: .won))
        open(d(12, 13))
        #expect(ledger.entries[0].booking == .waitingForRate)
        #expect(ledger.ratesNeeded.count == 1)
    }

    @Test("이름이 없거나 금액이 없거나 없는 날이면 만들 수 없다")
    func invalid() {
        func make(_ name: String, _ amount: Int, _ day: Int) -> RecurringPayment? {
            RecurringPayment(
                name: name, money: Money(amount, .yen), day: day, isInBudget: true, today: d(1, 1))
        }
        #expect(make(" ", 1, 1) == nil && make("가", 0, 1) == nil)
        #expect(make("가", 1, 0) == nil && make("가", 1, 32) == nil)
        #expect(make(" 가 ", 1, 31)?.name == "가")
    }

    @Test("정기 결제의 이름은 다른 결제의 용도로 권하지 않는다")
    mutating func suggestions() throws {
        plan.setRecurring(subscription(day: 13, today: d(12, 13)))
        open(d(12, 13))
        _ = try ledger.enterPayment(
            amount: 500, method: .cash, purpose: "카페", occurredAt: time(d(12, 14)), timeZone: japan)
        #expect(ledger.purposeSuggestions(for: ledger.entries[1].id) == ["카페"])
    }
}

@Suite("정기 결제만큼 생활비 늘리기")
struct RaiseBudgetTests {
    @Test("이번 기간부터 늘리면 이번 기간과 다음 기간이 함께 늘고, 지난 기간은 그대로다")
    func now() {
        var plan = BudgetPlan()
        plan.setMonthly(90_000, today: d(10, 1))
        plan.raiseBudget(by: 980, from: d(12, 20))
        #expect(plan.period(on: d(11, 30))?.amount == 90_000)
        #expect(plan.period(on: d(12, 1))?.amount == 90_980)
        #expect(plan.period(on: d(5, 1, 2027))?.amount == 90_980)
    }

    @Test("다음 기간부터 늘리면 이번 기간은 그대로다")
    func next() {
        var plan = BudgetPlan()
        plan.setMonthly(90_000, today: d(12, 13))
        plan.setFirstMonth(50_000, today: d(12, 13))
        plan.raiseBudget(by: 980, from: d(1, 10, 2027))
        plan.raiseBudget(by: 20, from: d(12, 20))
        #expect(plan.period(on: d(12, 31))?.amount == 50_020)
        #expect(plan.monthlyAmount(on: d(12, 31)) == 90_020)
        #expect(plan.period(on: d(1, 1, 2027))?.amount == 91_000)
        // 이번 기간의 생활비를 다시 정하면 그것이 앞으로의 금액이다.
        plan.setMonthly(80_000, today: d(12, 13))
        #expect(plan.period(on: d(1, 1, 2027))?.amount == 80_000)
    }
}
