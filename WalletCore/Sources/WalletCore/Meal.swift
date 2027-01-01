/// 끼니. 답은 "식사"로 저장하고, 어느 끼니인지는 결제 시각으로 정한다. 규칙은 SPEC.md 2번.
enum Meal: String, CaseIterable {
    case breakfast = "아침"
    case lunch = "점심"
    case dinner = "저녁"
    case lateNight = "야식"

    private static let stored = "식사"

    fileprivate init(hour: Int) {
        switch hour {
        case 4..<10: self = .breakfast
        case 10..<16: self = .lunch
        case 16..<22: self = .dinner
        default: self = .lateNight
        }
    }

    private var label: String { self == .lateNight ? rawValue : "\(rawValue) \(Meal.stored)" }

    /// 결제 시각으로 끼니를 알 수 있는지. 이체한 시각은 밥 먹은 시각이 아니고, 한 달 합계는 시각을 모른다.
    private static func hasMealTime(_ transaction: Transaction) -> Bool {
        transaction.kind == .payment && !transaction.isDayUnknown
    }

    /// 저장할 용도. 결제에 끼니로 답했으면 "식사", 아니면 답 그대로.
    static func purpose(for answer: String, in transaction: Transaction) -> String {
        guard hasMealTime(transaction) else { return answer }
        return isMeal(answer) ? stored : answer
    }

    fileprivate static func isMeal(_ answer: String) -> Bool {
        answer == stored || allCases.contains { answer == $0.rawValue || answer == $0.label }
    }

    /// 화면에 보여줄 말. 결제의 "식사"만 시각에 맞춰 바꾼다.
    static func label(for purpose: String, in transaction: Transaction) -> String {
        guard hasMealTime(transaction), purpose == stored else { return purpose }
        return Meal(hour: transaction.hour).label
    }
}

/// 화면에서 끼니를 고를 때 쓰는 말.
public enum MealName {
    /// 그 시각의 끼니. "점심"
    public static func at(hour: Int) -> String { Meal(hour: hour).rawValue }

    /// "식사", "점심", "점심 식사"처럼 끼니를 적은 말인지.
    public static func matches(_ purpose: String) -> Bool { Meal.isMeal(purpose) }
}
