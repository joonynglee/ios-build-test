import Foundation

/// 고를 수 있는 통화. 규칙은 SPEC.md 10번.
///
/// 저장할 때 쓰는 이름(JPY 등)이므로 바꾸지 않는다.
public enum Currency: String, CaseIterable, Codable, Sendable {
    case yen = "JPY"
    case won = "KRW"
    case dollar = "USD"
    case yuan = "CNY"

    /// 소수점 아래 자릿수.
    public var decimals: Int {
        switch self {
        case .yen, .won: 0
        case .dollar, .yuan: 2
        }
    }
}

/// 통화가 붙은 금액.
public struct Money: Hashable, Codable, Sendable {
    /// 그 통화의 가장 작은 단위로 센 수. 12.50달러는 1250.
    public let amount: Int
    public let currency: Currency

    public init(_ amount: Int, _ currency: Currency) {
        self.amount = amount
        self.currency = currency
    }

    /// 소수점 앞의 숫자. 12.50달러면 12.
    public var whole: Int { amount / unit }

    /// 소수점 뒤의 숫자. 12.50달러면 "50". 소수점 아래가 없으면 `nil`.
    public var fraction: String? {
        let rest = abs(amount % unit)
        guard rest > 0 else { return nil }
        let digits = String(rest)
        return String(repeating: "0", count: currency.decimals - digits.count) + digits
    }

    private var unit: Int { (0..<currency.decimals).reduce(1) { unit, _ in unit * 10 } }
}

/// 어느 날의 환율 하나.
public struct ExchangeRate: Equatable, Sendable {
    public let from: Currency
    public let to: Currency
    /// `from` 하나(1달러, 1원)가 `to`로 얼마인지.
    public let value: Decimal
    /// 이 환율이 나온 날. 쉬는 날에는 물어본 날보다 앞선다.
    public let day: Day

    /// 환율이 0 이하거나 같은 통화끼리면 `nil`.
    public init?(from: Currency, to: Currency, value: Decimal, day: Day) {
        guard value > 0, from != to else { return nil }
        self.from = from
        self.to = to
        self.value = value
        self.day = day
    }

    /// `from`의 금액을 `to`로 바꾼다. 가장 작은 단위에서 반올림하고, 0이 되면 1로 한다.
    public func convert(_ amount: Int) -> Int {
        guard amount > 0 else { return 0 }
        var exact = Decimal(
            sign: .plus, exponent: to.decimals - from.decimals,
            significand: Decimal(amount) * value)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &exact, 0, .plain)
        return max(1, NSDecimalNumber(decimal: rounded).intValue)
    }
}

/// 환율은 글자로 저장한다. 숫자로 저장하면 읽을 때 소수가 조금 달라질 수 있다.
extension ExchangeRate: Codable {
    private enum CodingKeys: String, CodingKey { case from, to, value, day }

    public init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        let text = try saved.decode(String.self, forKey: .value)
        guard
            let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")),
            let rate = ExchangeRate(
                from: try saved.decode(Currency.self, forKey: .from),
                to: try saved.decode(Currency.self, forKey: .to), value: value,
                day: try saved.decode(Day.self, forKey: .day))
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .value, in: saved, debugDescription: "환율을 읽을 수 없다")
        }
        self = rate
    }

    public func encode(to encoder: any Encoder) throws {
        var saved = encoder.container(keyedBy: CodingKeys.self)
        try saved.encode(from, forKey: .from)
        try saved.encode(to, forKey: .to)
        try saved.encode(value.description, forKey: .value)
        try saved.encode(day, forKey: .day)
    }
}

/// 물어봐야 하는 환율. 밖으로 보내는 것은 이 세 가지뿐이다.
public struct RateRequest: Hashable, Codable, Sendable {
    public let from: Currency
    public let to: Currency
    public let day: Day

    public init(from: Currency, to: Currency, day: Day) {
        self.from = from
        self.to = to
        self.day = day
    }
}

/// 지금까지 받아 둔 환율.
public struct ExchangeRates: Equatable, Codable, Sendable {
    private struct Answer: Equatable, Codable, Sendable {
        let request: RateRequest
        let rate: ExchangeRate
    }

    private var answers: [Answer] = []

    public init() {}

    /// `day`의 환율을 물어 받은 답을 넣는다. 쉬는 날이면 `rate.day`는 그 전의 가장 가까운 날이다.
    /// 같은 날을 이미 받았으면 처음 받은 것을 그대로 둔다.
    public mutating func add(_ rate: ExchangeRate, for day: Day) {
        let request = RateRequest(from: rate.from, to: rate.to, day: day)
        guard !answers.contains(where: { $0.request == request }) else { return }
        answers.append(Answer(request: request, rate: rate))
    }

    /// 그날의 환율. 아직 받지 못했으면 받아 둔 것 중 가장 최근 환율이고 `isFinal`이 `false`다.
    /// 하나도 없으면 `nil`.
    public func rate(from: Currency, to: Currency, on day: Day)
        -> (rate: ExchangeRate, isFinal: Bool)?
    {
        let request = RateRequest(from: from, to: to, day: day)
        if let exact = answers.first(where: { $0.request == request }) { return (exact.rate, true) }
        return answers.filter { $0.request.from == from && $0.request.to == to }
            .max { $0.request.day < $1.request.day }.map { ($0.rate, false) }
    }

    /// `requests` 중 아직 받지 못한 것.
    public func missing(_ requests: Set<RateRequest>) -> Set<RateRequest> {
        requests.subtracting(answers.map(\.request))
    }
}
