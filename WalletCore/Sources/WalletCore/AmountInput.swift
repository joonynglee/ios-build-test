/// 숫자판으로 넣는 금액.
public struct AmountInput: Equatable, Sendable {
    /// 소수점 앞에 넣을 수 있는 가장 긴 자릿수. 9,999,999엔까지다.
    public static let maxDigits = 7
    /// 글자에서 읽은 엔 금액도 이보다 크면 잘못 읽은 것으로 본다.
    static let maxAmount = 9_999_999

    private let maxDigits: Int

    public enum Key: Hashable, Sendable {
        /// 0~9.
        case digit(Int)
        case doubleZero
        /// 소수점. 소수점이 없는 통화에서는 무시한다.
        case point
        case delete
    }

    public private(set) var currency: Currency
    /// 소수점 앞의 숫자.
    public private(set) var whole = 0
    /// 소수점 뒤에 넣은 숫자. 소수점을 누르지 않았으면 `nil`, 누르기만 했으면 빈 글자.
    public private(set) var fraction: String?

    /// `currency`의 가장 작은 단위로 센 금액. 12.5달러는 1250.
    public var amount: Int {
        var amount = whole
        let typed = (fraction ?? "").compactMap(\.wholeNumberValue)
        for place in 0..<currency.decimals {
            amount = amount * 10 + (place < typed.count ? typed[place] : 0)
        }
        return amount
    }

    public var money: Money { Money(amount, currency) }

    public init(_ currency: Currency = .yen, maxDigits: Int = AmountInput.maxDigits) {
        self.currency = currency
        self.maxDigits = maxDigits
    }

    /// 이미 적은 금액을 고칠 때.
    public init(_ money: Money, maxDigits: Int = AmountInput.maxDigits) {
        self.maxDigits = maxDigits
        currency = money.currency
        whole = money.whole
        fraction = money.fraction
    }

    /// 자릿수를 넘기는 숫자는 무시한다. 일부만 넣지 않는다.
    public mutating func press(_ key: Key) {
        switch key {
        case .digit(let digit):
            guard (0...9).contains(digit) else { return }
            guard let fraction else { return setWhole(whole * 10 + digit) }
            if fraction.count < currency.decimals { self.fraction = fraction + String(digit) }
        case .doubleZero:
            if fraction == nil { setWhole(whole * 100) }
        case .point:
            if currency.decimals > 0, fraction == nil { fraction = "" }
        case .delete:
            guard let fraction else { return setWhole(whole / 10) }
            self.fraction = fraction.isEmpty ? nil : String(fraction.dropLast())
        }
    }

    /// 더 길게 넣을 수 없어서 이 글쇠를 무시하는지. 처음부터 할 일이 없는 것(0엔에서 0이나 지우기)은 아니다.
    public func refuses(_ key: Key) -> Bool {
        guard key != .delete, whole > 0 || fraction != nil else { return false }
        var next = self
        next.press(key)
        return next == self
    }

    /// 통화를 바꾼다. 넣은 숫자는 그대로 두고, 소수점이 없는 통화면 소수점 아래만 지운다.
    public mutating func change(to new: Currency) {
        currency = new
        if new.decimals == 0 { fraction = nil }
    }

    private mutating func setWhole(_ next: Int) {
        // 이미 더 긴 금액을 고치는 중이면 줄이는 것은 된다.
        if String(next).count <= maxDigits || next < whole { whole = next }
    }
}
