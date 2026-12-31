/// 한 달 동안 쓴 돈의 분석. 규칙은 SPEC.md 12번. 저장하지 않고 기록과 생활비에서 매번 계산한다.
public struct MonthAnalysis: Equatable, Sendable {
    /// 지난 기간과 비교. 이번 기간은 지난 기간의 같은 날 수까지, 끝난 기간은 전체끼리 비교한다.
    public struct Comparison: Equatable, Sendable {
        /// 이 기간과 지난 기간에서 각각 어느 날까지 셌는지.
        public let day: Day
        public let previousDay: Day
        public let spent: Int
        public let previousSpent: Int

        /// 음수면 그만큼 덜 쓴 것.
        public var difference: Int { spent - previousSpent }
    }

    /// 한 용도에 쓴 돈. 끼니는 나누지 않고 "식사"로 합친다.
    public struct Use: Equatable, Sendable {
        /// 용도를 아직 모르면 `nil`.
        public let name: String?
        public let count: Int
        public let amount: Int
    }

    /// 많은 것부터 5개에 들지 못한 용도들.
    public struct Rest: Equatable, Sendable {
        /// 용도가 몇 가지인지.
        public let kinds: Int
        public let amount: Int
    }

    /// 지난달보다 가장 많이 늘어난 용도.
    public struct Growth: Equatable, Sendable {
        public let use: Use
        public let increase: Int
    }

    /// 가장 자주 간 가게.
    public struct Shop: Equatable, Sendable {
        public let name: String
        public let count: Int
        public let amount: Int
    }

    /// 하루 몫을 지킨 날. 끝난 달에만 있다.
    public struct Kept: Equatable, Sendable {
        public let days: Int
        /// 생활비를 정한 날부터 마지막 날까지의 날 수.
        public let total: Int

        /// 지킨 날의 비율로 정한 캐릭터 단계.
        public var shape: WalletShape { WalletShape(left: days, of: total) }
    }

    /// 지난 기간의 첫날부터 쓴 기록이 없거나, 두 기간의 길이가 크게 달라 비교할 수 없으면 `nil`.
    public let comparison: Comparison?
    /// 많이 쓴 순서로 5개까지. 비어 있으면 분석할 것이 없다.
    public let uses: [Use]
    public let rest: Rest?
    public let growth: Growth?
    public let shop: Shop?
    public let kept: Kept?
}

extension Ledger {
    /// 결제나 이체 하나에 실제로 쓴 돈. 환불받은 만큼은 이미 뺐다.
    private typealias Spent = (entry: Entry, amount: Int)

    /// `month`가 든 생활비 기간의 분석. 이번 기간은 오늘까지만 센다.
    public func analysis(ofMonth month: Day, today: Day, plan: BudgetPlan) -> MonthAnalysis {
        let cycle = plan.cycle(on: month)
        let isOver = cycle.end < today
        let lastDay = isOver ? cycle.end : today
        let spent = spent(from: cycle.start, through: lastDay)
        let uses = Self.uses(of: spent)
        // 끝나지 않은 달을 같은 날짜까지 비교할 때는 날짜를 모르는 금액을 뺀다.
        func compared(_ spent: [Spent]) -> [MonthAnalysis.Use] {
            Self.uses(of: isOver ? spent : spent.filter { !$0.entry.transaction.isDayUnknown })
        }
        let comparison = comparison(of: cycle, through: lastDay, plan: plan)
        let rest = uses.dropFirst(5)
        return MonthAnalysis(
            comparison: comparison,
            uses: Array(uses.prefix(5)),
            rest: rest.isEmpty
                ? nil
                : MonthAnalysis.Rest(
                    kinds: rest.count, amount: rest.reduce(0) { $0 + $1.amount }),
            growth: comparison.flatMap {
                Self.growth(
                    of: compared(spent),
                    from: compared(
                        self.spent(
                            from: plan.cycle(on: $0.previousDay).start, through: $0.previousDay)))
            },
            shop: Self.favoriteShop(in: spent),
            kept: isOver && !uses.isEmpty ? kept(in: cycle, plan: plan) : nil)
    }

    private func spent(from start: Day, through day: Day) -> [Spent] {
        var amounts: [Entry.ID: Int] = [:]
        for entry in entries {
            guard let (spentDay, amount) = spending(of: entry),
                spentDay >= start, spentDay <= day
            else { continue }
            if case .refunded(let payment) = entry.state {
                amounts[payment, default: 0] += amount
            } else {
                amounts[entry.id, default: 0] += amount
            }
        }
        return entries.compactMap { entry in
            // 전부 환불받은 결제와 받은 돈은 어디에 쓴 것이 아니다.
            amounts[entry.id].flatMap { $0 > 0 ? (entry, $0) : nil }
        }
    }

    private func comparison(of cycle: Cycle, through day: Day, plan: BudgetPlan)
        -> MonthAnalysis.Comparison?
    {
        let isOver = day == cycle.end
        let previous = plan.cycle(before: cycle)
        // 기간 중간에 앱을 시작했거나 시작일을 바꾼 기간과 비교하면 틀린 말이 된다.
        guard let firstDay, firstDay <= previous.start, plan.firstMonth(on: previous.end) == nil,
            !isOver || abs(cycle.days - previous.days) <= 3
        else { return nil }
        let previousDay =
            isOver
            ? previous.end : min(previous.end, previous.start.adding(days: cycle.start.days(until: day)))
        let now = history(of: cycle)
        let before = history(of: previous)
        return MonthAnalysis.Comparison(
            day: day, previousDay: previousDay,
            spent: isOver ? now.total : now.total(through: day),
            previousSpent: isOver ? before.total : before.total(through: previousDay))
    }

    /// 용도마다 모은 것. 많이 쓴 것이 먼저.
    private static func uses(of spent: [Spent]) -> [MonthAnalysis.Use] {
        let groups = Dictionary(grouping: spent) { useName($0.entry)?.lowercased() }
        return groups.values.map { group in
            // 대소문자만 다르면 가장 최근에 적은 대로 보여준다.
            MonthAnalysis.Use(
                name: group.last.flatMap { useName($0.entry) }, count: group.count,
                amount: group.reduce(0) { $0 + $1.amount })
        }
        .sorted { ($1.amount, $1.count, $0.name ?? "") < ($0.amount, $0.count, $1.name ?? "") }
    }

    private static func useName(_ entry: Entry) -> String? {
        entry.purpose ?? (entry.transaction.kind.isTransfer ? "이체" : nil)
    }

    /// 2번 이상 쓴 용도 중에서 찾는다. 지난달에 없던 용도와 "미정"은 비교할 수 없다.
    private static func growth(of uses: [MonthAnalysis.Use], from previous: [MonthAnalysis.Use])
        -> MonthAnalysis.Growth?
    {
        uses.compactMap { use -> MonthAnalysis.Growth? in
            guard use.count >= 2, let name = use.name,
                let before = previous.first(where: { $0.name?.lowercased() == name.lowercased() }),
                use.amount > before.amount
            else { return nil }
            return MonthAnalysis.Growth(use: use, increase: use.amount - before.amount)
        }
        .max { $0.increase < $1.increase }
    }

    /// 3번 이상 간 가게 중에서 찾는다. 이름을 모르거나 여러 가게가 같이 쓰는 문구면 세지 않는다.
    private static func favoriteShop(in spent: [Spent]) -> MonthAnalysis.Shop? {
        let visits = spent.filter {
            let transaction = $0.entry.transaction
            return transaction.kind == .payment && !transaction.name.isEmpty
                && !sharedNames.contains(transaction.name)
        }
        return Dictionary(grouping: visits) { $0.entry.transaction.name.lowercased() }.values
            .filter { $0.count >= 3 }
            .map { group in
                MonthAnalysis.Shop(
                    name: group.last!.entry.transaction.name, count: group.count,
                    amount: group.reduce(0) { $0 + $1.amount })
            }
            .max { ($0.count, $0.amount, $1.name) < ($1.count, $1.amount, $0.name) }
    }

    /// 목표를 위해 빼 둔 돈은 넣지 않고, 그 기간의 생활비만으로 하루 몫을 정한다.
    /// 그래야 나중에 목표를 고치거나 지워도 지난달의 결과가 바뀌지 않는다.
    private func kept(in cycle: Cycle, plan: BudgetPlan) -> MonthAnalysis.Kept? {
        guard let period = plan.period(on: cycle.end) else { return nil }
        let history = history(of: cycle)
        let counted = history.days.filter { $0 >= period.start }
        var before = 0
        var days = 0
        for day in counted {
            let spent = history.spent(on: day)
            let status = BudgetStatus(
                monthlyBudget: period.amount, spentBeforeToday: before, spentToday: spent,
                today: day, end: cycle.end)
            if status.leftToday >= 0 { days += 1 }
            before += spent
        }
        return MonthAnalysis.Kept(days: days, total: counted.count)
    }
}
