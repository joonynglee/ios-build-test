import Foundation

/// 모으고 싶은 돈의 목표. 규칙은 SPEC.md 11번.
public struct Goal: Equatable, Codable, Sendable {
    /// 모을 돈의 소수점 앞에 넣을 수 있는 가장 긴 자릿수. 원으로는 1,000만이 넘는 목표도 흔하다.
    public static let maxDigits = 9

    public let name: String
    /// 모을 돈. 가계부 통화의 가장 작은 단위로 센 수.
    public let amount: Int
    /// 목표를 정한 날. 이날이 든 기간부터 남긴 생활비를 센다.
    public let start: Day
    /// 모으기로 한 마지막 달의 1일.
    public let until: Day

    /// 이름이 비었거나, 금액이 0 이하거나, 끝나는 달이 시작한 달보다 앞이면 `nil`.
    public init?(name: String, amount: Int, start: Day, until: Day) {
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.amount = amount
        self.start = start
        self.until = until.firstOfMonth
        guard !self.name.isEmpty, amount > 0, start <= until.lastOfMonth else { return nil }
    }

    /// 통화를 바꾼 것.
    func with(amount: Int) -> Goal { Goal(name: name, amount: amount, start: start, until: until)! }
}

/// 목표를 얼마나 모았고 이번 달에 얼마를 모아야 하는지. 따로 저장하지 않고 기록과 생활비에서 매번 계산한다.
public struct GoalProgress: Equatable, Sendable {
    public struct Month: Equatable, Sendable {
        public let cycle: Cycle
        /// 그 기간에 남긴 생활비. 0 이상.
        public let saved: Int
    }

    public let goal: Goal
    /// 목표를 정한 기간부터 지난 기간까지. 오래된 것이 먼저.
    public let months: [Month]
    /// 이번 달에 모을 돈. 다 모았거나 정한 달이 지났으면 0.
    public let toSaveThisMonth: Int
    /// 목표가 없을 때보다 하루에 덜 쓸 돈.
    public let lessPerDay: Int
    /// 이번 달에 모을 돈이 이번 달 남은 생활비보다 많은지.
    public let exceedsBudget: Bool
    /// 정한 달이 지났는데 다 모으지 못했는지.
    public let isLate: Bool

    /// 지난달까지 모은 돈.
    public var saved: Int { months.reduce(0) { $0 + $1.saved } }

    /// 아직 모아야 할 돈. 다 모았으면 0.
    public var left: Int { max(0, goal.amount - saved) }

    /// 몇 퍼센트를 모았는지. 0~100이고 1 미만은 버린다. 다 모으기 전에는 100이 되지 않는다.
    public var percent: Int { min(saved, goal.amount) * 100 / goal.amount }
}

extension BudgetPlan {
    /// 지금 목표의 상태. 목표나 이번 달 생활비가 없으면 `nil`.
    public func goalProgress(in ledger: Ledger, today: Day) -> GoalProgress? {
        goal.flatMap { progress(of: $0, in: ledger, today: today) }
    }

    /// `goal`로 정하면 어떻게 되는지. 아무것도 바꾸지 않는다. 이번 달 생활비가 없으면 `nil`.
    public func progress(of goal: Goal, in ledger: Ledger, today: Day) -> GoalProgress? {
        guard let without = status(of: ledger, on: today) else { return nil }
        let thisCycle = cycle(on: today)

        var months: [GoalProgress.Month] = []
        var cycle = cycle(on: goal.start)
        while cycle.start < thisCycle.start {
            // 생활비가 없던 기간에는 남긴 돈도 없다.
            let left = status(of: ledger, on: cycle.end)?.leftThisMonth
            months.append(GoalProgress.Month(cycle: cycle, saved: max(0, left ?? 0)))
            cycle = self.cycle(after: cycle)
        }

        let left = max(0, goal.amount - months.reduce(0) { $0 + $1.saved })
        let isOver = goal.until.lastOfMonth < thisCycle.start
        // 나머지가 있으면 올린다. 버리면 마지막에 조금 모자란다.
        let cyclesLeft = cyclesLeft(until: goal.until, from: thisCycle)
        let toSave = isOver ? 0 : (left + cyclesLeft - 1) / cyclesLeft
        let share = status(of: ledger, on: today, reserve: toSave)?.todayShare ?? 0

        return GoalProgress(
            goal: goal, months: months, toSaveThisMonth: toSave,
            lessPerDay: without.todayShare - share,
            exceedsBudget: toSave > 0 && toSave > without.leftThisMonth,
            isLate: isOver && left > 0)
    }

    /// 이번 기간을 포함해 몇 번 모을 수 있는지. `until`의 말일까지 끝나는 기간만 센다.
    private func cyclesLeft(until: Day, from thisCycle: Cycle) -> Int {
        var count = 1
        var next = cycle(after: thisCycle)
        while next.end <= until.lastOfMonth {
            count += 1
            next = cycle(after: next)
        }
        return count
    }

    /// 목표의 "언제까지"에서 고를 수 있는 첫 달. 이번 기간이 끝나는 달이다.
    public func firstGoalMonth(today: Day) -> Day { cycle(on: today).end.firstOfMonth }

    /// 이 목표로 정할 수 있는지. 이번 달 남은 생활비로 모을 수 없으면 안 된다.
    /// 지금 목표를 고칠 때는, 이번 달에 모을 돈이 늘지 않으면 된다. 이미 많이 쓴 달에도 목표를 줄일 수 있어야 한다.
    public func canSet(_ new: Goal, in ledger: Ledger, today: Day) -> Bool {
        guard new.until.lastOfMonth >= cycle(on: today).start,
            let next = progress(of: new, in: ledger, today: today)
        else { return false }
        guard next.exceedsBudget else { return true }
        guard let now = goalProgress(in: ledger, today: today) else { return false }
        return next.toSaveThisMonth <= now.toSaveThisMonth
    }
}
