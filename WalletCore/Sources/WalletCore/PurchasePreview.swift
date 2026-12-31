/// 지르기 전 미리보기의 결과. 규칙은 SPEC.md 3번.
///
/// 실제 결제와 같은 `BudgetStatus`로 계산하므로, 그 금액을 진짜로 기록한 결과와 항상 같다.
public struct PurchasePreview: Equatable, Sendable {
    /// 샀을 때의 오늘 상태. 남는 돈, 초과한 돈, 캐릭터 단계를 여기서 읽는다.
    public let afterBuying: BudgetStatus
    /// 샀을 때 이번 달 예산을 넘는 금액. 넘지 않으면 0.
    public let overMonthlyBudget: Int
    /// 오늘 더 쓰지 않았을 때 내일의 오늘 몫. 기간의 마지막 날이면 내일이 새 기간이라 `nil`.
    public let tomorrowShare: Int?

    init(
        price: Int, monthlyBudget: Int, spentBeforeToday: Int, spentToday: Int, today: Day,
        end: Day? = nil, reserve: Int = 0
    ) {
        let spentTodayAfter = spentToday + price
        afterBuying = BudgetStatus(
            monthlyBudget: monthlyBudget, spentBeforeToday: spentBeforeToday,
            spentToday: spentTodayAfter, today: today, end: end, reserve: reserve)
        overMonthlyBudget = max(0, -afterBuying.leftThisMonth)
        let spentThisMonth = afterBuying.spentThisMonth
        let end = end ?? today.lastOfMonth
        tomorrowShare =
            today < end
            ? BudgetStatus(
                monthlyBudget: monthlyBudget, spentBeforeToday: spentThisMonth, spentToday: 0,
                today: today.adding(days: 1), end: end, reserve: reserve
            ).todayShare : nil
    }
}
