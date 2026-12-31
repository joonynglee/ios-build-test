import Foundation

/// PayPay를 닫을 때 묻는 알림에 한 답장("968 점심")을 읽는다. 규칙은 SPEC.md 2번.
public enum PayPayReply {
    public enum Reading: Equatable, Sendable {
        /// 용도를 적지 않았으면 `purpose`가 `nil`이고 "미정"으로 남긴다.
        case payment(Transaction, purpose: String?)
        /// 금액을 확실히 읽을 수 없음. 아무것도 적지 않고 금액을 다시 묻는다.
        case askAmount
    }

    /// - Parameter closedAt: PayPay를 닫은 시각. 답장한 시각이 아니다.
    public static func read(_ text: String, closedAt: Date, timeZone: TimeZone) -> Reading {
        var words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        // 숫자가 든 말이 둘 이상이면 어느 쪽이 금액인지 추측하지 않는다("커피 2잔 900").
        let numbers = words.indices.filter { halfWidth(words[$0]).contains(where: isDigit) }
        guard numbers.count == 1, let i = numbers.first,
            let amount = yen(halfWidth(words[i])),
            let payment = Transaction(
                kind: .payment, method: .payPay, amount: amount, name: "", occurredAt: closedAt,
                timeZone: timeZone, origin: .reply)
        else { return .askAmount }

        words.remove(at: i)
        // "968 엔 점심"처럼 띄어 쓴 단위는 용도가 아니다.
        if i < words.count, words[i] == unit { words.remove(at: i) }
        return .payment(payment, purpose: words.isEmpty ? nil : words.joined(separator: " "))
    }

    private static let unit = "엔"

    /// "1,200"이나 "1200엔"을 1200으로. 숫자와 단위 말고 다른 글자가 붙어 있으면 `nil`.
    private static func yen(_ word: String) -> Int? {
        let number = word.hasSuffix(unit) ? String(word.dropLast()) : word
        guard let amount = Int(grouped: number), amount <= AmountInput.maxAmount else { return nil }
        return amount
    }

    private static func isDigit(_ character: Character) -> Bool {
        ("0"..."9").contains(character)
    }

    /// 전각 숫자와 쉼표를 보통 글자로 바꾼다. 일본어 자판에서는 "９６８"처럼 적히기도 한다.
    private static func halfWidth(_ word: String) -> String {
        String(
            word.map { character -> Character in
                if character == "，" { return "," }
                guard ("０"..."９").contains(character), let digit = character.wholeNumberValue
                else { return character }
                return Character(String(digit))
            })
    }
}
