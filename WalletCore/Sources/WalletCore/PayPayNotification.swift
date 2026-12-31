import Foundation

/// PayPay 알림 본문에서 돈이 오간 내용만 골라 읽는다. 광고와 쿠폰은 버린다.
///
/// 지금은 실제로 받아 본 결제 알림만 안다. 환불, 이체 등은 실제 문구를 받은 뒤에 추가한다.
///
///     取引が完了しました。
///     金額：2,480 円
///     取引番号：01234567890123456789
///     店舗名：サンプル商店
public enum PayPayNotification {
    public enum Reading: Equatable, Sendable {
        case transaction(Transaction)
        /// 돈이 오간 것 같지만 확실히 읽을 수 없음. 조용히 버리지 말고 사용자에게 알린다.
        case unreadable
        /// 광고, 쿠폰 등 돈이 오가지 않은 알림. 저장하지도 알리지도 않는다.
        case ignored
    }

    /// - Parameter receivedAt: 알림을 받은 시각. 본문에는 결제 시각이 없다.
    public static func read(_ body: String, receivedAt: Date, timeZone: TimeZone) -> Reading {
        let lines = body.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }

        let isCompleted = lines.contains("取引が完了しました。")
        let amountText = value(of: "金額", in: lines)
        // 광고에도 "1,000円" 같은 글자는 나온다. 거래 알림의 고정된 줄이 있을 때만 돈 이야기로 본다.
        guard isCompleted || amountText != nil else { return .ignored }

        guard isCompleted,
            let amount = amountText.flatMap(yen),
            let store = value(of: "店舗名", in: lines),
            let payment = Transaction(
                kind: .payment, method: .payPay, amount: amount, name: store,
                occurredAt: receivedAt, timeZone: timeZone,
                number: value(of: "取引番号", in: lines), origin: .notification)
        else { return .unreadable }
        return .transaction(payment)
    }

    /// "이름：값" 줄에서 값을 꺼낸다. 비어 있으면 `nil`.
    private static func value(of label: String, in lines: [String]) -> String? {
        for line in lines where line.hasPrefix(label) {
            let rest = line.dropFirst(label.count).trimmingCharacters(in: .whitespaces)
            guard let colon = rest.first, colon == "：" || colon == ":" else { continue }
            let value = rest.dropFirst().trimmingCharacters(in: .whitespaces)
            return value.isEmpty ? nil : value
        }
        return nil
    }

    /// "1,234 円"을 1234로. 쉼표 위치까지 맞아야 한다. 잘린 금액을 잘못 읽지 않기 위해서다.
    private static func yen(_ text: String) -> Int? {
        guard text.hasSuffix("円") else { return nil }
        return Int(grouped: text.dropLast().trimmingCharacters(in: .whitespaces))
    }
}

extension Int {
    /// "1,234"나 "1234"를 1234로. 숫자가 아닌 글자가 있거나 쉼표 위치가 틀리면 `nil`.
    init?(grouped text: String) {
        let groups = text.split(separator: ",", omittingEmptySubsequences: false)
        guard groups.allSatisfy({ !$0.isEmpty && $0.allSatisfy { ("0"..."9").contains($0) } }),
            groups.count == 1
                || (groups[0].count <= 3 && groups.dropFirst().allSatisfy { $0.count == 3 })
        else { return nil }
        self.init(groups.joined())
    }
}
