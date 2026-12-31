/// 한 기간의 하루하루를 그날의 하루 몫과 비교한 것. 규칙은 SPEC.md 12번. 저장하지 않고 매번 계산한다.
public struct MonthPace: Equatable, Sendable {
    /// 그날의 하루 몫보다 많이 쓴 날. 그래프의 진한 막대와 달력의 굵은 금액이다.
    public let overDays: Set<Day>
    /// 어제까지 하루 몫을 지킨 날. 이번 기간에 말할 만할 때만 있다.
    public let kept: MonthAnalysis.Kept?
    /// 오늘 더 쓰지 않았을 때 내일부터 하루에 쓸 수 있는 돈. 보여줄 것이 없으면 `nil`.
    public let tomorrowShare: Int?
}

extension Ledger {
    /// `cycle`을 하루 몫과 비교한다. 이번 기간은 홈의 오늘 몫과, 끝난 기간은 분석의 "하루 몫을 지킨 날"과 같은 계산이다.
    public func pace(of cycle: Cycle, today: Day, plan: BudgetPlan) -> MonthPace {
        guard cycle.contains(today) else {
            return MonthPace(
                overDays: Set(daysAgainstShare(in: cycle, plan: plan).filter(\.isOver).map(\.day)),
                kept: nil, tomorrowShare: nil)
        }
        let reserve = plan.goalProgress(in: self, today: today)?.toSaveThisMonth ?? 0
        // 시차가 큰 곳으로 가면 오늘이 시작한 날보다 앞일 수 있다.
        guard let period = plan.period(on: today), period.start <= today,
            let status = plan.status(of: self, on: today, reserve: reserve)
        else { return MonthPace(overDays: [], kept: nil, tomorrowShare: nil) }

        // 중간에 시작한 기간은 시작한 날부터 본다.
        let days = (0...period.start.days(until: today)).map { period.start.adding(days: $0) }
        let over = days.filter {
            (plan.status(of: self, on: $0, reserve: reserve)?.leftToday ?? 0) < 0
        }
        let hasSpending = entries.contains {
            guard let (day, _) = spending(of: $0) else { return false }
            return day >= period.start && day <= today
        }
        let past = days.count - 1
        let kept = past - over.filter { $0 < today }.count
        let isWorthSaying = hasSpending && past >= 3 && kept > 0 && status.leftThisMonth >= 0
        let tomorrow =
            preview(
                price: 0, monthlyBudget: period.amount, today: today, since: period.start,
                through: cycle.end, reserve: reserve
            ).tomorrowShare ?? 0
        return MonthPace(
            overDays: Set(over),
            kept: isWorthSaying ? MonthAnalysis.Kept(days: kept, total: past) : nil,
            tomorrowShare: hasSpending && tomorrow > 0 ? tomorrow : nil)
    }

    /// 끝난 기간의 날마다 하루 몫을 넘겼는지. 생활비가 없던 기간이면 비어 있다.
    ///
    /// 목표를 위해 빼 둔 돈은 넣지 않고, 그 기간의 생활비만으로 하루 몫을 정한다.
    /// 그래야 나중에 목표를 고치거나 지워도 지난달의 결과가 바뀌지 않는다.
    func daysAgainstShare(in cycle: Cycle, plan: BudgetPlan) -> [(day: Day, isOver: Bool)] {
        guard let period = plan.period(on: cycle.end) else { return [] }
        let history = history(of: cycle)
        var before = 0
        return history.days.filter { $0 >= period.start }.map { day in
            let spent = history.spent(on: day)
            let status = BudgetStatus(
                monthlyBudget: period.amount, spentBeforeToday: before, spentToday: spent,
                today: day, end: cycle.end)
            before += spent
            return (day, status.leftToday < 0)
        }
    }
}
