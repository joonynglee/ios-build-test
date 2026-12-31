import Foundation

// PayPay 완료 화면을 공유해서 적는 순서. 규칙은 SPEC.md 2번 "공유해서 적기".

extension PayPayReceipt.Draft {
    public enum Part: CaseIterable, Sendable { case amount, time, name }

    /// 확실히 읽지 못한 것. 사용자에게 무엇을 못 읽었는지 알려준다.
    public var unsure: [Part] {
        Part.allCases.filter {
            switch $0 {
            case .amount: !isAmountSure
            case .time: occurredAt == nil
            case .name: name == nil
            }
        }
    }

    /// 사용자가 맞다고 하면 그대로 저장할 수 있는지. 금액이나 시각이 비어 있으면 먼저 적어야 한다.
    public var isComplete: Bool { amount != nil && occurredAt != nil }

    /// 사용자가 확인하거나 적은 금액과 시각으로 만든 결제. 가게 이름은 읽은 그대로이고, 못 읽었으면 비워 둔다.
    public func payment(amount: Int, occurredAt: Date, timeZone: TimeZone) -> Transaction? {
        Transaction(
            kind: .payment, method: .payPay, amount: amount, name: name ?? "",
            occurredAt: occurredAt, timeZone: timeZone, origin: .shared)
    }
}

extension Ledger {
    /// 공유한 결제를 저장한 뒤에 보여줄 것.
    public enum SharedStep: Equatable, Sendable {
        /// "중복인가요?" 답하기 전에는 예산에 넣지 않는다.
        case asksDuplicate(of: Entry)
        /// "어디에 쓰셨어요?" 답하지 않고 닫으면 "미정"으로 남는다.
        case asksPurpose
        /// "카페로 기록했어요"
        case recorded(purpose: String)
        /// 중복이라고 답했거나 지웠다. 더 물을 것이 없다.
        case finished
    }

    /// 답할 때마다 다시 부르면 다음에 보여줄 것이 나온다. 중복을 용도보다 먼저 묻는다.
    public func sharedStep(for id: UUID) -> SharedStep {
        guard let entry = entries.first(where: { $0.id == id }) else { return .finished }
        switch entry.state {
        case .askingDuplicate(let original):
            guard let original = entries.first(where: { $0.id == original }) else {
                return .finished
            }
            return .asksDuplicate(of: original)
        case .recorded:
            return entry.purposeLabel.map(SharedStep.recorded) ?? .asksPurpose
        case .duplicate, .askingRefundedPayment, .refunded:
            return .finished
        }
    }
}
