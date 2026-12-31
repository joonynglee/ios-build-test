import Foundation

/// 구독료처럼 매달 같은 날 나가는 돈. 그날이 되면 앱이 기록한다. 규칙은 SPEC.md 14번.
public struct RecurringPayment: Identifiable, Equatable, Codable, Sendable {
    /// 매달 말일을 뜻하는 `day`.
    public static let lastDay = 31

    public let id: UUID
    public let name: String
    /// 나가는 돈. 가계부 통화가 아니어도 된다.
    public let money: Money
    /// 매달 며칠에 나가는지. 1~31. 그 날이 없는 달에는 말일에 나간다.
    public let day: Int
    /// 생활비에서 나가는 돈인지. `false`면 기록만 하고 생활비와 캐릭터는 그대로다.
    public let isInBudget: Bool
    /// 이날까지는 이미 확인했다. 그 뒤에 나갈 것만 기록한다.
    private(set) var checkedThrough: Day
    /// 마지막으로 기록한 날. 날짜를 고쳐도 한 달에 두 번 기록하지 않게 한다.
    private(set) var lastPaid: Day?

    /// 이름이 비었거나, 금액이 0 이하거나, 없는 날이면 `nil`.
    /// `today`에 나가는 돈이면 오늘부터 기록한다. 지난 날짜로 거슬러 올라가지는 않는다.
    public init?(
        id: UUID = UUID(), name: String, money: Money, day: Int, isInBudget: Bool, today: Day
    ) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, money.amount > 0, (1...Self.lastDay).contains(day) else { return nil }
        self.id = id
        self.name = name
        self.money = money
        self.day = day
        self.isInBudget = isInBudget
        checkedThrough = today.yesterday
    }

    /// `old`를 이 내용으로 고친 것. 이번 달에 이미 기록했는지는 이어받는다.
    func replacing(_ old: RecurringPayment) -> RecurringPayment {
        var new = self
        new.lastPaid = old.lastPaid
        return new
    }

    /// 다음에 기록할 날.
    public var nextDay: Day {
        let next = CycleStart.next(day, after: checkedThrough)
        guard let lastPaid, next.isSameMonth(as: lastPaid) else { return next }
        return next.nextMonth.sameMonth(on: day)
    }

    /// `today`까지 나갔어야 하는 날들. 오래된 것이 먼저이고, 한 번 돌려준 날은 다시 주지 않는다.
    mutating func takeDueDays(through today: Day) -> [Day] {
        var due: [Day] = []
        while nextDay <= today {
            let day = nextDay
            due.append(day)
            lastPaid = day
            checkedThrough = day
        }
        checkedThrough = max(checkedThrough, today)
        return due
    }
}

extension BudgetPlan {
    /// 오늘까지 나갔어야 하는 정기 결제를 장부에 적는다. 며칠 만에 앱을 열었으면 빠진 날마다 그 날짜로 적는다.
    ///
    /// 장부와 이 계획을 함께 저장해야 한다. 한쪽만 저장하면 두 번 적거나 빠뜨린다.
    /// - Returns: 적은 것의 수. 0이면 저장할 것이 없다.
    @discardableResult
    public mutating func payRecurring(
        into ledger: inout Ledger, today: Day, timeZone: TimeZone,
        rates: ExchangeRates = ExchangeRates()
    ) -> Int {
        var count = 0
        for i in recurring.indices {
            for day in recurring[i].takeDueDays(through: today) {
                ledger.record(recurring[i], on: day, timeZone: timeZone, rates: rates)
                count += 1
            }
        }
        return count
    }
}

extension Ledger {
    mutating func record(
        _ payment: RecurringPayment, on day: Day, timeZone: TimeZone, rates: ExchangeRates
    ) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        // 나간 시각은 모른다. 그날의 맨 앞에 둔다.
        guard
            let date = calendar.date(
                from: DateComponents(year: day.year, month: day.month, day: day.day)),
            let transaction = Transaction(
                kind: .payment, method: .other, amount: payment.money.amount,
                currency: payment.money.currency, name: "", occurredAt: date,
                timeZone: timeZone, origin: .recurring)
        else { return }
        record(transaction, rates: rates)
        mark(transaction.id, purpose: payment.name, isOutsideBudget: !payment.isInBudget)
    }
}
