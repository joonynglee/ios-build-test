import Foundation

/// 공유한 PayPay 완료 화면에서 읽은 글자로 결제를 알아낸다. 규칙은 SPEC.md 2번.
///
/// 이미지에서 글자를 읽는 것은 앱이 하고, 여기서는 읽은 글자만 받는다.
/// 지금은 실제로 받아 본 영어 화면만 안다. 일본어 화면은 실제 이미지를 받은 뒤에 추가한다.
///
///     サンプル商店
///     サンプル商店新宿1丁目店
///     2026/12/31 13:40
///     2,480 yen
///     Payment Completed
///     Pending Points
///     24 pt (to be awarded 1/30)
public enum PayPayReceipt {
    /// 이미지에서 읽은 글자 한 줄.
    public struct Line: Equatable, Sendable {
        public let text: String
        /// 이미지 맨 위에서 글자 위쪽까지의 거리. 아래로 갈수록 크다.
        public let top: Double
        /// 글자의 높이. `top`과 같은 단위면 된다.
        public let height: Double

        public init(text: String, top: Double, height: Double) {
            self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            self.top = top
            self.height = height
        }

        fileprivate var middle: Double { top + height / 2 }
    }

    /// 확실하지 않은 결제에서 읽은 것. 읽지 못한 것은 `nil`이고 사용자가 적는다.
    public struct Draft: Equatable, Sendable {
        public let amount: Int?
        /// `false`면 금액을 읽었더라도 "금액이 맞나요?"라고 묻고, 눌러야 저장한다.
        public let isAmountSure: Bool
        public let name: String?
        public let occurredAt: Date?
    }

    public enum Reading: Equatable, Sendable {
        case payment(Transaction)
        /// 결제는 맞지만 확실히 읽지 못한 것이 있다. 저장하기 전에 사용자에게 묻는다.
        case needsCheck(Draft)
        /// 결제 완료 화면이 아니다. 저장하지 않는다.
        case notPayment
    }

    /// - Parameters:
    ///   - lines: 순서는 상관없다. 위치로 다시 줄을 세운다.
    ///   - now: 공유한 시각.
    public static func read(_ lines: [Line], now: Date, timeZone: TimeZone) -> Reading {
        let lines = lines.filter { !$0.text.isEmpty }.sorted { $0.middle < $1.middle }
        let marks = lines.indices.filter { lines[$0].text == "Payment Completed" }
        let times = lines.indices.filter { !paidTimes(lines[$0].text).isEmpty }
        let dates = lines.reduce(0) {
            $0 + $1.text.matches(of: /[0-9]{4}\/[0-9]{1,2}\/[0-9]{1,2}/).count
        }
        // 날짜가 여러 개면 내역 목록이다.
        guard marks.count == 1, times.count == 1, dates == 1,
            let mark = marks.first, let time = times.first
        else { return .notPayment }

        let (amount, isAmountSure) = readAmount(in: lines, between: time, and: mark)
        let name = storeName(lines[..<min(time, mark)])
        // 아직 오지 않은 시각에 결제했을 수는 없다. 그래도 두 가지로 읽을 수 있으면 고르지 않는다.
        let moments = paidTimes(lines[time].text).compactMap { date($0, timeZone) }
            .filter { $0 <= now }
        let occurredAt = moments.count == 1 ? moments.first : nil

        if isAmountSure, let amount, let name, let occurredAt,
            let payment = Transaction(
                kind: .payment, method: .payPay, amount: amount, name: name,
                occurredAt: occurredAt, timeZone: timeZone, origin: .shared)
        {
            return .payment(payment)
        }
        return .needsCheck(
            Draft(amount: amount, isAmountSure: isAmountSure, name: name, occurredAt: occurredAt))
    }

    // MARK: 가게

    /// 두 줄이면 작은 줄(지점까지 적힌 이름), 한 줄이면 그 줄. 그 밖에는 추측하지 않는다.
    private static func storeName(_ lines: ArraySlice<Line>) -> String? {
        guard let first = lines.first, let last = lines.last, lines.count <= 2 else { return nil }
        if lines.count == 1 { return first.text }
        if first.height == last.height { return nil }
        return first.height < last.height ? first.text : last.text
    }

    // MARK: 결제 시각

    /// "2026/12/31 13:40"의 숫자 다섯 개. 모양이 다르면 비어 있다.
    ///
    /// 아이폰은 띄어쓰기를 빼고 "2026/12/3113:40"으로 읽기도 한다. 그때는 나눌 수 있는 모든 방법을 돌려준다.
    private static func paidTimes(_ text: String) -> [[Int]] {
        let spaced = /([0-9]{4})\/([0-9]{1,2})\/([0-9]{1,2}) +([0-9]{1,2}):([0-9]{2})/
        if let found = text.wholeMatch(of: spaced)?.output {
            return [[found.1, found.2, found.3, found.4, found.5].compactMap { Int($0) }]
        }
        let joined = /([0-9]{4})\/([0-9]{1,2})\/([0-9]{2,4}):([0-9]{2})/
        guard let found = text.wholeMatch(of: joined)?.output else { return [] }
        return (1...2).compactMap { dayLength -> [Int]? in
            let day = found.3.prefix(dayLength), hour = found.3.dropFirst(dayLength)
            guard (1...2).contains(hour.count) else { return nil }
            return [found.1, found.2, day, hour, found.4].compactMap { Int($0) }
        }
    }

    /// 없는 날짜나 시각(예: 25시)이면 `nil`.
    private static func date(_ parts: [Int], _ timeZone: TimeZone) -> Date? {
        guard parts.count == 5, let day = Day(parts[0], parts[1], parts[2]),
            (0...23).contains(parts[3]), (0...59).contains(parts[4])
        else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(
            from: DateComponents(
                year: day.year, month: day.month, day: day.day, hour: parts[3], minute: parts[4]))
    }

    // MARK: 금액

    /// 결제 시각과 완료 표시 사이에서 가장 큰 글자의 숫자. 아래쪽 포인트는 보지 않는다.
    private static func readAmount(in lines: [Line], between time: Int, and mark: Int)
        -> (amount: Int?, isSure: Bool)
    {
        let numbers = lines.indices.filter {
            time < $0 && $0 < mark && lines[$0].text.contains(/[0-9]/)
        }
        let height = numbers.map { lines[$0].height }.max()
        let biggest = numbers.filter { lines[$0].height == height }
        guard biggest.count == 1, let i = biggest.first,
            let found = lines[i].text.wholeMatch(of: /([0-9,]+) *(yen)?/)?.output,
            let amount = exactAmount(found.1)
        else { return (nil, false) }

        // 상세 내역이 펼쳐져 있으면 합계가 또 보인다. 나머지 엔 금액 중 가장 큰 것이 합계다.
        let others: [Int?] = lines.indices.filter { $0 > time && $0 != i }.flatMap {
            lines[$0].text.matches(of: /([0-9,]+) *yen/).map { exactAmount($0.output.1) }
        }
        // 하나라도 읽지 못했으면 같은지 알 수 없다.
        let read = others.compactMap { $0 }
        let isSameTotal = read.count == others.count && (read.max() ?? amount) == amount
        return (amount, found.2 != nil && isSameTotal)
    }

    /// 쉼표까지 화면에 나오는 모양 그대로일 때만 읽는다. 1,000 이상인데 쉼표가 없으면 `nil`.
    private static func exactAmount(_ text: Substring) -> Int? {
        guard let amount = Int(grouped: String(text)), (1...AmountInput.maxAmount).contains(amount),
            text.contains(",") == (amount >= 1_000), text.first != "0"
        else { return nil }
        return amount
    }
}
