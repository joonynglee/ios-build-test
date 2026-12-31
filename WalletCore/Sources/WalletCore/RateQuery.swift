import Foundation

/// 환율을 받아오는 곳(Frankfurter)에 보낼 주소를 만들고 답을 읽는다. 규칙은 SPEC.md 10번.
///
/// 주소에는 통화와 날짜만 들어간다. 인터넷에 연결하는 것은 앱이 한다.
public struct RateQuery: Equatable, Sendable {
    public enum Failure: Error { case unreadable }

    /// 그날의 환율이 없을 때 쓸 수 있게, 며칠 앞부터 함께 묻는다.
    private static let earlierDays = 7
    private static let columns = "date,base,quote,rate"

    public let from: Currency
    public let to: Currency
    /// 환율이 필요한 날. 이른 날이 먼저. 하나 이상이다.
    public let days: [Day]

    /// 통화가 같은 것끼리 묶어서 한 번에 묻는다.
    public static func queries(for requests: Set<RateRequest>) -> [RateQuery] {
        var queries: [RateQuery] = []
        for from in Currency.allCases {
            for to in Currency.allCases where from != to {
                let days = requests.filter { $0.from == from && $0.to == to }.map(\.day).sorted()
                if !days.isEmpty { queries.append(RateQuery(from: from, to: to, days: days)) }
            }
        }
        return queries
    }

    /// 답의 숫자를 글자 그대로 읽으려고 JSON 대신 CSV로 받는다. JSON의 숫자는 읽을 때 소수가 조금 달라질 수 있다.
    public var address: String {
        var first = days[0]
        for _ in 1...Self.earlierDays { first = first.yesterday }
        return "https://api.frankfurter.dev/v2/rates.csv?base=\(from.rawValue)&quotes=\(to.rawValue)"
            + "&from=\(Self.text(first))&to=\(Self.text(days[days.count - 1]))"
    }

    /// 필요한 날마다 쓸 환율. 그날 것이 없으면 그 전의 가장 가까운 날 것이고, 그것도 없는 날은 빠진다.
    /// 모르는 모양의 답이면 실패한다.
    public func rates(from answer: String) throws -> [(day: Day, rate: ExchangeRate)] {
        let lines = answer.split(whereSeparator: \.isNewline)
        guard lines.first.map(String.init) == Self.columns else { throw Failure.unreadable }
        let known = try lines.dropFirst().map(read)
        return days.compactMap { day in
            known.filter { $0.day <= day }.max { $0.day < $1.day }.map { (day, $0) }
        }
    }

    private func read(_ line: Substring) throws -> ExchangeRate {
        let parts = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 4, parts[1] == from.rawValue, parts[2] == to.rawValue,
            let day = Self.day(parts[0]),
            // Decimal은 뒤에 다른 글자가 붙어 있어도 앞의 숫자만 읽으므로 먼저 확인한다.
            parts[3].allSatisfy({ $0 == "." || ("0"..."9").contains($0) }),
            parts[3].filter({ $0 == "." }).count <= 1,
            let value = Decimal(string: parts[3], locale: Locale(identifier: "en_US_POSIX")),
            let rate = ExchangeRate(from: from, to: to, value: value, day: day)
        else { throw Failure.unreadable }
        return rate
    }

    /// "2026-12-03"
    private static func text(_ day: Day) -> String {
        [day.month, day.day].reduce(String(day.year)) { $0 + ($1 < 10 ? "-0" : "-") + String($1) }
    }

    private static func day(_ text: String) -> Day? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        return parts.count == 3 ? Day(parts[0], parts[1], parts[2]) : nil
    }
}
