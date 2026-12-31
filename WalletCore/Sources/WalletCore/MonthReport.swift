import Foundation

// 빠진 결제 찾기. PayPay 리포트의 한 달 합계와 앱 기록을 비교한다. 규칙은 SPEC.md 2번.

/// 달력의 한 달 동안 PayPay로 쓴 돈을 리포트와 비교한 결과. 금액은 모두 엔이다.
public struct ReportCheck: Equatable, Sendable {
    /// 차액의 까닭은 확실히 알 수 없다. 그래서 단정하는 이름을 쓰지 않는다.
    public enum Finding: Equatable, Sendable {
        case same
        /// 차액이 리포트의 환불 금액과 같다. 支払い額가 환불을 뺀 금액인지 아직 모른다.
        case mayBeRefund
        /// PayPay 쪽이 더 많다. PayPay카드 결제가 다른 달로 잡힌 것일 수도 있다.
        case mayBeMissing
        /// 앱 기록이 더 많다. 저절로 지우거나 고치지 않는다.
        case recordedMore

        /// 화면에 크게 보여줄 말.
        public var message: String {
            switch self {
            case .same: "PayPay와 금액이 같아요"
            case .mayBeRefund: "환불 때문일 수 있어요"
            case .mayBeMissing: "빠진 결제가 있을 수 있어요"
            case .recordedMore: "앱 기록이 더 많아요"
            }
        }
    }

    /// 비교한 달의 1일.
    public let month: Day
    /// 리포트의 支払い額(Paid).
    public let paid: Int
    /// 앱에 적힌 그 달의 PayPay 결제. 환불은 빼지 않은 금액이다.
    public let recorded: Int
    /// 리포트의 返金. 적지 않았으면 `nil`.
    public let refund: Int?
    /// 그 달의 PayPay 결제 중 "중복인가요?"에 아직 답하지 않은 것의 수. `recorded`에 들어 있지 않다.
    public let unanswered: Int
    /// 이 달 1일보다 늦게 생활비를 정하고 앱을 쓰기 시작했으면 그날. 그 전에 쓴 돈도 차액에 섞여 있을 수 있다.
    public let startedOn: Day?

    /// 양수면 PayPay 쪽이, 음수면 앱 기록이 더 많다.
    public var difference: Int { paid - recorded }

    public var finding: Finding {
        if difference == 0 { return .same }
        // 지운 결제의 환불이면 차액이 양수, 支払い額가 환불을 뺀 금액이면 음수로 나온다.
        if let refund, refund > 0, abs(difference) == refund { return .mayBeRefund }
        return difference > 0 ? .mayBeMissing : .recordedMore
    }
}

/// 그 달에 보낸 돈 중 지출로 친 금액. 엔이다.
public struct SentSpending: Equatable, Sendable {
    /// 한 건씩 "지출로 반영"한 송금.
    public let oneByOne: Int
    /// 한 달 합계에서 추가로 지출로 친 금액.
    public let extra: Int
}

extension BudgetPlan {
    /// 생활비를 처음 정한 날.
    fileprivate var firstDay: Day? {
        monthly.first.map { firstMonth(on: $0.start)?.start ?? $0.start }
    }

    /// 한 달 합계에서 나온, 날짜를 모르는 돈을 둘 날. 아직 오지 않은 달이면 `nil`.
    ///
    /// 이번 달 것은 오늘 두고 남은 날에 나눈다. 지난달 것은 지금 생활비 기간보다 앞에 두어 이번 예산을 바꾸지 않는다.
    fileprivate func dayForTotal(of month: Day, today: Day) -> Day? {
        guard month.firstOfMonth <= today.firstOfMonth else { return nil }
        if month.isSameMonth(as: today) { return today }
        let start = cycle(on: today).start
        return start > month.firstOfMonth
            ? min(month.lastOfMonth, start.yesterday) : month.lastOfMonth
    }
}

extension Ledger {
    // MARK: 비교

    /// 리포트의 한 달 합계와 앱 기록을 비교한다. 아무것도 바꾸지 않는다.
    /// - Parameters:
    ///   - paid: 리포트의 支払い額.
    ///   - refund: 리포트의 返金. 적지 않았으면 `nil`.
    ///   - month: 비교할 달의 아무 날. 생활비 시작일과 상관없이 달력의 한 달이다.
    public func check(paid: Int, refund: Int? = nil, month: Day, plan: BudgetPlan) -> ReportCheck {
        let payments = entries.filter {
            $0.transaction.kind == .payment && $0.transaction.method == .payPay
                && $0.transaction.day.isSameMonth(as: month)
        }
        let start = plan.firstDay
        return ReportCheck(
            month: month.firstOfMonth, paid: paid,
            // 가계부 통화로 바꾼 금액이 아니라 적은 금액이다. PayPay는 늘 엔이다.
            recorded: payments.filter { $0.state == .recorded }
                .reduce(0) { $0 + $1.transaction.amount },
            refund: refund,
            unanswered: payments.filter {
                if case .askingDuplicate = $0.state { true } else { false }
            }.count,
            startedOn: start.flatMap { $0 > month.firstOfMonth ? $0 : nil })
    }

    /// 차액을 용도 "미정"인 결제 한 건으로 적는다. 사용자가 고른 뒤에만 부른다.
    ///
    /// 비교한 뒤 기록이 바뀌었으면 적지 않고 `outdatedCheck`로 실패한다.
    /// - Returns: 적은 기록의 번호.
    @discardableResult
    public mutating func recordDifference(
        of check: ReportCheck, plan: BudgetPlan, now: Date, timeZone: TimeZone,
        rates: ExchangeRates = ExchangeRates()
    ) throws -> UUID {
        guard check.difference > 0 else { throw Failure.notAllowed }
        let latest = self.check(
            paid: check.paid, refund: check.refund, month: check.month, plan: plan)
        guard latest.recorded == check.recorded else { throw Failure.outdatedCheck }
        return try recordTotal(
            .payment, check.difference, of: check.month, plan: plan, now: now,
            timeZone: timeZone, rates: rates)
    }

    // MARK: 송금

    /// 그 달에 지출로 친 송금. "이미 반영한 금액"으로 보여준다.
    public func sentSpending(in month: Day) -> SentSpending {
        let counted = entries.filter {
            $0.transaction.kind == .transferSent && $0.transaction.method == .payPay
                && $0.state == .recorded && $0.transferCounts
                && $0.transaction.day.isSameMonth(as: month)
        }
        func sum(_ entries: [Entry]) -> Int { entries.reduce(0) { $0 + $1.transaction.amount } }
        return SentSpending(
            oneByOne: sum(counted.filter { !$0.transaction.isDayUnknown }),
            extra: sum(counted.filter(\.transaction.isDayUnknown)))
    }

    /// 한 달 송금 합계 중 추가로 지출로 칠 금액을 정한다. 같은 달에 다시 정하면 더하지 않고 새 금액으로 바꾼다. 0이면 없앤다.
    /// - Parameter sent: 리포트의 Sent. 한 건씩 반영한 금액과 더해 이보다 많을 수 없다.
    public mutating func setExtraSentSpending(
        _ amount: Int, ofSent sent: Int, month: Day, plan: BudgetPlan, now: Date,
        timeZone: TimeZone, rates: ExchangeRates = ExchangeRates()
    ) throws {
        let current = sentSpending(in: month)
        guard amount >= 0 else { throw Failure.notAllowed }
        guard current.oneByOne + amount <= sent else { throw Failure.exceedsSent }
        // 그대로면 이미 반영한 환율과 날짜도 그대로 둔다.
        guard amount != current.extra else { return }

        var next = self
        next.removeExtraSent(in: month)
        if amount > 0 {
            let id = try next.recordTotal(
                .transferSent, amount, of: month, plan: plan, now: now, timeZone: timeZone,
                rates: rates)
            try next.setTransferCounts(true, for: id)
        }
        self = next
    }

    // MARK: 도구

    /// 한 달 합계에서 나온 금액을 한 건으로 적는다.
    private mutating func recordTotal(
        _ kind: Transaction.Kind, _ amount: Int, of month: Day, plan: BudgetPlan, now: Date,
        timeZone: TimeZone, rates: ExchangeRates
    ) throws -> UUID {
        let today = Day(now, in: timeZone)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let day = plan.dayForTotal(of: month, today: today),
            let date = day == today
                ? now
                : calendar.date(
                    from: DateComponents(
                        year: day.year, month: day.month, day: day.day, hour: 12)),
            let total = Transaction(
                kind: kind, method: .payPay, amount: amount, name: "", occurredAt: date,
                timeZone: timeZone, origin: .report)
        else { throw Failure.notAllowed }
        record(total, rates: rates)
        return total.id
    }
}
