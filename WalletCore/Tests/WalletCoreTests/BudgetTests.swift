import Foundation
import Testing

@testable import WalletCore

@Suite("날짜")
struct DayTests {
    @Test("남은 날은 오늘을 포함한다")
    func daysLeft() {
        #expect(Day(2026, 6, 1)!.daysLeftInMonth == 30)
        #expect(Day(2026, 6, 30)!.daysLeftInMonth == 1)
        #expect(Day(2026, 12, 1)!.daysLeftInMonth == 31)
    }

    @Test("윤년 2월을 구분한다")
    func leapYears() {
        #expect(Day(2027, 2, 1)!.daysLeftInMonth == 28)
        #expect(Day(2028, 2, 1)!.daysLeftInMonth == 29)
        #expect(Day(2100, 2, 1)!.daysLeftInMonth == 28)
        #expect(Day(2000, 2, 1)!.daysLeftInMonth == 29)
    }

    @Test("없는 날짜는 만들 수 없다")
    func invalidDays() {
        #expect(Day(2027, 2, 29) == nil)
        #expect(Day(2026, 13, 1) == nil)
        #expect(Day(2026, 1, 0) == nil)
    }

    @Test("어제는 달과 해를 넘어간다")
    func yesterday() {
        #expect(Day(2026, 12, 13)!.yesterday == Day(2026, 12, 12))
        #expect(Day(2028, 3, 1)!.yesterday == Day(2028, 2, 29))
        #expect(Day(2027, 1, 1)!.yesterday == Day(2026, 12, 31))
    }

    @Test("일본 시간으로 자정을 넘기면 날짜가 바뀐다")
    func midnightInJapan() {
        let japan = TimeZone(secondsFromGMT: 9 * 3600)!
        // 1_767_193_200 = 2026-01-01 00:00:00 (일본)
        let midnight = Date(timeIntervalSince1970: 1_767_193_200)
        #expect(Day(midnight, in: japan) == Day(2026, 1, 1))
        #expect(Day(midnight.addingTimeInterval(-1), in: japan) == Day(2025, 12, 31))
    }
}

@Suite("오늘 쓸 수 있는 돈")
struct BudgetTests {
    private func status(
        budget: Int = 60_000, before: Int = 0, today spent: Int = 0, on day: Day = Day(2026, 6, 1)!
    ) -> BudgetStatus {
        BudgetStatus(
            monthlyBudget: budget, spentBeforeToday: before, spentToday: spent, today: day)
    }

    @Test("예산 60,000엔, 30일이면 하루 2,000엔")
    func evenSplit() {
        #expect(status().todayShare == 2_000)
        #expect(status(today: 500).leftToday == 1_500)
    }

    @Test("아낀 돈은 남은 날에 나뉜다")
    func savingsAreSpread() {
        // (60,000 - 500) ÷ 29 = 2,051.7…
        #expect(status(before: 500, on: Day(2026, 6, 2)!).todayShare == 2_051)
    }

    @Test("많이 쓰면 다음 날 몫이 줄어든다")
    func overspendingIsSpread() {
        // (60,000 - 7,800) ÷ 29 = 1,800
        #expect(status(before: 7_800, on: Day(2026, 6, 2)!).todayShare == 1_800)
    }

    @Test("오늘 몫보다 더 쓰면 초과 금액이 나온다")
    func overToday() {
        let s = status(today: 2_320)
        #expect(s.leftToday == -320)
        #expect(s.overspentToday == 320)
        #expect(status(today: 500).overspentToday == 0)
    }

    @Test("월 예산을 넘기면 하루 몫은 0엔")
    func overMonth() {
        let s = status(before: 61_000, today: 300, on: Day(2026, 6, 20)!)
        #expect(s.todayShare == 0)
        #expect(s.overspentToday == 300)
    }

    @Test("이번 달 쓴 돈에는 오늘 쓴 돈도 들어간다")
    func month() {
        let s = status(before: 33_000, today: 1_580)
        #expect(s.monthlyBudget == 60_000)
        #expect(s.spentThisMonth == 34_580)
        #expect(s.leftThisMonth == 25_420)
        #expect(status(before: 60_000, today: 300).leftThisMonth == -300)
    }

    @Test("말일에는 남은 돈이 전부 오늘 몫")
    func lastDay() {
        #expect(status(before: 58_999, on: Day(2026, 6, 30)!).todayShare == 1_001)
    }

    @Test("매일 몫만큼 쓰면 버린 1엔 미만도 사라지지 않고 말일에 정확히 0엔")
    func nothingIsLostToRounding() {
        var spent = 0
        for d in 1...31 {
            spent += status(budget: 50_000, before: spent, on: Day(2026, 7, d)!).todayShare
        }
        #expect(spent == 50_000)
    }

    @Test(
        "쓸수록 야윈다",
        arguments: [
            (0, WalletShape.plump), (499, .plump), (500, .normal), (999, .normal),
            (1_000, .slim), (1_499, .slim), (1_500, .thin), (1_999, .thin),
            (2_000, .skinny), (5_000, .skinny),
        ])
    func shape(spent: Int, expected: WalletShape) {
        #expect(status(today: spent).walletShape == expected)
    }

    @Test("하루 몫이 0엔이면 홀쭉")
    func shapeWithoutShare() {
        #expect(status(before: 60_000, on: Day(2026, 6, 20)!).walletShape == .skinny)
    }
}
