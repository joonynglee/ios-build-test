import Foundation
import Testing

@testable import WalletCore

@Suite("많이 쓴 날")
struct HeavyDaysTests {
    private func history(_ daily: [Int]) -> MonthHistory {
        MonthHistory(
            start: Day(2026, 11, 1)!, daily: daily + Array(repeating: 0, count: 30 - daily.count))
    }

    private func heavy(_ daily: [Int], through last: Int) -> [Int] {
        let start = Day(2026, 11, 1)!
        return history(daily).heavyDays(through: start.adding(days: last - 1)).map(\.day).sorted()
    }

    /// 광고 영상 16번의 11월과 같은 금액. 합계 77,800엔이라 하루 평균은 2,593엔, 기준은 3,890엔이다.
    private let november = [
        2_600, 1_300, 3_900, 1_280, 2_100, 5_600, 3_200, 1_760, 0, 3_100, 1_480, 8_400, 3_620,
        1_900, 2_400, 680, 1_700, 3_600, 900, 5_200, 2_300, 2_600, 1_400, 0, 2_100, 1_880, 6_800,
        2_200, 1_300, 2_500,
    ]

    @Test("하루 평균보다 1.5배 이상 쓴 날만 고른다")
    func november30() {
        #expect(november.reduce(0, +) == 77_800)
        #expect(heavy(november, through: 30) == [3, 6, 12, 20, 27])
    }

    @Test("이번 달은 오늘까지만 평균을 낸다")
    func untilToday() {
        // 사흘 평균은 1,000엔. 30일로 나누면 셋 다 많이 쓴 날이 되어 버린다.
        #expect(heavy([500, 1_000, 1_500], through: 3) == [3])
    }

    @Test("딱 1.5배면 고르고, 1엔 모자라면 고르지 않는다")
    func border() {
        #expect(heavy([1_500, 750, 750], through: 3) == [1])
        #expect(heavy([1_499, 751, 750], through: 3) == [])
    }

    @Test("쓴 날이 사흘이 안 되거나, 매일 똑같이 쓰면 없다")
    func none() {
        #expect(heavy([], through: 30) == [])
        #expect(heavy([0, 5_000, 100], through: 30) == [])
        #expect(heavy([900, 900, 900], through: 3) == [])
        #expect(heavy([900, 900, 5_000], through: 0) == [])
    }

    @Test("환불이 더 많아 0보다 작은 날이 있어도 된다")
    func refunds() {
        #expect(heavy([-500, 1_000, 1_000, 4_000], through: 4) == [4])
        #expect(heavy([-9_000, 1_000, 1_000, 4_000], through: 4) == [])
    }
}
