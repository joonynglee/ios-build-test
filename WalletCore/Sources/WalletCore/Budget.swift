/// 오늘 기준의 예산 상태. 금액은 모두 가계부 통화.
public struct BudgetStatus: Equatable, Sendable {
    /// 오늘 아침에 정해진 하루 몫. 0 이상.
    public let todayShare: Int
    public let spentToday: Int
    public let monthlyBudget: Int
    /// 이번 생활비 기간의 첫날부터 오늘까지 쓴 돈.
    public let spentThisMonth: Int

    /// 오늘 쓸 수 있는 돈. 음수면 그만큼 초과한 것.
    public var leftToday: Int { todayShare - spentToday }

    public var overspentToday: Int { max(0, -leftToday) }

    /// 이번 달 남은 예산. 음수면 그만큼 넘긴 것.
    public var leftThisMonth: Int { monthlyBudget - spentThisMonth }

    public var walletShape: WalletShape { WalletShape(left: leftToday, of: todayShare) }

    /// - Parameters:
    ///   - spentBeforeToday: 이번 기간의 첫날부터 어제까지 쓴 돈.
    ///   - end: 이번 기간의 마지막 날. 없으면 말일.
    ///   - reserve: 목표를 위해 이번 달에 모을 돈. 오늘 몫에서만 미리 빼고, 이번 달 남은 예산에서는 빼지 않는다.
    public init(
        monthlyBudget: Int, spentBeforeToday: Int, spentToday: Int, today: Day, end: Day? = nil,
        reserve: Int = 0
    ) {
        // 나머지는 버린다. 쓰지 않은 돈이므로 다음 날 계산에 저절로 다시 들어간다.
        let daysLeft = today.days(until: end ?? today.lastOfMonth) + 1
        todayShare = max(0, monthlyBudget - reserve - spentBeforeToday) / daysLeft
        self.spentToday = spentToday
        self.monthlyBudget = monthlyBudget
        spentThisMonth = spentBeforeToday + spentToday
    }
}

/// 캐릭터의 단계. 1단계(`plump`)부터 5단계(`skinny`)까지 순서대로. 모습은 캐릭터마다 다르다.
public enum WalletShape: String, CaseIterable, Codable, Sendable {
    case plump, normal, slim, thin, skinny

    /// `whole` 중 `left`가 남은 비율로 정한 단계. 기준은 SPEC.md 7번의 표.
    public init(left: Int, of whole: Int) {
        let percent = left * 100
        switch percent {
        case _ where whole <= 0 || left <= 0: self = .skinny
        case _ where percent > whole * 75: self = .plump
        case _ where percent > whole * 50: self = .normal
        case _ where percent > whole * 25: self = .slim
        default: self = .thin
        }
    }

    /// 1~5단계.
    public var stage: Int { Self.allCases.firstIndex(of: self)! + 1 }
}
