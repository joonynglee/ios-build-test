import Foundation

/// 모든 기록을 보관하고 중복, 환불, 이체, 용도를 구분하는 장부. 규칙은 SPEC.md 2번과 4~6번.
public struct Ledger: Equatable, Codable, Sendable {
    /// 번호로 비교할 수 없을 때, 이 시간 안의 같은 거래는 중복인지 묻는다.
    public static let duplicateWindow: TimeInterval = 5 * 60

    /// PayPay를 닫았을 때, 이 시간 안의 PayPay 결제가 이미 있으면 묻지 않는다.
    public static let recentPaymentWindow: TimeInterval = 10 * 60

    /// 여러 가게가 같이 쓰는 문구. 이름만으로 가게를 알 수 없으므로 용도를 기억하지 않고, 환불도 이름으로 연결하지 않는다.
    public static let sharedNames: Set<String> = [
        "国内加盟店への支払いを受付",
        "海外加盟店への支払いを受付",
    ]

    public enum State: Equatable, Codable, Sendable {
        case recorded
        /// "중복인가요?" 답을 기다리는 중. 예산에 넣지 않는다.
        case askingDuplicate(of: UUID)
        /// 사용자가 중복이라고 답함. 예산에 넣지 않는다.
        case duplicate(of: UUID)
        /// "어느 결제의 환불인가요?" 답을 기다리는 중. 예산에 넣지 않는다.
        case askingRefundedPayment
        case refunded(payment: UUID)
    }

    /// 적은 금액을 가계부 통화로 어떻게 넣었는지. 규칙은 SPEC.md 10번.
    public enum Booking: Equatable, Codable, Sendable {
        /// 가계부 통화 그대로. 바꾸지 않았다.
        case asIs
        /// 환율로 바꾼 금액. 한 번 반영하면 환율이 바뀌어도 그대로 둔다.
        /// `isFinal`이 `false`면 그날의 환율을 아직 받지 못해, 가장 최근 환율로 먼저 넣은 것이다.
        case converted(amount: Int, rate: ExchangeRate, isFinal: Bool)
        /// 받아 둔 환율이 하나도 없다. 환율을 받을 때까지 예산에 넣지 않는다.
        case waitingForRate
    }

    public struct Entry: Identifiable, Equatable, Codable, Sendable {
        public internal(set) var transaction: Transaction
        public internal(set) var state: State
        /// 이체를 예산에 반영할지. 이체가 아니면 쓰이지 않는다.
        public internal(set) var transferCounts = false
        /// 무엇에 썼는지. 끼니는 "식사"로만 저장한다. 화면에는 `purposeLabel`을 쓴다.
        public internal(set) var purpose: String?
        /// `purpose`가 사용자가 직접 한 답인지. 자동으로 채운 것이면 `false`.
        var isAnswered = false
        /// 사용자가 고친, 실제로 빠져나간 돈. 적은 금액 대신 이 금액을 예산에 넣는다.
        public internal(set) var actual: Money?
        /// 환불에는 쓰이지 않는다. 환불은 원래 결제에서 계산한다.
        public internal(set) var booking = Booking.asIs
        /// 생활비와 따로 내는 돈인지. 기록만 하고 예산과 합계에는 넣지 않는다.
        public internal(set) var isOutsideBudget = false

        private enum CodingKeys: String, CodingKey {
            case transaction, state, transferCounts, purpose, isAnswered, actual, booking
            case isOutsideBudget
        }

        public var id: UUID { transaction.id }

        /// 가계부 통화로 바꿀 금액.
        var source: Money { actual ?? transaction.money }

        /// 가계부 금액. 환율을 기다리는 중이면 `nil`. 환불은 `Ledger.bookedAmount(of:)`를 쓴다.
        public var booked: Int? {
            switch booking {
            case .asIs: source.amount
            case .converted(let amount, _, _): amount
            case .waitingForRate: nil
            }
        }

        /// 적은 금액 중 `part`만큼의 가계부 금액. 결제에 쓴 환율로 바꾼다.
        func booked(part: Int) -> Int? {
            guard let booked else { return nil }
            let whole = transaction.amount
            if part == whole { return booked }
            // 실제 금액으로 고쳤으면 환율을 모르므로 비율대로 나눈다.
            if actual != nil { return (booked * part * 2 + whole) / (whole * 2) }
            if case .converted(_, let rate, _) = booking { return min(booked, rate.convert(part)) }
            return part
        }

        /// 이미 넣은 금액을 그날의 환율로 고치거나 새로 넣어야 하는지.
        var needsRate: Bool {
            guard transaction.kind != .refund else { return false }
            switch booking {
            case .asIs, .converted(_, _, true): return false
            case .converted(_, _, false), .waitingForRate: return true
            }
        }

        /// 화면에 크게 보여줄 용도. 끼니는 결제 시각에 맞춘다(예: "점심 식사").
        /// 아직 모르면 `nil`이고 "미정"으로 보인다. 작게 보여줄 원래 이름은 `transaction.name`.
        public var purposeLabel: String? {
            purpose.map { Meal.label(for: $0, in: transaction) }
        }
    }

    public enum RecordResult: Equatable, Sendable {
        case saved(State)
        /// 확실한 중복이라 저장하지 않음.
        case alreadyRecorded(UUID)
    }

    public enum Failure: Error, Equatable {
        case notFound
        /// 지금 상태나 종류에서는 할 수 없는 일.
        case notAllowed
        case refundExceedsPayment
        case emptyPurpose
        /// 비교한 뒤에 기록이 바뀌었다. 다시 비교해야 한다.
        case outdatedCheck
        /// 지출로 칠 송금이 그 달에 보낸 돈보다 많다.
        case exceedsSent
    }

    public private(set) var entries: [Entry] = []
    /// 가계부 통화. 예산과 합계는 모두 이 통화다.
    public private(set) var currency: Currency

    public init(currency: Currency = .yen) { self.currency = currency }

    /// 저장해 둔 기록으로 장부를 되살린다. 순서는 기록한 순서 그대로여야 한다.
    public init(entries: [Entry], currency: Currency = .yen) {
        self.entries = entries
        self.currency = currency
    }

    // MARK: 기록

    @discardableResult
    public mutating func record(_ new: Transaction, rates: ExchangeRates = ExchangeRates())
        -> RecordResult
    {
        let state: State
        switch findDuplicate(of: new) {
        case .certain(let id): return .alreadyRecorded(id)
        case .possible(let id): state = .askingDuplicate(of: id)
        case .none: state = stateWhenNotDuplicate(new)
        }
        let purpose = storeKey(new).flatMap { rememberedPurpose($0) }
        let booking = new.kind == .refund ? .asIs : book(new.money, on: new.day, rates)
        entries.append(
            Entry(transaction: new, state: state, purpose: purpose, booking: booking))
        return .saved(state)
    }

    public enum ManualResult: Equatable, Sendable {
        case saved
        /// 이미 적은 이 기록과 같아 보인다. 아직 아무것도 저장하지 않았다.
        case looksDuplicate(of: Entry)
    }

    /// 직접 입력한 결제를 적는다. 가게 이름은 모르고, 용도는 비워 두면 "미정"이다.
    ///
    /// 중복 같으면 적지 않고 알려준다. 사용자가 "따로 산 거예요"라고 답하면 `isSeparate`로 다시 부른다.
    /// - Parameter currency: 적은 통화. 없으면 가계부 통화.
    public mutating func enterPayment(
        amount: Int, method: Transaction.Method, purpose: String, occurredAt: Date,
        timeZone: TimeZone, isSeparate: Bool = false, currency: Currency? = nil,
        rates: ExchangeRates = ExchangeRates()
    ) throws -> ManualResult {
        guard
            let payment = Transaction(
                kind: .payment, method: method, amount: amount,
                currency: currency ?? self.currency, name: "", occurredAt: occurredAt,
                timeZone: timeZone, origin: .manual)
        else { throw Failure.notAllowed }

        var next = self
        if case .saved(.askingDuplicate(let id)) = next.record(payment, rates: rates) {
            guard isSeparate else {
                let original = entries[try index(of: id)]
                return .looksDuplicate(of: original)
            }
            try next.confirmSeparate(payment.id)
        }
        if !purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            try next.setPurpose(purpose, for: payment.id)
        }
        self = next
        return .saved
    }

    /// 앱이 스스로 적은 기록의 용도와, 생활비와 따로 내는 돈인지를 남긴다. 사용자가 답한 것으로 보지 않는다.
    mutating func mark(_ id: UUID, purpose: String, isOutsideBudget: Bool) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[i].purpose = purpose
        entries[i].isOutsideBudget = isOutsideBudget
    }

    /// PayPay를 닫았을 때 "방금 결제했어요?"라고 물을지. 방금 결제한 PayPay 기록이 있으면 묻지 않는다.
    public func shouldAskAfterClosingPayPay(at closedAt: Date) -> Bool {
        !entries.map(\.transaction).contains {
            $0.kind == .payment && $0.method == .payPay && !$0.isDayUnknown
                && (0...Ledger.recentPaymentWindow).contains(
                    closedAt.timeIntervalSince($0.occurredAt))
        }
    }

    // MARK: 사용자의 답

    /// "중복이에요"
    public mutating func confirmDuplicate(_ id: UUID) throws {
        let i = try index(of: id)
        guard case .askingDuplicate(let original) = entries[i].state else {
            throw Failure.notAllowed
        }
        entries[i].state = .duplicate(of: original)
    }

    /// "따로 산 거예요". 중복이라고 잘못 답한 것을 되돌릴 때도 쓴다.
    public mutating func confirmSeparate(_ id: UUID) throws {
        let i = try index(of: id)
        switch entries[i].state {
        case .askingDuplicate, .duplicate:
            entries[i].state = stateWhenNotDuplicate(entries[i].transaction)
        default:
            throw Failure.notAllowed
        }
    }

    /// 환불을 원래 결제에 연결한다. 이미 연결된 환불을 다른 결제로 옮길 때도 쓴다.
    public mutating func applyRefund(_ id: UUID, to paymentID: UUID) throws {
        let i = try index(of: id)
        let payment = entries[try index(of: paymentID)]
        switch entries[i].state {
        case .askingRefundedPayment, .refunded: break
        default: throw Failure.notAllowed
        }
        let refund = entries[i].transaction
        guard isRefundable(payment, by: refund) else { throw Failure.notAllowed }
        guard refundableAmount(of: payment, ignoring: id) >= refund.amount else {
            throw Failure.refundExceedsPayment
        }
        entries[i].state = .refunded(payment: paymentID)
    }

    /// 용도를 적거나 고친다. 같은 이름의 결제에 한 답이 모두 같으면 다음부터 자동으로 쓰고,
    /// 같은 이름의 "미정" 기록도 함께 채운다. 이미 용도가 있는 지난 기록은 바꾸지 않는다.
    public mutating func setPurpose(_ text: String, for id: UUID) throws {
        let i = try index(of: id)
        guard entries[i].transaction.kind != .refund else { throw Failure.notAllowed }
        let answer = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty else { throw Failure.emptyPurpose }

        entries[i].purpose = Meal.purpose(for: answer, in: entries[i].transaction)
        entries[i].isAnswered = true
        guard let store = storeKey(entries[i].transaction),
            let purpose = rememberedPurpose(store)
        else { return }
        for j in entries.indices
        where entries[j].purpose == nil && storeKey(entries[j].transaction) == store {
            entries[j].purpose = purpose
        }
    }

    /// 결제의 금액, 방법, 용도, 날짜를 고친다. 용도를 비우면 "미정"이 된다.
    ///
    /// 사용자가 보고 고친 것이라 중복인지 다시 묻지 않는다.
    /// 금액, 통화, 날짜가 그대로면 이미 반영한 가계부 금액도 그대로 둔다.
    /// 적은 금액이나 통화를 고치면, 전에 고친 실제 금액은 맞지 않으므로 지운다.
    /// - Parameter occurredAt: 날짜와 시각을 고치지 않았으면 `nil`.
    public mutating func editPayment(
        _ id: UUID, amount: Int, method: Transaction.Method, purpose: String, occurredAt: Date?,
        timeZone: TimeZone, currency: Currency? = nil, rates: ExchangeRates = ExchangeRates()
    ) throws {
        let i = try index(of: id)
        let old = entries[i]
        guard old.transaction.kind == .payment,
            let new = old.transaction.edited(
                money: Money(amount, currency ?? old.transaction.currency), method: method,
                occurredAt: occurredAt, timeZone: timeZone)
        else { throw Failure.notAllowed }
        let refunds = entries.filter { $0.state == .refunded(payment: id) }.map(\.transaction)
        guard refunds.reduce(0, { $0 + $1.amount }) <= amount else {
            throw Failure.refundExceedsPayment
        }
        guard
            refunds.allSatisfy({
                $0.occurredAt >= new.occurredAt && $0.currency == new.currency
            })
        else {
            throw Failure.notAllowed
        }

        var next = self
        next.entries[i].transaction = new
        let isSameMoney = new.money == old.transaction.money
        if !isSameMoney { next.entries[i].actual = nil }
        if !isSameMoney || new.day != old.transaction.day {
            next.entries[i].booking = next.book(next.entries[i].source, on: new.day, rates)
        }
        let answer = purpose.trimmingCharacters(in: .whitespacesAndNewlines)
        // 그대로 둔 용도는 새로 답한 것으로 보지 않는다.
        if answer.isEmpty {
            next.entries[i].purpose = nil
            next.entries[i].isAnswered = false
        } else if answer != old.purposeLabel {
            try next.setPurpose(answer, for: id)
        }
        self = next
    }

    /// 실제로 빠져나간 돈을 적을 수 있는지. 환율로 바꾼 적이 있는 결제만 된다.
    public func canSetActualAmount(for entry: Entry) -> Bool {
        entry.transaction.kind == .payment
            && (entry.transaction.currency != currency || entry.actual != nil)
    }

    /// 다른 통화로 적은 결제에서 실제로 빠져나간 돈을 적는다. 가계부 통화의 금액이다.
    /// 적은 금액은 그대로 남고, 고친 금액은 환율로 다시 계산하지 않는다.
    public mutating func setActualAmount(_ amount: Int, for id: UUID) throws {
        let i = try index(of: id)
        guard amount > 0, canSetActualAmount(for: entries[i]) else { throw Failure.notAllowed }
        entries[i].actual = Money(amount, currency)
        entries[i].booking = .asIs
    }

    /// 지운 결제와, 그 때문에 함께 바뀐 기록. 잠깐 들고 있다가 되돌릴 때 쓴다. 저장하지 않는다.
    public struct Deletion: Equatable, Sendable {
        fileprivate struct Change: Equatable, Sendable {
            let id: UUID
            let before: State
            let after: State
        }

        fileprivate let entry: Entry
        fileprivate let index: Int
        fileprivate let currency: Currency
        fileprivate var changes: [Change] = []
    }

    /// 결제를 지운다. 받은 값을 `restore(_:)`에 넘기면 되돌릴 수 있다.
    @discardableResult
    public mutating func deletePayment(_ id: UUID) throws -> Deletion {
        let i = try index(of: id)
        guard entries[i].transaction.kind == .payment else { throw Failure.notAllowed }
        var deletion = Deletion(entry: entries.remove(at: i), index: i, currency: currency)
        for j in entries.indices {
            let before = entries[j].state
            switch before {
            case .refunded(let payment) where payment == id:
                // 어느 결제의 환불인지 추측하지 않고 다시 묻는다.
                entries[j].state = .askingRefundedPayment
            case .askingDuplicate(let original) where original == id:
                // 비교할 기록이 없어졌으니 더 물을 것이 없다.
                entries[j].state = stateWhenNotDuplicate(entries[j].transaction)
            default:
                // 중복이라고 답한 기록은 지운 결제와 같은 것이므로 되살리지 않는다.
                break
            }
            if entries[j].state != before {
                deletion.changes.append(
                    .init(id: entries[j].id, before: before, after: entries[j].state))
            }
        }
        return deletion
    }

    /// 지운 결제를 있던 자리에 되돌린다. 이미 있으면 그대로 둔다.
    /// 그사이 가계부 통화를 바꿨으면 지운 금액이 맞지 않으므로 되돌리지 않는다.
    public mutating func restore(_ deletion: Deletion) throws {
        guard deletion.currency == currency else { throw Failure.notAllowed }
        guard !entries.contains(where: { $0.id == deletion.entry.id }) else { return }
        entries.insert(deletion.entry, at: min(deletion.index, entries.count))
        for change in deletion.changes {
            // 지운 뒤에 사용자가 다시 답한 기록은 그 답을 따른다.
            guard let i = entries.firstIndex(where: { $0.id == change.id }),
                entries[i].state == change.after
            else { continue }
            entries[i].state = change.before
        }
    }

    /// 한 달 송금 합계에서 추가로 지출로 친 금액을 없앤다.
    mutating func removeExtraSent(in month: Day) {
        entries.removeAll {
            $0.transaction.kind == .transferSent && $0.transaction.isDayUnknown
                && $0.transaction.day.isSameMonth(as: month)
        }
    }

    /// 용도를 적을 때 눌러서 고를 수 있는, 전에 쓴 용도. 같은 가게에 한 답이 먼저, 그다음은 최근 것부터.
    public func purposeSuggestions(for id: UUID, limit: Int = 8) -> [String] {
        guard let transaction = entries.first(where: { $0.id == id })?.transaction else {
            return []
        }
        var found = previousAnswers(for: id)
        for entry in entries.reversed()
        where entry.transaction.kind == .payment && entry.transaction.origin != .recurring {
            guard found.count < limit else { break }
            guard let purpose = entry.purpose.map({ Meal.label(for: $0, in: transaction) }),
                !found.contains(where: { $0.lowercased() == purpose.lowercased() })
            else { continue }
            found.append(purpose)
        }
        return Array(found.prefix(limit))
    }

    /// 용도를 물을 때 고르기 쉽게 보여줄, 같은 이름에 전에 한 답. 최근 기록의 답이 먼저.
    public func previousAnswers(for id: UUID) -> [String] {
        guard let transaction = entries.first(where: { $0.id == id })?.transaction,
            let store = storeKey(transaction)
        else { return [] }
        return answers(store).map { Meal.label(for: $0, in: transaction) }
    }

    /// 이체를 예산에 반영하거나 다시 제외한다.
    public mutating func setTransferCounts(_ counts: Bool, for id: UUID) throws {
        let i = try index(of: id)
        guard entries[i].transaction.kind.isTransfer else { throw Failure.notAllowed }
        entries[i].transferCounts = counts
    }

    /// 사용자에게 보여줄 환불 후보. 같은 가게가 먼저, 그 안에서는 최근 결제가 먼저.
    public func refundCandidates(for id: UUID) -> [Entry] {
        guard let refund = entries.first(where: { $0.id == id })?.transaction,
            refund.kind == .refund
        else { return [] }
        return
            entries
            .filter {
                isRefundable($0, by: refund)
                    && refundableAmount(of: $0, ignoring: id) >= refund.amount
            }
            .sorted { a, b in
                let aSame = a.transaction.name == refund.name
                let bSame = b.transaction.name == refund.name
                if aSame != bSame { return aSame }
                return a.transaction.occurredAt > b.transaction.occurredAt
            }
    }

    // MARK: 통화

    /// 이 기록의 가계부 금액. 환율을 기다리는 중이거나, 원래 결제를 모르는 환불이면 `nil`.
    /// 환불은 원래 결제에 쓴 환율로 바꾼다.
    public func bookedAmount(of entry: Entry) -> Int? {
        guard entry.transaction.kind == .refund else { return entry.booked }
        guard case .refunded(let paymentID) = entry.state,
            let payment = entries.first(where: { $0.id == paymentID })
        else { return nil }
        // 여러 번 나눠 환불받아도 반올림 때문에 합계가 어긋나지 않게, 앞의 환불까지 더해서 바꾼다.
        let before = entries.prefix { $0.id != entry.id }
            .filter { $0.state == entry.state }
            .reduce(0) { $0 + $1.transaction.amount }
        guard let upToThis = payment.booked(part: before + entry.transaction.amount),
            let upToLast = before == 0 ? 0 : payment.booked(part: before)
        else { return nil }
        return upToThis - upToLast
    }

    /// 아직 그날의 환율로 넣지 못한 기록에 필요한 환율.
    public var ratesNeeded: Set<RateRequest> {
        Set(
            entries.filter(\.needsRate).map {
                RateRequest(from: $0.source.currency, to: currency, day: $0.transaction.day)
            })
    }

    /// 새로 받은 환율로, 환율을 기다리던 기록과 먼저 넣어 둔 기록을 고친다.
    /// 그날의 환율로 한 번 넣은 기록은 다시 바꾸지 않는다.
    public mutating func settle(with rates: ExchangeRates) {
        for i in entries.indices where entries[i].needsRate {
            let booking = book(entries[i].source, on: entries[i].transaction.day, rates)
            if case .converted(_, _, let isFinal) = booking,
                isFinal || entries[i].booking == .waitingForRate
            {
                entries[i].booking = booking
            }
        }
    }

    /// 가계부 통화를 `new`로 바꿀 때 필요한 환율.
    public func ratesNeeded(toChangeTo new: Currency) -> Set<RateRequest> {
        guard new != currency else { return [] }
        return Set(
            entries.filter { $0.transaction.kind != .refund && $0.source.currency != new }.map {
                RateRequest(from: $0.source.currency, to: new, day: $0.transaction.day)
            })
    }

    /// 가계부 통화를 바꾼다. 모든 기록을 처음 적은 금액(고쳤으면 고친 금액)에서, 기록한 날의 환율로 다시 계산한다.
    /// 생활비는 `BudgetPlan.changeCurrency`로 함께 바꿔야 한다.
    public mutating func changeCurrency(to new: Currency, rates: ExchangeRates) {
        guard new != currency else { return }
        currency = new
        for i in entries.indices where entries[i].transaction.kind != .refund {
            entries[i].booking = book(entries[i].source, on: entries[i].transaction.day, rates)
        }
    }

    private func book(_ money: Money, on day: Day, _ rates: ExchangeRates) -> Booking {
        guard money.currency != currency else { return .asIs }
        guard let (rate, isFinal) = rates.rate(from: money.currency, to: currency, on: day) else {
            return .waitingForRate
        }
        return .converted(amount: rate.convert(money.amount), rate: rate, isFinal: isFinal)
    }

    // MARK: 예산

    /// - Parameters:
    ///   - start: 이날부터 쓴 돈만 센다. 없으면 1일부터.
    ///   - end: 생활비를 나눠 쓰는 마지막 날. 없으면 말일.
    ///   - reserve: 목표를 위해 이번 달에 모을 돈(`GoalProgress.toSaveThisMonth`).
    public func budgetStatus(
        monthlyBudget: Int, today: Day, since start: Day? = nil, through end: Day? = nil,
        reserve: Int = 0
    ) -> BudgetStatus {
        let spent = spending(asOf: today, since: start)
        return BudgetStatus(
            monthlyBudget: monthlyBudget, spentBeforeToday: spent.before,
            spentToday: spent.today, today: today, end: end, reserve: reserve)
    }

    /// 가계부 통화로 지금 `price`를 쓰면 어떻게 되는지 미리 본다. 아무것도 기록하지 않는다. 0엔이면 지금 상태다.
    /// 예산을 정하기 전에는 부를 수 없다. 화면에서 예산 설정으로 안내한다.
    public func preview(
        price: Int, monthlyBudget: Int, today: Day, since start: Day? = nil,
        through end: Day? = nil, reserve: Int = 0
    ) -> PurchasePreview {
        let spent = spending(asOf: today, since: start)
        return PurchasePreview(
            price: price, monthlyBudget: monthlyBudget, spentBeforeToday: spent.before,
            spentToday: spent.today, today: today, end: end, reserve: reserve)
    }

    /// 다른 통화로 넣은 가격의 미리보기. 같은 금액을 진짜로 기록할 때와 같은 환율을 쓴다.
    /// 받아 둔 환율이 하나도 없으면 `nil`. 금액이 0이면 환율이 없어도 지금 상태다.
    public func preview(
        price: Money, monthlyBudget: Int, today: Day, since start: Day? = nil,
        through end: Day? = nil, reserve: Int = 0, rates: ExchangeRates
    ) -> PurchasePreview? {
        let amount: Int
        switch book(price, on: today, rates) {
        case .asIs: amount = price.amount
        case .converted(let converted, _, _): amount = converted
        case .waitingForRate:
            guard price.amount == 0 else { return nil }
            amount = 0
        }
        return preview(
            price: amount, monthlyBudget: monthlyBudget, today: today, since: start,
            through: end, reserve: reserve)
    }

    /// 그날 쓴 돈. 예산에 넣는 것만 세고, 환불은 원래 결제한 날에서 뺀다. 날짜를 모르는 금액은 넣지 않는다.
    public func spent(on day: Day) -> Int {
        entries.reduce(0) { sum, entry in
            guard let (spentDay, amount) = spending(of: entry), spentDay == day,
                !isDayUnknown(entry)
            else { return sum }
            return sum + amount
        }
    }

    /// 언제 쓴 돈인지 모르는지. 환불은 원래 결제를 따른다.
    func isDayUnknown(_ entry: Entry) -> Bool {
        guard case .refunded(let paymentID) = entry.state else {
            return entry.transaction.isDayUnknown
        }
        return entries.first { $0.id == paymentID }?.transaction.isDayUnknown ?? false
    }

    /// `start`부터 어제까지 쓴 돈과 오늘 쓴 돈. 날짜를 모르는 금액은 오늘 적었어도 어제까지 쓴 돈이다.
    private func spending(asOf today: Day, since start: Day?) -> (before: Int, today: Int) {
        let start = start ?? today.firstOfMonth
        var before = 0
        var spentToday = 0
        for entry in entries {
            guard let (day, amount) = spending(of: entry) else { continue }
            if day == today, !isDayUnknown(entry) {
                spentToday += amount
            } else if day <= today, day >= start {
                before += amount
            }
        }
        return (before, spentToday)
    }

    /// 이 기록이 어느 날의 지출을 얼마나 바꾸는지. 예산과 상관없거나 환율을 기다리는 중이면 `nil`.
    func spending(of entry: Entry) -> (Day, Int)? {
        guard !entry.isOutsideBudget, let amount = bookedAmount(of: entry) else { return nil }
        let transaction = entry.transaction
        switch (transaction.kind, entry.state) {
        case (.payment, .recorded):
            return (transaction.day, amount)
        case (.refund, .refunded(let paymentID)):
            // 환불받은 날이 아니라 원래 결제한 날의 지출을 줄인다.
            guard let payment = entries.first(where: { $0.id == paymentID }),
                !payment.isOutsideBudget
            else { return nil }
            return (payment.transaction.day, -amount)
        case (.transferSent, .recorded) where entry.transferCounts:
            return (transaction.day, amount)
        case (.transferReceived, .recorded) where entry.transferCounts:
            return (transaction.day, -amount)
        default:
            return nil
        }
    }

    // MARK: 용도 기억

    /// 용도를 기억할 때 쓰는 가게 이름. 대소문자는 구분하지 않는다.
    /// 결제가 아니거나, 이름을 모르거나, 여러 가게가 같이 쓰는 문구면 `nil`.
    private func storeKey(_ transaction: Transaction) -> String? {
        guard transaction.kind == .payment, !transaction.name.isEmpty,
            !Ledger.sharedNames.contains(transaction.name)
        else { return nil }
        return transaction.name.lowercased()
    }

    /// 이 이름에 사용자가 직접 한 서로 다른 답. 최근 기록의 답이 먼저.
    private func answers(_ store: String) -> [String] {
        var found: [String] = []
        for entry in entries.reversed()
        where entry.isAnswered && storeKey(entry.transaction) == store {
            guard let answer = entry.purpose,
                !found.contains(where: { $0.lowercased() == answer.lowercased() })
            else { continue }
            found.append(answer)
        }
        return found
    }

    /// 자동으로 쓸 용도. 답한 적이 없거나 답이 서로 다르면 `nil`이고, 사용자에게 묻는다.
    private func rememberedPurpose(_ store: String) -> String? {
        let found = answers(store)
        return found.count == 1 ? found[0] : nil
    }

    // MARK: 중복 찾기

    private enum DuplicateMatch {
        case certain(UUID), possible(UUID), none
    }

    private func findDuplicate(of new: Transaction) -> DuplicateMatch {
        // 한 달 합계에서 나온 금액은 한 건의 결제가 아니라서 비교할 수 없다.
        guard !new.isDayUnknown else { return .none }
        let sameKind = entries.map(\.transaction).filter {
            $0.kind == new.kind && !$0.isDayUnknown
        }

        if let number = new.number {
            let sameNumber = sameKind.filter { $0.number == number }
            if let same = sameNumber.first(where: { $0.money == new.money }) {
                return .certain(same.id)
            }
            if let conflicting = sameNumber.first { return .possible(conflicting.id) }
        }

        func distance(_ other: Transaction) -> TimeInterval {
            abs(other.occurredAt.timeIntervalSince(new.occurredAt))
        }
        let near =
            sameKind
            .filter {
                // 둘 다 번호가 있으면 위에서 이미 다른 거래로 판명됐다.
                ($0.number == nil || new.number == nil)
                    // 같은 날 같은 금액인 구독이 둘일 수 있다. 앱이 등록한 대로 적은 것이라 물을 것이 없다.
                    && !($0.origin == .recurring && new.origin == .recurring)
                    && $0.money == new.money && distance($0) <= Ledger.duplicateWindow
            }
        func closest(where isMatch: (Transaction) -> Bool) -> Transaction? {
            near.filter(isMatch).min { distance($0) < distance($1) }
        }
        let match =
            closest { $0.name == new.name } ?? closest { isRecordedAnotherWay($0, new) }
            ?? sameKind.first { isSameRecurring($0, new) }
        return match.map { .possible($0.id) } ?? .none
    }

    /// 둘 다 PayPay 결제인데 적은 방법이 다른지. 이때는 가게 이름이 달라도 같은 결제일 수 있다.
    /// 방법을 모르는 옛 기록은 비교하지 않는다.
    private func isRecordedAnotherWay(_ a: Transaction, _ b: Transaction) -> Bool {
        guard let first = a.origin, let second = b.origin, first != second else { return false }
        return [a, b].allSatisfy { $0.kind == .payment && $0.method == .payPay }
    }

    /// 한쪽만 정기 결제로 적은 것이고 날짜와 금액이 같은지. 정기 결제는 나간 시각을 모르므로 5분을 따지지 않는다.
    private func isSameRecurring(_ a: Transaction, _ b: Transaction) -> Bool {
        (a.origin == .recurring) != (b.origin == .recurring)
            && a.kind == .payment && a.day == b.day && a.money == b.money
    }

    // MARK: 환불 연결

    private func stateWhenNotDuplicate(_ transaction: Transaction) -> State {
        guard transaction.kind == .refund else { return .recorded }
        guard let payment = findRefundedPayment(for: transaction) else {
            return .askingRefundedPayment
        }
        return .refunded(payment: payment.id)
    }

    /// 확실할 때만 결제를 돌려준다. 애매하면 `nil`.
    private func findRefundedPayment(for refund: Transaction) -> Entry? {
        let payments = entries.filter { isRefundable($0, by: refund) }
        if let number = refund.refundedPaymentNumber {
            return payments.first {
                $0.transaction.number == number && refundableAmount(of: $0) >= refund.amount
            }
        }
        guard !refund.name.isEmpty, !Ledger.sharedNames.contains(refund.name) else { return nil }
        let matches = payments.filter {
            $0.transaction.name == refund.name && refundableAmount(of: $0) == refund.amount
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private func isRefundable(_ entry: Entry, by refund: Transaction) -> Bool {
        entry.transaction.kind == .payment && entry.state == .recorded
            && entry.transaction.currency == refund.currency
            && entry.transaction.occurredAt <= refund.occurredAt
    }

    /// 적은 결제 금액에서 이미 환불된 금액을 뺀 것. 적은 통화의 금액이다.
    private func refundableAmount(of payment: Entry, ignoring refundID: UUID? = nil) -> Int {
        entries.reduce(payment.transaction.amount) { left, entry in
            entry.state == .refunded(payment: payment.id) && entry.id != refundID
                ? left - entry.transaction.amount : left
        }
    }

    private func index(of id: UUID) throws -> Int {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { throw Failure.notFound }
        return i
    }
}

extension Ledger.Entry {
    /// 통화를 넣기 전에 저장한 기록은 엔 가계부에 엔으로 적은 것이다.
    public init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        transaction = try saved.decode(Transaction.self, forKey: .transaction)
        state = try saved.decode(Ledger.State.self, forKey: .state)
        transferCounts = try saved.decode(Bool.self, forKey: .transferCounts)
        purpose = try saved.decodeIfPresent(String.self, forKey: .purpose)
        isAnswered = try saved.decode(Bool.self, forKey: .isAnswered)
        actual = try saved.decodeIfPresent(Money.self, forKey: .actual)
        booking = try saved.decodeIfPresent(Ledger.Booking.self, forKey: .booking) ?? .asIs
        isOutsideBudget =
            try saved.decodeIfPresent(Bool.self, forKey: .isOutsideBudget) ?? false
    }
}
