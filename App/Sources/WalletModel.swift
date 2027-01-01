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
    /// 화면 아래에 잠깐 띄울 말. 없으면 `nil`.
    private(set) var notice: Notice?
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

    /// 공유 화면이 그사이 적은 것을 읽어 온다. 읽지 못하면 그대로 둔다.
    func reload() {
        guard let saved = try? store?.read() else { return }
        show(saved)
    }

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

    // MARK: 빠진 결제 찾기

    /// 비교할 수 있는 가장 이른 달. 기록이 없으면 이번 달.
    var firstReportMonth: Day {
        min(ledger.entries.map(\.transaction.day).min() ?? today, today).firstOfMonth
    }

    func check(paid: Int, refund: Int?, month: Day) -> ReportCheck {
        ledger.check(paid: paid, refund: refund, month: month, plan: plan)
    }

    /// 차액을 "미정" 한 건으로 적는다.
    func recordDifference(of check: ReportCheck) throws {
        try change {
            _ = try $0.ledger.recordDifference(
                of: check, plan: $0.plan, now: now, timeZone: timeZone, rates: rates)
        }
        Task { await settleRates() }
    }

    func setExtraSentSpending(_ amount: Int, ofSent sent: Int, month: Day) throws {
        try change {
            try $0.ledger.setExtraSentSpending(
                amount, ofSent: sent, month: month, plan: $0.plan, now: now, timeZone: timeZone,
                rates: rates)
        }
        Task { await settleRates() }
    }

    /// 이 기간의, 날짜를 모르는 결제.
    func dayUnknownPayments(in cycle: Cycle) -> [Ledger.Entry] {
        ledger.entries.filter {
            $0.transaction.isDayUnknown && $0.transaction.kind == .payment
                && $0.transaction.day >= cycle.start && $0.transaction.day <= cycle.end
        }
    }

    /// 그날의 결제. 최근 것이 먼저. 날짜를 모르는 결제는 따로 보여준다. 이체와 환불은 보여주는 방법을 아직 정하지 않아 넣지 않는다.
    func payments(on day: Day) -> [Ledger.Entry] {
        ledger.entries
            .filter { $0.transaction.day == day && $0.transaction.kind == .payment && !$0.transaction.isDayUnknown }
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

    /// 그 기간의 하루하루를 하루 몫과 비교한 것.
    func pace(of cycle: Cycle) -> MonthPace { ledger.pace(of: cycle, today: today, plan: plan) }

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
            try $0.ledger.enterPayment(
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
            try $0.ledger.editPayment(
                id, amount: money.amount, method: method, purpose: purpose, occurredAt: date,
                timeZone: timeZone, currency: money.currency, rates: rates)
        }
        Task { await settleRates() }
    }

    /// 실제로 빠져나간 돈. 가계부 통화의 금액이다.
    func setActualAmount(_ amount: Int, for id: UUID) throws {
        try change { try $0.ledger.setActualAmount(amount, for: id) }
    }

    /// 지우고, 잠깐 동안 되돌릴 수 있게 알려준다.
    func deletePayment(_ id: UUID) throws {
        let deletion = try change { try $0.ledger.deletePayment(id) }
        notice = Notice(text: "삭제했어요", deletion: deletion)
    }

    /// 방금 지운 기록을 되돌린다.
    func undoDelete() throws {
        guard let deletion = notice?.deletion else { return }
        try change { try $0.ledger.restore(deletion) }
        notice = nil
        // 환율을 기다리던 기록이면 이어서 받는다.
        Task { await settleRates() }
    }

    /// 적은 것이 지금 화면에 안 보일 때, 어느 날에 적었는지 알려준다.
    func tellSaved(on day: Day) {
        notice = Notice(
            text: day == today ? "오늘 쓴 돈으로 적었어요" : "\(day.text(today: today))에 적었어요")
    }

    /// 그사이 다른 말로 바뀌었으면 그대로 둔다.
    func hide(_ old: Notice) {
        if notice?.id == old.id { notice = nil }
    }

    func setPurpose(_ purpose: String, for id: UUID) throws {
        try change { try $0.ledger.setPurpose(purpose, for: id) }
    }

    /// 공유한 결제를 적는다. 중복 같으면 묻는 상태로 적힌다. 환율은 받지 않는다. 앱을 열 때 받는다.
    func record(_ payment: WalletCore.Transaction) throws -> Ledger.RecordResult {
        try change { $0.ledger.record(payment, rates: rates) }
    }

    /// 화면이 들고 있던 것이 아니라 저장된 최신 기록을 바꾼다. 공유 화면이 그사이 적었을 수 있다.
    @discardableResult
    private func change<Result>(_ body: (inout WalletRecords) throws -> Result) throws -> Result {
        if let store {
            let (saved, result) = try store.update(body)
            show(saved)
            return result
        }
        var next = WalletRecords(ledger: ledger, plan: plan)
        let result = try body(&next)
        show(next)
        return result
    }

    /// 바뀐 것만 넣어서 화면을 괜히 다시 그리지 않는다.
    private func show(_ records: WalletRecords) {
        if ledger != records.ledger { ledger = records.ledger }
        if plan != records.plan { plan = records.plan }
    }

    /// 넘긴 것만 바꾼다.
    func setBudget(monthly: Int?, firstMonth: Int?) throws {
        try change {
            if let monthly { $0.plan.setMonthly(monthly, today: today) }
            if let firstMonth { $0.plan.setFirstMonth(firstMonth, today: today) }
        }
    }

    /// "중복인가요?"의 답.
    func answerDuplicate(_ id: UUID, isSeparate: Bool) throws {
        try change {
            if isSeparate {
                try $0.ledger.confirmSeparate(id)
            } else {
                try $0.ledger.confirmDuplicate(id)
            }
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
        try change { $0.plan.setStartDay(day, in: $0.ledger, today: today) }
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
        try change {
            $0.plan.setRecurring(payment)
            if raisesBudget, let amount = inLedgerCurrency(payment.money),
                let saved = $0.plan.recurring.first(where: { $0.id == payment.id })
            {
                $0.plan.raiseBudget(by: amount, from: saved.nextDay)
            }
            pay(&$0)
        }
        Task { await settleRates() }
    }

    func removeRecurring(_ id: UUID) throws { try change { $0.plan.removeRecurring(id) } }

    /// 앱을 열거나 날이 바뀌었을 때, 그사이 나간 정기 결제를 적는다.
    /// 저장하지 못하면 아무것도 바꾸지 않으므로 다음에 다시 적는다.
    func payRecurring() {
        guard plan.recurring.contains(where: { $0.nextDay <= today }) else { return }
        try? change { pay(&$0) }
        Task { await settleRates() }
    }

    /// 오늘까지 나갔어야 하는 정기 결제를 적는다.
    private func pay(_ records: inout WalletRecords) {
        records.plan.payRecurring(
            into: &records.ledger, today: today, timeZone: timeZone, rates: rates)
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
        try change { $0.plan.setGoal(goal) }
    }

    // MARK: 환율

    /// 아직 없는 환율을 받아 둔다. 받지 못하면 그대로 둔다. 화면은 `rates`를 보고 알려준다.
    func receiveRate(_ request: RateRequest) async { try? await receive([request]) }

    /// 환율을 기다리는 기록을 고친다. 앱을 열 때와 기록할 때 부른다. 받지 못하면 다음에 다시 한다.
    func settleRates() async {
        let needed = ledger.ratesNeeded
        guard !needed.isEmpty else { return }
        try? await receive(needed)
        try? change { $0.ledger.settle(with: rates) }
    }

    /// 가계부 통화를 바꾼다. 필요한 환율을 다 받았을 때만 바꾸고, 하나라도 없으면 아무것도 바꾸지 않는다.
    func changeCurrency(to new: Currency) async throws {
        let today = today
        func needed(_ records: WalletRecords) -> Set<RateRequest> {
            records.ledger.ratesNeeded(toChangeTo: new)
                .union(records.plan.ratesNeeded(toChangeTo: new, today: today))
        }
        try? await receive(needed(WalletRecords(ledger: ledger, plan: plan)))
        try change {
            // 받는 동안 적은 기록이 있으면 필요한 환율도 늘었을 수 있다.
            guard rates.missing(needed($0)).isEmpty else { throw Failure.noRates }
            $0.ledger.changeCurrency(to: new, rates: rates)
            try $0.plan.changeCurrency(to: new, today: today, rates: rates)
        }
        notice = nil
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

/// 화면 아래에 잠깐 띄우는 말.
struct Notice: Identifiable, Equatable {
    let id = UUID()
    let text: String
    /// 있으면 "되돌리기"를 함께 둔다.
    var deletion: Ledger.Deletion?
}
