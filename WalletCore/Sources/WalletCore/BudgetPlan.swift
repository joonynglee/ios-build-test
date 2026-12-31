import Foundation

/// 사용자가 정한 생활비, 생활비 시작일, 목표, 정기 결제. 규칙은 SPEC.md 3번, 11번, 13번, 14번.
///
/// 기간마다 따로 기억한다. 지금 금액이나 시작일을 바꿔도 지난 기간은 그대로다.
public struct BudgetPlan: Equatable, Codable, Sendable {
    /// `start`가 든 기간에 쓸 돈. `start`부터 그 기간의 마지막 날까지의 지출만 뺀다.
    public struct Period: Equatable, Codable, Sendable {
        public let start: Day
        public let amount: Int
    }

    /// 시작일을 바꾼 기록 하나.
    private struct StartChange: Equatable, Codable {
        /// 바꾼 날이 든 기간의 첫날. 그 기간은 `from` 전날까지로 길이가 바뀐다.
        let cycleStart: Day
        /// 새 시작일로 처음 시작하는 날.
        let from: Day
        let day: Int
        /// 바꾸기 전에 그 기간에 따로 정해 둔 금액. 원래대로 되돌릴 때 쓴다.
        let previousAmount: Period?
    }

    /// 한 달 생활비. 정한 기간부터 다음에 바꿀 때까지 쓴다. 오래된 것이 먼저.
    public private(set) var monthly: [Period] = []
    /// 한 달 생활비 대신 따로 정한 기간들. 기간 중간에 앱을 시작했거나 시작일을 바꿔서 길이가 다른 기간이다.
    private var special: [Period] = []

    /// 처음 정한 시작일. 바꾼 것은 `startChanges`에 있다.
    private var firstStartDay = 1
    /// 오래된 것이 먼저.
    private var startChanges: [StartChange] = []

    /// 모으고 싶은 돈. 한 번에 하나만.
    public private(set) var goal: Goal?

    /// 매달 같은 날 나가는 돈. 등록한 순서.
    public internal(set) var recurring: [RecurringPayment] = []

    /// 생활비와 목표의 통화. 가계부 통화와 늘 같다.
    public private(set) var currency = Currency.yen

    private enum CodingKeys: String, CodingKey {
        case monthly, special, firstStartDay, startChanges, goal, recurring, currency
        /// `special` 전에 쓰던 이름. 하나만 있었다.
        case firstMonth
    }

    public init() {}

    /// 통화를 넣기 전에 저장한 생활비는 엔이고, 시작일을 넣기 전의 것은 1일이다.
    public init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        monthly = try saved.decode([Period].self, forKey: .monthly)
        special =
            try saved.decodeIfPresent([Period].self, forKey: .special)
            ?? saved.decodeIfPresent(Period.self, forKey: .firstMonth).map { [$0] } ?? []
        firstStartDay = try saved.decodeIfPresent(Int.self, forKey: .firstStartDay) ?? 1
        startChanges =
            try saved.decodeIfPresent([StartChange].self, forKey: .startChanges) ?? []
        goal = try saved.decodeIfPresent(Goal.self, forKey: .goal)
        recurring =
            try saved.decodeIfPresent([RecurringPayment].self, forKey: .recurring) ?? []
        currency = try saved.decodeIfPresent(Currency.self, forKey: .currency) ?? .yen
    }

    public func encode(to encoder: any Encoder) throws {
        var saved = encoder.container(keyedBy: CodingKeys.self)
        try saved.encode(monthly, forKey: .monthly)
        try saved.encode(special, forKey: .special)
        try saved.encode(firstStartDay, forKey: .firstStartDay)
        try saved.encode(startChanges, forKey: .startChanges)
        try saved.encodeIfPresent(goal, forKey: .goal)
        try saved.encode(recurring, forKey: .recurring)
        try saved.encode(currency, forKey: .currency)
    }

    // MARK: 기간

    /// 지금 고른 시작일. 31은 말일이다. 막 바꿨으면 다음 기간부터 쓸 시작일이다.
    public var startDay: Int { startChanges.last?.day ?? firstStartDay }

    /// `day`가 든 생활비 기간.
    public func cycle(on day: Day) -> Cycle {
        if let changed = startChanges.last(where: { $0.cycleStart <= day && day < $0.from }) {
            return Cycle(start: changed.cycleStart, end: changed.from.yesterday)
        }
        let startDay = startChanges.last { $0.from <= day }?.day ?? firstStartDay
        return Cycle(
            start: CycleStart.latest(startDay, through: day),
            end: CycleStart.next(startDay, after: day).yesterday)
    }

    public func cycle(before cycle: Cycle) -> Cycle { self.cycle(on: cycle.start.yesterday) }
    public func cycle(after cycle: Cycle) -> Cycle { self.cycle(on: cycle.end.adding(days: 1)) }

    /// 생활비 시작일을 바꾼다. 지난 기간은 그대로 두고, 이번 기간을 새 시작일 전날까지로 줄이거나 늘린다.
    ///
    /// 이번 기간에 남은 생활비도 날 수에 맞춰 바꾼다. 그래서 오늘 쓸 수 있는 돈은 그대로다.
    /// 그 금액은 `setFirstMonth`로 고칠 수 있다.
    ///
    /// 바꾼 뒤 원래 기간이 끝나기 전에 원래 시작일로 돌아가면, 바꾸지 않았던 것처럼 되돌린다.
    /// - Returns: 되돌렸으면 `true`. 이때는 생활비도 처음 금액으로 돌아가므로 오늘 쓸 수 있는 돈이 달라질 수 있다.
    @discardableResult
    public mutating func setStartDay(_ day: Int, in ledger: Ledger, today: Day) -> Bool {
        precondition(CycleStart.choices.contains(day))
        guard day != startDay else { return false }
        guard !monthly.isEmpty else {
            // 아직 생활비를 정한 적이 없으니 지켜야 할 지난 결과도 없다.
            firstStartDay = day
            startChanges = []
            return false
        }

        let old = cycle(on: today)
        let oldPeriod = period(on: today)
        let oldGoal = goalProgress(in: ledger, today: today)?.toSaveThisMonth ?? 0
        var replaced = special(in: old)
        if let pending = startChanges.last, today < pending.from {
            // 이번 기간에 또 바꾼다. 앞에 바꾼 것은 아직 시작하지 않았으므로 없던 일로 한다.
            startChanges.removeLast()
            replaced = pending.previousAmount
            // 원래 기간이 이미 끝났으면 되돌릴 수 없다. 지난 기간의 결과가 바뀌어 버린다.
            if day == startDay, cycle(on: today).start == old.start {
                special.removeAll { old.contains($0.start) }
                if let replaced { special.append(replaced) }
                return true
            }
        }
        let from = CycleStart.next(day, after: today)
        startChanges.append(
            StartChange(cycleStart: old.start, from: from, day: day, previousAmount: replaced))

        guard let oldPeriod else { return false }
        let spent = ledger.budgetStatus(
            monthlyBudget: oldPeriod.amount, today: today, since: oldPeriod.start,
            through: old.end)
        let spentBefore = spent.spentThisMonth - spent.spentToday
        let left = oldPeriod.amount - spentBefore
        let newGoal = goalProgress(in: ledger, today: today)?.toSaveThisMonth ?? 0
        let free = left - oldGoal
        // 목표를 위해 뺀 돈은 그대로 두고, 나눠 쓰는 돈만 날 수에 맞춘다.
        let newLeft =
            free > 0
            ? newGoal + free * today.days(until: from) / (today.days(until: old.end) + 1) : left
        setSpecial(Period(start: oldPeriod.start, amount: max(1, spentBefore + newLeft)))
        return false
    }

    // MARK: 생활비

    /// 그날에 맞는 한 달 생활비. 아직 정하지 않았으면 `nil`.
    public func monthlyAmount(on day: Day) -> Int? {
        monthly.last { $0.start <= day }?.amount
    }

    /// 그날의 예산 계산에 쓸 금액과 시작한 날. 아직 정하지 않았으면 `nil`.
    public func period(on day: Day) -> Period? {
        let cycle = cycle(on: day)
        if let special = special(in: cycle) { return special }
        return monthlyAmount(on: cycle.start).map { Period(start: cycle.start, amount: $0) }
    }

    /// 그날이 든 기간에 한 달 생활비 대신 따로 정한 금액. 기간의 마지막 날까지 쓸 돈이다.
    public func firstMonth(on day: Day) -> Period? { special(in: cycle(on: day)) }

    private func special(in cycle: Cycle) -> Period? {
        special.last { cycle.contains($0.start) }
    }

    /// 생활비를 처음 정하는데 이미 기간이 시작됐으면, 마지막 날까지 쓸 돈도 물어야 한다.
    public func asksFirstMonth(today: Day) -> Bool {
        monthly.isEmpty && today > cycle(on: today).start
    }

    /// 한 달 생활비를 이번 기간부터 바꾼다. 금액은 1 이상이어야 한다.
    public mutating func setMonthly(_ amount: Int, today: Day) {
        precondition(amount > 0)
        let start = cycle(on: today).start
        monthly.removeAll { $0.start >= start }
        monthly.append(Period(start: start, amount: amount))
    }

    /// 오늘부터 이번 기간의 마지막 날까지 쓸 돈을 정한다. 이번 기간에 이미 정했으면 시작한 날은 그대로 두고 금액만 바꾼다.
    public mutating func setFirstMonth(_ amount: Int, today: Day) {
        precondition(amount > 0)
        setSpecial(Period(start: firstMonth(on: today)?.start ?? today, amount: amount))
    }

    private mutating func setSpecial(_ period: Period) {
        let cycle = cycle(on: period.start)
        special.removeAll { cycle.contains($0.start) }
        special.append(period)
        special.sort { $0.start < $1.start }
    }

    /// `day`가 든 기간부터 생활비를 `amount`만큼 늘린다. 그 뒤에 이미 정해 둔 금액도 함께 늘린다.
    public mutating func raiseBudget(by amount: Int, from day: Day) {
        precondition(amount > 0)
        let cycle = cycle(on: day)
        guard let now = monthlyAmount(on: cycle.start) else { return }
        monthly =
            monthly.map {
                $0.start < cycle.start
                    ? $0 : Period(start: $0.start, amount: $0.amount + amount)
            }
        if !monthly.contains(where: { $0.start == cycle.start }) {
            monthly.append(Period(start: cycle.start, amount: now + amount))
            monthly.sort { $0.start < $1.start }
        }
        special = special.map {
            $0.start < cycle.start ? $0 : Period(start: $0.start, amount: $0.amount + amount)
        }
    }

    // MARK: 계산

    /// 그날의 예산 상태. 생활비를 아직 정하지 않았으면 `nil`.
    /// - Parameter reserve: 목표를 위해 이번 기간에 모을 돈.
    public func status(of ledger: Ledger, on day: Day, reserve: Int = 0) -> BudgetStatus? {
        period(on: day).map {
            ledger.budgetStatus(
                monthlyBudget: $0.amount, today: day, since: $0.start,
                through: cycle(on: day).end, reserve: reserve)
        }
    }

    /// 지금 `price`를 쓰면 어떻게 되는지. 생활비를 아직 정하지 않았거나 환율을 모르면 `nil`.
    public func preview(
        price: Money, in ledger: Ledger, today: Day, reserve: Int = 0, rates: ExchangeRates
    ) -> PurchasePreview? {
        period(on: today).flatMap {
            ledger.preview(
                price: price, monthlyBudget: $0.amount, today: today, since: $0.start,
                through: cycle(on: today).end, reserve: reserve, rates: rates)
        }
    }

    // MARK: 목표와 정기 결제

    /// 목표를 정하거나, 고치거나, `nil`로 지운다. 정할 수 있는지는 `canSet`으로 먼저 확인한다.
    public mutating func setGoal(_ new: Goal?) { goal = new }

    /// 정기 결제를 등록하거나, `id`가 같은 것을 고친다. 지난 기록은 바뀌지 않는다.
    public mutating func setRecurring(_ new: RecurringPayment) {
        if let i = recurring.firstIndex(where: { $0.id == new.id }) {
            recurring[i] = new.replacing(recurring[i])
        } else {
            recurring.append(new)
        }
    }

    /// 더 기록하지 않는다. 지난 기록은 남는다.
    public mutating func removeRecurring(_ id: UUID) { recurring.removeAll { $0.id == id } }

    // MARK: 통화

    public enum Failure: Error { case missingRate }

    /// 가계부 통화를 `new`로 바꿀 때 필요한 환율.
    public func ratesNeeded(toChangeTo new: Currency, today: Day) -> Set<RateRequest> {
        guard new != currency else { return [] }
        let periods = periodsWithAmount(until: today) + special
        var days = Set(periods.map { rateDay($0.start, today: today) })
        if goal != nil { days.insert(today) }
        return Set(days.map { RateRequest(from: currency, to: new, day: $0) })
    }

    /// 가계부 통화를 바꿀 때 생활비와 목표도 바꾼다. 목표와 이번 기간은 오늘의 환율로, 지난 기간은 그 마지막 날의 환율로.
    /// 환율이 하나도 없으면 실패하고 아무것도 바뀌지 않는다. 정기 결제는 등록한 통화 그대로 둔다.
    public mutating func changeCurrency(to new: Currency, today: Day, rates: ExchangeRates) throws {
        guard new != currency else { return }
        let old = currency
        func converted(_ amount: Int, on day: Day) throws -> Int {
            guard let found = rates.rate(from: old, to: new, on: day) else {
                throw Failure.missingRate
            }
            return found.rate.convert(amount)
        }
        func converted(_ period: Period) throws -> Period {
            Period(
                start: period.start,
                amount: try converted(period.amount, on: rateDay(period.start, today: today)))
        }

        let newMonthly = try periodsWithAmount(until: today).map { try converted($0) }
        let newSpecial = try special.map { try converted($0) }
        let newChanges = try startChanges.map {
            StartChange(
                cycleStart: $0.cycleStart, from: $0.from, day: $0.day,
                previousAmount: try $0.previousAmount.map { try converted($0) })
        }
        let newGoal = try goal.map { $0.with(amount: try converted($0.amount, on: today)) }
        monthly = newMonthly
        special = newSpecial
        startChanges = newChanges
        goal = newGoal
        currency = new
    }

    private func rateDay(_ start: Day, today: Day) -> Day { min(cycle(on: start).end, today) }

    /// 기간마다 한 달 생활비. 환율이 다르므로, 한 번 정해 여러 기간 쓴 금액도 기간마다 나눠 적는다.
    private func periodsWithAmount(until today: Day) -> [Period] {
        guard let first = monthly.first else { return [] }
        var periods: [Period] = []
        var cycle = cycle(on: first.start)
        while cycle.start <= today {
            if let amount = monthlyAmount(on: cycle.start) {
                periods.append(Period(start: cycle.start, amount: amount))
            }
            cycle = self.cycle(after: cycle)
        }
        // 다음 기간부터 쓰기로 이미 정해 둔 금액.
        return periods + monthly.filter { $0.start > today }
    }
}
