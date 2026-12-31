import Foundation

/// 결제, 환불, 이체 한 건. 알림에서 왔든 직접 입력했든 같은 모양이다.
public struct Transaction: Identifiable, Equatable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case payment, refund, transferSent, transferReceived

        public var isTransfer: Bool { self == .transferSent || self == .transferReceived }
    }

    /// 돈이 나간 방법. "빠진 결제 찾기"에서는 PayPay만 비교한다. 예산에서는 구분하지 않는다.
    public enum Method: String, CaseIterable, Codable, Sendable {
        case payPay, cash, other
    }

    /// 적은 방법. 방법이 다르면 같은 결제가 두 번 적혔을 수 있다(SPEC.md 5번).
    ///
    /// 저장할 때 쓰는 이름이므로 바꾸지 않는다.
    public enum Origin: String, CaseIterable, Codable, Sendable {
        /// PayPay 완료 화면을 공유해서.
        case shared
        /// PayPay를 닫을 때 묻는 알림에 답장해서.
        case reply
        /// PayPay 알림으로.
        case notification
        /// 직접 입력해서.
        case manual
        /// 등록해 둔 정기 결제의 날이 되어서.
        case recurring
        /// PayPay 리포트의 한 달 합계에서. 한 건의 결제가 아니라 날짜를 모르는 금액이다.
        case report
    }

    public let id: UUID
    public let kind: Kind
    public private(set) var method: Method
    /// 적은 금액. `currency`의 가장 작은 단위로 센 수다.
    /// 항상 1 이상이고, 더할지 뺄지는 `kind`가 정한다.
    public private(set) var amount: Int
    /// 적은 통화. 가계부 통화와 다를 수 있다.
    public private(set) var currency: Currency
    /// 가게 이름, 이체면 상대 이름. 모르면 빈 문자열.
    public let name: String
    public private(set) var occurredAt: Date
    public private(set) var day: Day
    /// 0~23시. `day`처럼 기록할 때 정해지고, 시간대가 바뀌어도 그대로다.
    public private(set) var hour: Int
    /// 0~59분. `hour`와 같다.
    public private(set) var minute: Int
    /// 이 거래 자신의 번호. 모르면 `nil`.
    public let number: String?
    /// 환불일 때, 원래 결제의 거래 번호. 모르면 `nil`.
    public let refundedPaymentNumber: String?
    /// 적은 방법. 방법을 남기기 전에 저장한 기록이면 `nil`.
    public let origin: Origin?

    private enum CodingKeys: String, CodingKey {
        case id, kind, method, amount, currency, name, occurredAt, day, hour, minute, number
        case refundedPaymentNumber, origin
    }

    public var money: Money { Money(amount, currency) }

    /// 한 달 합계에서 나온 금액이라 언제 썼는지 모르는지. `day`는 어느 달, 어느 생활비 기간에 넣을지만 정한다.
    public var isDayUnknown: Bool { origin == .report }

    /// 금액이 0 이하거나, 엔이 아닌 PayPay면 `nil`.
    public init?(
        id: UUID = UUID(), kind: Kind, method: Method, amount: Int, currency: Currency = .yen,
        name: String,
        occurredAt: Date, timeZone: TimeZone, number: String? = nil,
        refundedPaymentNumber: String? = nil, origin: Origin? = nil
    ) {
        guard amount > 0, method != .payPay || currency == .yen else { return nil }
        self.id = id
        self.kind = kind
        self.method = method
        self.amount = amount
        self.currency = currency
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.occurredAt = occurredAt
        self.day = Day(occurredAt, in: timeZone)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.hour = calendar.component(.hour, from: occurredAt)
        self.minute = calendar.component(.minute, from: occurredAt)
        self.number = number
        self.refundedPaymentNumber = refundedPaymentNumber
        self.origin = origin
    }

    /// 사용자가 고친 것. 번호, 이름, 적은 방법은 그대로다. 새로 만들 수 없는 값이면 `nil`.
    /// `occurredAt`이 `nil`이면 날짜와 시각을 고치지 않은 것이라, 지금 시간대가 달라도 처음 적은 그대로 둔다.
    func edited(money: Money, method: Method, occurredAt: Date?, timeZone: TimeZone) -> Transaction?
    {
        guard
            var new = Transaction(
                id: id, kind: kind, method: method, amount: money.amount,
                currency: money.currency, name: name, occurredAt: occurredAt ?? self.occurredAt,
                timeZone: timeZone, number: number,
                refundedPaymentNumber: refundedPaymentNumber,
                // 사용자가 날짜를 알려줬으면 더는 날짜를 모르는 금액이 아니다.
                origin: isDayUnknown && occurredAt != nil ? .manual : origin)
        else { return nil }
        if occurredAt == nil { (new.day, new.hour, new.minute) = (day, hour, minute) }
        return new
    }
}

extension Transaction {
    /// 통화를 넣기 전에 저장한 기록은 모두 엔이고, 적은 방법을 남기기 전의 기록은 방법을 모른다.
    public init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        id = try saved.decode(UUID.self, forKey: .id)
        kind = try saved.decode(Kind.self, forKey: .kind)
        method = try saved.decode(Method.self, forKey: .method)
        amount = try saved.decode(Int.self, forKey: .amount)
        currency = try saved.decodeIfPresent(Currency.self, forKey: .currency) ?? .yen
        name = try saved.decode(String.self, forKey: .name)
        occurredAt = try saved.decode(Date.self, forKey: .occurredAt)
        day = try saved.decode(Day.self, forKey: .day)
        hour = try saved.decode(Int.self, forKey: .hour)
        minute = try saved.decode(Int.self, forKey: .minute)
        number = try saved.decodeIfPresent(String.self, forKey: .number)
        refundedPaymentNumber = try saved.decodeIfPresent(
            String.self, forKey: .refundedPaymentNumber)
        origin = try saved.decodeIfPresent(Origin.self, forKey: .origin)
    }
}
