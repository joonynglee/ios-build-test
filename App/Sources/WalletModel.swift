import Foundation
import Observation
import WalletCore

/// 화면이 함께 보는 상태. 계산은 모두 WalletCore가 한다.
@MainActor @Observable
final class WalletModel {
    /// 지금 시각과 시간대를 알려준다. 예시에서는 늘 같은 시각이다.
    typealias Clock = () -> (now: Date, timeZone: TimeZone)

    /// 가계부 통화를 바꾸는 데 필요한 환율을 다 받지 못했다.
    enum Failure: Error { case noRates }

    private(set) var ledger: Ledger
    private(set) var plan: BudgetPlan
    /// 받아 둔 환율.
    private(set) var rates: ExchangeRates
    /// 지금 받고 있는 환율.
    private(set) var receiving: Set<RateRequest> = []
    /// 고른 캐릭터. 앱을 처음 켜서 아직 고르지 않았으면 `nil`.
    private(set) var pickedCompanion: Companion?
    /// 홈에서 마지막으로 보여준 모습. 화면에 직접 쓰지 않는다.
    @ObservationIgnored private var shown: ShownScene?
    private(set) var now: Date
    private(set) var timeZone: TimeZone

    /// 예시로 켰으면 `nil`이고, 아무것도 저장하지 않는다.
    private let store: WalletStore?
    private let clock: Clock
    private let rateSource: RateService.Source

    init(
        ledger: Ledger, plan: BudgetPlan, rates: ExchangeRates, companion: Companion?,
        shown: ShownScene? = nil, store: WalletStore?, rateSource: @escaping RateService.Source,
        clock: @escaping Clock = { (Date(), .autoupdatingCurrent) }
    ) {
        self.ledger = ledger
        self.plan = plan
        self.rates = rates
        pickedCompanion = companion
        self.shown = shown
        self.store = store
        self.clock = clock
        self.rateSource = rateSource
        let start = clock()
        now = start.now
        timeZone = start.timeZone
    }

    /// 가계부 통화. 생활비와 합계는 모두 이 통화다.
    var currency: Currency { ledger.currency }

    var companion: Companion { pickedCompanion ?? .bulk }

    // MARK: 오늘

    var today: Day { Day(now, in: timeZone) }

    /// 앱으로 돌아왔거나 날이 바뀌었을 때 부른다.
    func refreshNow() { (now, timeZone) = clock() }

    /// 생활비를 아직 정하지 않았으면 `nil`.
    var status: BudgetStatus? {
        plan.status(of: ledger, on: today, reserve: reserve)
    }

    /// 지금 생활비를 나눠 쓰는 기간.
    var cycle: Cycle { plan.cycle(on: today) }

    /// 오늘을 포함해 이번 기간에 남은 날 수.
    var daysLeft: Int { today.days(until: cycle.end) + 1 }

    /// 생활비를 정하기 전에는 1단계로 보여준다.
    var shape: WalletShape { status?.walletShape ?? .plump }

    /// 앱을 켰을 때 홈이 처음 보여줄 단계. 그 뒤에 `shape`로 움직인다.
    /// 캐릭터가 바뀌었으면 옮겨 갈 모습이 없으므로 지금 단계다.
    var openingShape: WalletShape {
        shown.flatMap { $0.companion == companion ? $0.shape : nil } ?? shape
    }

    /// 홈이 지금 단계를 보여주기 시작했다. 저장하지 못해도 다음에 움직임이 한 번 빠질 뿐이다.
    func rememberShown() {
        let now = ShownScene(companion: companion, shape: shape)
        guard now != shown else { return }
        shown = now
        try? store?.save(now)
    }

    /// 지금 이 가격을 사면 어떻게 되는지. 생활비를 아직 정하지 않았거나 환율을 모르면 `nil`.
    func preview(price: Money) -> PurchasePreview? {
        plan.preview(price: price, in: ledger, today: today, reserve: reserve, rates: rates)
    }

    /// 지금 이 가격을 샀을 때의 단계.
    func shapeAfterBuying(price: Money) -> WalletShape {
        preview(price: price)?.afterBuying.walletShape ?? shape
    }

    /// 그날의 결제. 최근 것이 먼저. 이체와 환불은 보여주는 방법을 아직 정하지 않아 넣지 않는다.
    func payments(on day: Day) -> [Ledger.Entry] {
        ledger.entries
            .filter { $0.transaction.day == day && $0.transaction.kind == .payment }
            .sorted { $0.transaction.occurredAt > $1.transaction.occurredAt }
    }

    /// 그날의, 지금과 같은 시각.
    func date(on day: Day) -> Date? {
        guard day != today else { return nil }
        let time = calendar.dateComponents([.hour, .minute], from: now)
        return date(on: day, hour: time.hour!, minute: time.minute!)
    }

    /// 적을 때의 날짜와 시각을 지금 시간대의 달력에 그대로 옮긴 것. 화면에 보여줄 때만 쓴다.
    func date(of transaction: WalletCore.Transaction) -> Date {
        date(on: transaction.day, hour: transaction.hour, minute: transaction.minute)
            ?? transaction.occurredAt
    }

    private func date(on day: Day, hour: Int, minute: Int) -> Date? {
        calendar.date(
            from: DateComponents(
                year: day.year, month: day.month, day: day.day, hour: hour, minute: minute))
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    // MARK: 목표

    /// 목표나 이번 달 생활비가 없으면 `nil`.
    var goalProgress: GoalProgress? { plan.goalProgress(in: ledger, today: today) }

    /// 목표를 위해 오늘 몫에서 미리 빼 두는 돈.
    private var reserve: Int { goalProgress?.toSaveThisMonth ?? 0 }

    /// 이 목표로 정하면 어떻게 되는지. 아무것도 바꾸지 않는다.
    func progress(of goal: Goal) -> GoalProgress? {
        plan.progress(of: goal, in: ledger, today: today)
    }

    func canSet(_ goal: Goal) -> Bool { plan.canSet(goal, in: ledger, today: today) }

    // MARK: 내역

    /// 볼 수 있는 첫 기간. 기록이 없으면 이번 기간.
    var firstCycle: Cycle { plan.cycle(on: min(ledger.firstDay ?? today, today)) }

    /// 그 기간의 생활비와 쓴 돈. 이번 기간은 오늘까지, 지난 기간은 마지막 날까지. 생활비가 없던 기간이면 `nil`.
    func budget(of cycle: Cycle) -> (start: Day, status: BudgetStatus)? {
        let day = min(cycle.end, today)
        guard let period = plan.period(on: day), let status = plan.status(of: ledger, on: day)
        else { return nil }
        return (period.start, status)
    }

    func analysis(of cycle: Cycle) -> MonthAnalysis {
        ledger.analysis(ofMonth: cycle.start, today: today, plan: plan)
    }

    // MARK: 바꾸기
    // 저장에 실패하면 화면의 상태도 바꾸지 않는다.

    /// 직접 입력한 결제를 적는다. 중복 같으면 적지 않고 알려준다.
    func enterPayment(
        _ money: Money, method: WalletCore.Transaction.Method, purpose: String, at date: Date,
        isSeparate: Bool
    ) throws -> Ledger.ManualResult {
        let result = try change {
            try $0.enterPayment(
                amount: money.amount, method: method, purpose: purpose, occurredAt: date,
                timeZone: timeZone, isSeparate: isSeparate, currency: money.currency,
                rates: rates)
        }
        Task { await settleRates() }
        return result
    }

    /// - Parameter date: 날짜와 시각을 고치지 않았으면 `nil`.
    func editPayment(
        _ id: UUID, _ money: Money, method: WalletCore.Transaction.Method, purpose: String,
        at date: Date?
    ) throws {
        try change {
            try $0.editPayment(
                id, amount: money.amount, method: method, purpose: purpose, occurredAt: date,
                timeZone: timeZone, currency: money.currency, rates: rates)
        }
        Task { await settleRates() }
    }

    /// 실제로 빠져나간 돈. 가계부 통화의 금액이다.
    func setActualAmount(_ amount: Int, for id: UUID) throws {
        try change { try $0.setActualAmount(amount, for: id) }
    }

    func deletePayment(_ id: UUID) throws { try change { try $0.deletePayment(id) } }

    func setPurpose(_ purpose: String, for id: UUID) throws {
        try change { try $0.setPurpose(purpose, for: id) }
    }

    private func change<Result>(_ body: (inout Ledger) throws -> Result) throws -> Result {
        var next = ledger
        let result = try body(&next)
        try store?.save(next, replacing: ledger)
        ledger = next
        return result
    }

    /// 넘긴 것만 바꾼다.
    func setBudget(monthly: Int?, firstMonth: Int?) throws {
        var next = plan
        if let monthly { next.setMonthly(monthly, today: today) }
        if let firstMonth { next.setFirstMonth(firstMonth, today: today) }
        try store?.save(next)
        plan = next
    }

    /// "중복인가요?"의 답.
    func answerDuplicate(_ id: UUID, isSeparate: Bool) throws {
        try change {
            if isSeparate { try $0.confirmSeparate(id) } else { try $0.confirmDuplicate(id) }
        }
    }

    // MARK: 생활비 시작일

    /// 시작일을 바꾸면 이번 기간이 어떻게 되는지. 아무것도 바꾸지 않는다.
    func previewStartDay(_ day: Int) -> (cycle: Cycle, isUndone: Bool) {
        var next = plan
        let isUndone = next.setStartDay(day, in: ledger, today: today)
        return (next.cycle(on: today), isUndone)
    }

    func setStartDay(_ day: Int) throws {
        var next = plan
        next.setStartDay(day, in: ledger, today: today)
        try store?.save(next)
        plan = next
    }

    // MARK: 정기 결제

    /// 가계부 통화로 얼마인지. 환율을 모르면 `nil`.
    func inLedgerCurrency(_ money: Money) -> Int? {
        if money.currency == currency { return money.amount }
        return rates.rate(from: money.currency, to: currency, on: today)?.rate.convert(money.amount)
    }

    /// 이대로 등록하거나 고치면 처음 적을 날. 이번 달에 이미 적었으면 다음 달이다.
    func firstDay(of payment: RecurringPayment) -> Day {
        var next = plan
        next.setRecurring(payment)
        return next.recurring.first { $0.id == payment.id }?.nextDay ?? payment.nextDay
    }

    /// 정기 결제를 등록하거나 고친다. 오늘 나가는 돈이면 바로 기록한다.
    /// - Parameter raisesBudget: 처음 나가는 기간부터 한 달 생활비를 그만큼 늘릴지.
    func setRecurring(_ payment: RecurringPayment, raisesBudget: Bool) throws {
        var next = plan
        next.setRecurring(payment)
        if raisesBudget, let amount = inLedgerCurrency(payment.money),
            let saved = next.recurring.first(where: { $0.id == payment.id })
        {
            next.raiseBudget(by: amount, from: saved.nextDay)
        }
        try pay(with: next)
    }

    func removeRecurring(_ id: UUID) throws {
        var next = plan
        next.removeRecurring(id)
        try store?.save(next)
        plan = next
    }

    /// 앱을 열거나 날이 바뀌었을 때, 그사이 나간 정기 결제를 적는다.
    /// 저장하지 못하면 아무것도 바꾸지 않으므로 다음에 다시 적는다.
    func payRecurring() {
        guard plan.recurring.contains(where: { $0.nextDay <= today }) else { return }
        try? pay(with: plan)
    }

    /// `next`로 바꾸면서, 오늘까지 나갔어야 하는 정기 결제를 함께 적는다.
    private func pay(with next: BudgetPlan) throws {
        var nextPlan = next
        var nextLedger = ledger
        nextPlan.payRecurring(into: &nextLedger, today: today, timeZone: timeZone, rates: rates)
        try store?.save(nextLedger, replacing: ledger, with: nextPlan)
        ledger = nextLedger
        plan = nextPlan
        Task { await settleRates() }
    }

    // MARK: 캐릭터와 목표

    /// 캐릭터를 고르거나 바꾼다. 기록과 생활비는 그대로다.
    func pick(_ companion: Companion) throws {
        try store?.save(companion)
        pickedCompanion = companion
        // 고른 캐릭터는 지금 단계로 바로 나온다. 다음에 켤 때 옛 단계에서 움직이지 않게 한다.
        rememberShown()
    }

    /// `nil`이면 목표를 지운다.
    func setGoal(_ goal: Goal?) throws {
        var next = plan
        next.setGoal(goal)
        try store?.save(next)
        plan = next
    }

    // MARK: 환율

    /// 아직 없는 환율을 받아 둔다. 받지 못하면 그대로 둔다. 화면은 `rates`를 보고 알려준다.
    func receiveRate(_ request: RateRequest) async { try? await receive([request]) }

    /// 환율을 기다리는 기록을 고친다. 앱을 열 때와 기록할 때 부른다. 받지 못하면 다음에 다시 한다.
    func settleRates() async {
        let needed = ledger.ratesNeeded
        guard !needed.isEmpty else { return }
        try? await receive(needed)
        // 받는 동안 바뀌었을 수 있으므로 지금의 장부를 고친다.
        try? change { $0.settle(with: rates) }
    }

    /// 가계부 통화를 바꾼다. 필요한 환율을 다 받았을 때만 바꾸고, 하나라도 없으면 아무것도 바꾸지 않는다.
    func changeCurrency(to new: Currency) async throws {
        let today = today
        func needed() -> Set<RateRequest> {
            ledger.ratesNeeded(toChangeTo: new)
                .union(plan.ratesNeeded(toChangeTo: new, today: today))
        }
        try? await receive(needed())
        guard rates.missing(needed()).isEmpty else { throw Failure.noRates }

        var nextLedger = ledger
        nextLedger.changeCurrency(to: new, rates: rates)
        var nextPlan = plan
        try nextPlan.changeCurrency(to: new, today: today, rates: rates)
        try store?.save(nextLedger, replacing: ledger, with: nextPlan)
        ledger = nextLedger
        plan = nextPlan
    }

    private func receive(_ requests: Set<RateRequest>) async throws {
        let missing = rates.missing(requests)
        receiving.formUnion(missing)
        defer { receiving.subtract(missing) }
        var failure: (any Error)?
        for query in RateQuery.queries(for: missing) {
            do {
                for (day, rate) in try query.rates(from: try await rateSource(query)) {
                    rates.add(rate, for: day)
                }
            } catch {
                // 한 통화를 받지 못해도 다른 통화는 받아 둔다.
                failure = error
                continue
            }
            // 저장하지 못해도 다음에 다시 받으면 된다.
            try? store?.save(rates)
        }
        if let failure { throw failure }
    }
}
