import Foundation

/// 시각이 없는 달력 날짜. 기록할 때 한 번 정해지고, 시간대가 바뀌어도 그대로다.
public struct Day: Hashable, Comparable, Codable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    /// 없는 날짜(예: 2월 30일)면 `nil`.
    public init?(_ year: Int, _ month: Int, _ day: Int) {
        guard (1...12).contains(month),
            (1...Day.numberOfDays(year: year, month: month)).contains(day)
        else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, in timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year!
        month = parts.month!
        day = parts.day!
    }

    /// 오늘을 포함해 이번 달에 남은 날 수. 말일이면 1.
    public var daysLeftInMonth: Int {
        Day.numberOfDays(year: year, month: month) - day + 1
    }

    /// 하루 전날. 1일이면 지난달 말일.
    public var yesterday: Day {
        if day > 1 { return Day(year, month, day - 1)! }
        let (y, m) = month > 1 ? (year, month - 1) : (year - 1, 12)
        return Day(y, m, Day.numberOfDays(year: y, month: m))!
    }

    /// 그 달의 1일과 말일.
    public var firstOfMonth: Day { Day(year, month, 1)! }
    public var lastOfMonth: Day { Day(year, month, daysInMonth)! }

    /// 그 달의 날 수.
    public var daysInMonth: Int { Day.numberOfDays(year: year, month: month) }

    /// 지난달과 다음 달의 1일.
    public var previousMonth: Day { firstOfMonth.yesterday.firstOfMonth }
    public var nextMonth: Day {
        month < 12 ? Day(year, month + 1, 1)! : Day(year + 1, 1, 1)!
    }

    /// 이 달에서 `other`의 달까지 몇 달인지. 같은 달이면 0, 앞의 달이면 음수.
    public func months(until other: Day) -> Int {
        (other.year - year) * 12 + other.month - month
    }

    /// `count`달 뒤의 1일.
    public func adding(months count: Int) -> Day {
        (0..<count).reduce(firstOfMonth) { month, _ in month.nextMonth }
    }

    /// 요일. 일요일이 0, 토요일이 6.
    public var weekday: Int {
        // 사카모토의 방법. 1월과 2월은 지난해에 붙여 센다.
        let shift = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4][month - 1]
        let y = month < 3 ? year - 1 : year
        return (y + y / 4 - y / 100 + y / 400 + shift + day) % 7
    }

    public func isSameMonth(as other: Day) -> Bool {
        year == other.year && month == other.month
    }

    public static func < (a: Day, b: Day) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    private static func numberOfDays(year: Int, month: Int) -> Int {
        switch month {
        case 2:
            let isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            return isLeap ? 29 : 28
        case 4, 6, 9, 11:
            return 30
        default:
            return 31
        }
    }
}
