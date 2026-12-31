/// 한 기간 동안 하루하루 쓴 돈. 규칙은 SPEC.md 12번.
public struct MonthHistory: Equatable, Sendable {
    /// 기간의 첫날. 생활비 시작일이 1일이면 그 달의 1일.
    public let start: Day
    /// 첫날부터 마지막 날까지. 환불이나 받은 돈이 더 많은 날은 0보다 작을 수 있다.
    public let daily: [Int]
    /// 한 달 합계에서 나와 날짜를 모르는 금액. 하루하루의 금액에는 없고 `total`에만 들어 있다.
    public let dayUnknown: Int

    init(start: Day, daily: [Int], dayUnknown: Int = 0) {
        self.start = start
        self.daily = daily
        self.dayUnknown = dayUnknown
    }

    public var total: Int { daily.reduce(0, +) + dayUnknown }

    /// 기간의 모든 날.
    public var days: [Day] { daily.indices.map { start.adding(days: $0) } }

    /// 그날 쓴 돈. 이 기간의 날이 아니면 0.
    public func spent(on day: Day) -> Int {
        let index = start.days(until: day)
        return daily.indices.contains(index) ? daily[index] : 0
    }

    /// 첫날부터 `day`까지 쓴 돈. 날짜를 모르는 금액은 넣지 않는다.
    public func total(through day: Day) -> Int {
        daily.prefix(max(0, start.days(until: day) + 1)).reduce(0, +)
    }

    /// 달력에서 굵게 보여줄 "많이 쓴 날". 첫날부터 `last`까지의 하루 평균보다 1.5배 이상 쓴 날이다.
    ///
    /// 쓴 날이 사흘이 안 되면 비교할 것이 없어 비운다.
    public func heavyDays(through last: Day) -> Set<Day> {
        let days = daily.prefix(max(0, start.days(until: last) + 1))
        let total = days.reduce(0, +)
        guard total > 0, days.filter({ $0 > 0 }).count >= 3 else { return [] }
        // 쓴 돈 ≥ 합계 ÷ 날 수 × 1.5. 나누지 않고 비교해서 버리는 돈이 없다.
        return Set(
            days.indices.filter { days[$0] * days.count * 2 >= total * 3 }
                .map { start.adding(days: $0) })
    }
}

extension Ledger {
    /// `day`가 든 달의 내역. 날마다 `spent(on:)`과 같은 금액이다.
    public func history(ofMonth day: Day) -> MonthHistory { history(of: Cycle(monthOf: day)) }

    /// 한 기간의 내역.
    public func history(of cycle: Cycle) -> MonthHistory {
        var daily = Array(repeating: 0, count: cycle.days)
        var dayUnknown = 0
        for entry in entries {
            guard let (day, amount) = spending(of: entry), cycle.contains(day) else { continue }
            if isDayUnknown(entry) {
                dayUnknown += amount
            } else {
                daily[cycle.start.days(until: day)] += amount
            }
        }
        return MonthHistory(start: cycle.start, daily: daily, dayUnknown: dayUnknown)
    }

    /// 가장 오래된 기록의 날짜. 기록이 없으면 `nil`.
    public var firstDay: Day? { entries.map(\.transaction.day).min() }
}
