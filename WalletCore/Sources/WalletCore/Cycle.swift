/// 한 달 생활비를 나눠 쓰는 기간. 시작일이 1일이면 달력의 한 달과 같다. 규칙은 SPEC.md 13번.
public struct Cycle: Hashable, Sendable {
    public let start: Day
    /// 이 기간의 마지막 날.
    public let end: Day

    init(start: Day, end: Day) {
        precondition(start <= end)
        self.start = start
        self.end = end
    }

    /// `day`가 든 달력의 한 달.
    public init(monthOf day: Day) { self.init(start: day.firstOfMonth, end: day.lastOfMonth) }

    public var days: Int { start.days(until: end) + 1 }

    public func contains(_ day: Day) -> Bool { start <= day && day <= end }

    /// 1일부터 말일까지면 "12월"처럼 달 이름으로 부를 수 있다.
    public var isCalendarMonth: Bool { self == Cycle(monthOf: start) }
}

/// 생활비 기간이 매달 며칠에 시작하는지.
public enum CycleStart {
    /// 고를 수 있는 날. 31은 말일이다. 29일과 30일은 없는 달이 있어 말일과 헷갈리므로 뺀다.
    public static let choices = Array(1...28) + [lastDay]
    public static let lastDay = 31

    /// `day`이거나 그 전의 가장 가까운 시작일.
    static func latest(_ startDay: Int, through day: Day) -> Day {
        let inMonth = day.sameMonth(on: startDay)
        return inMonth <= day ? inMonth : day.previousMonth.sameMonth(on: startDay)
    }

    /// `day`보다 뒤의 가장 가까운 시작일.
    static func next(_ startDay: Int, after day: Day) -> Day {
        let inMonth = day.sameMonth(on: startDay)
        return inMonth > day ? inMonth : day.nextMonth.sameMonth(on: startDay)
    }
}

extension Day {
    /// 같은 달의 `number`일. 그 달에 없으면 말일.
    func sameMonth(on number: Int) -> Day { Day(year, month, min(number, daysInMonth))! }

    /// `other`까지 며칠인지. 같은 날이면 0, 앞의 날이면 음수.
    public func days(until other: Day) -> Int { other.serial - serial }

    public func adding(days count: Int) -> Day {
        var month = firstOfMonth
        var left = day - 1 + count
        while left < 0 {
            month = month.previousMonth
            left += month.daysInMonth
        }
        while left >= month.daysInMonth {
            left -= month.daysInMonth
            month = month.nextMonth
        }
        return Day(month.year, month.month, left + 1)!
    }

    /// 하루에 1씩 커지는 수. 날짜 사이를 셀 때만 쓴다.
    private var serial: Int {
        // 3월부터 센다. 그러면 2월 29일이 한 해의 마지막 날이 되어 윤년을 따로 볼 필요가 없다.
        let y = month < 3 ? year - 1 : year
        let m = month < 3 ? month + 9 : month - 3
        return y * 365 + y / 4 - y / 100 + y / 400 + (m * 153 + 2) / 5 + day
    }
}
