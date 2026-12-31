import Foundation
import Testing

@testable import WalletCore

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!
private let today = Day(2026, 12, 13)!
private let october = Day(2026, 10, 1)!
private let november = Day(2026, 11, 1)!
private let december = Day(2026, 12, 1)!

/// 금액은 모두 지어낸 것이다.
@discardableResult
private func add(
    _ amount: Int, _ purpose: String? = nil, at shop: String = "", on day: Day, hour: Int = 12,
    minute: Int = 0, kind: Transaction.Kind = .payment, in ledger: inout Ledger
) -> UUID {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = japan
    let time = calendar.date(
        from: DateComponents(
            year: day.year, month: day.month, day: day.day, hour: hour, minute: minute))!
    let new = Transaction(
        kind: kind, method: .payPay, amount: amount, name: shop, occurredAt: time,
        timeZone: japan)!
    ledger.record(new)
    if let purpose { try! ledger.setPurpose(purpose, for: new.id) }
    return new.id
}

private func plan(_ amount: Int = 90_000, from start: Day = october) -> BudgetPlan {
    var plan = BudgetPlan()
    plan.setMonthly(amount, today: start)
    return plan
}

@Suite("분석 그림과 같은 숫자")
struct MonthAnalysisDesignTests {
    /// 앱의 예시(App/Sources/SampleMonths.swift)를 그대로 읽고, 13일의 두 건을 더한다.
    private func sample() throws -> Ledger {
        let file = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "App/Sources/SampleMonths.swift")
        let line = /\s*(\d+)-(\d+) (\d+):(\d+) (\d+) (.+) \| (.+)/
        var ledger = Ledger()
        for text in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
            guard let row = try line.wholeMatch(in: text)?.output else { continue }
            add(
                Int(row.5)!, String(row.6), at: String(row.7),
                on: Day(2026, Int(row.1)!, Int(row.2)!)!, hour: Int(row.3)!, minute: Int(row.4)!,
                in: &ledger)
        }
        #expect(ledger.entries.count > 60)
        add(900, "간식", at: "역 앞 편의점", on: today, hour: 8, in: &ledger)
        add(680, "카페", at: "골목 커피", on: today, hour: 10, in: &ledger)
        return ledger
    }

    @Test("이번 달은 지난달 같은 날짜까지와 비교하고, 지킨 날은 아직 보여주지 않는다")
    func thisMonth() throws {
        let analysis = try sample().analysis(ofMonth: today, today: today, plan: plan())
        let comparison = try #require(analysis.comparison)
        #expect(comparison.spent == 34_580)
        #expect(comparison.previousSpent == 38_340)
        #expect(comparison.difference == -3_760)
        #expect(comparison.previousDay == Day(2026, 11, 13)!)
        #expect(
            analysis.uses == [
                .init(name: "장보기", count: 3, amount: 8_340),
                .init(name: "식사", count: 5, amount: 7_660),
                .init(name: "운동화", count: 1, amount: 5_000),
                .init(name: "교통비", count: 1, amount: 3_000),
                .init(name: "생필품", count: 2, amount: 2_770),
            ])
        #expect(analysis.rest == .init(kinds: 4, amount: 7_810))
        #expect(analysis.growth?.use.name == "장보기")
        #expect(analysis.growth?.increase == 3_650)
        #expect(analysis.shop == .init(name: "골목 커피", count: 4, amount: 2_720))
        #expect(analysis.kept == nil)
    }

    @Test("끝난 달은 한 달 전체끼리 비교하고, 하루 몫을 지킨 날을 센다")
    func pastMonth() throws {
        let analysis = try sample().analysis(ofMonth: november, today: today, plan: plan())
        #expect(analysis.comparison?.spent == 77_800)
        #expect(analysis.comparison?.previousSpent == 78_800)
        #expect(
            analysis.uses == [
                .init(name: "식사", count: 15, amount: 31_790),
                .init(name: "장보기", count: 5, amount: 13_600),
                .init(name: "옷", count: 1, amount: 6_900),
                .init(name: "교통비", count: 2, amount: 6_000),
                .init(name: "이발", count: 1, amount: 4_500),
            ])
        #expect(analysis.rest == .init(kinds: 5, amount: 15_010))
        #expect(
            analysis.growth
                == .init(use: .init(name: "책", count: 2, amount: 3_520), increase: 1_760))
        #expect(analysis.shop == .init(name: "골목 커피", count: 6, amount: 4_080))
        #expect(analysis.kept == .init(days: 22, total: 30))
        #expect(analysis.kept?.shape == .normal)
    }

    @Test("목표를 정해도 지난달에 지킨 날은 그대로다")
    func goalDoesNotChangeThePast() throws {
        var plan = plan()
        plan.setGoal(
            Goal(name: "여행", amount: 200_000, start: october, until: Day(2027, 3, 1)!))
        let analysis = try sample().analysis(ofMonth: november, today: today, plan: plan)
        #expect(analysis.kept == .init(days: 22, total: 30))
    }
}

@Suite("분석")
struct MonthAnalysisTests {
    @Test("기록이 없으면 분석할 것도 없다")
    func empty() {
        let analysis = Ledger().analysis(ofMonth: today, today: today, plan: plan())
        #expect(
            analysis
                == MonthAnalysis(
                    comparison: nil, uses: [], rest: nil, growth: nil, shop: nil, kept: nil))
    }

    @Test("지난달 1일부터 쓴 기록이 없으면 비교하지 않는다")
    func noComparison() {
        var ledger = Ledger()
        add(500, "카페", on: Day(2026, 11, 2)!, in: &ledger)
        add(900, "카페", on: Day(2026, 12, 1)!, in: &ledger)
        add(900, "카페", on: Day(2026, 12, 2)!, in: &ledger)
        let analysis = ledger.analysis(ofMonth: today, today: today, plan: plan())
        #expect(analysis.comparison == nil)
        #expect(analysis.growth == nil)

        // 지난 날짜로 적은 기록이 있어도, 달 중간에 시작한 달과는 비교하지 않는다.
        add(500, on: Day(2026, 11, 1)!, in: &ledger)
        #expect(ledger.analysis(ofMonth: today, today: today, plan: plan()).comparison != nil)
        var midMonth = BudgetPlan()
        midMonth.setMonthly(90_000, today: Day(2026, 11, 10)!)
        midMonth.setFirstMonth(60_000, today: Day(2026, 11, 10)!)
        #expect(ledger.analysis(ofMonth: today, today: today, plan: midMonth).comparison == nil)
    }

    @Test("지난달이 더 짧으면 지난달 말일까지와 비교하고, 해가 바뀌어도 비교한다")
    func shorterMonth() throws {
        var ledger = Ledger()
        add(100, on: Day(2027, 1, 1)!, in: &ledger)
        add(300, on: Day(2027, 2, 28)!, in: &ledger)
        add(200, on: Day(2027, 3, 30)!, in: &ledger)
        let lastDays = Day(2027, 3, 30)!
        let march = try #require(
            ledger.analysis(ofMonth: lastDays, today: lastDays, plan: plan()).comparison)
        #expect(march.previousDay == Day(2027, 2, 28)!)
        #expect(march.difference == -100)

        add(700, on: december, in: &ledger)
        let january = try #require(
            ledger.analysis(ofMonth: Day(2027, 1, 1)!, today: lastDays, plan: plan()).comparison)
        #expect(january.previousDay == Day(2026, 12, 31)!)
        #expect(january.difference == -600)
    }

    @Test("환불받은 만큼 빼고, 전부 환불받은 결제는 세지 않는다")
    func refunds() {
        var ledger = Ledger()
        add(5_000, "옷", at: "옷 가게", on: Day(2026, 12, 2)!, in: &ledger)
        let shoes = add(8_000, "신발", at: "신발 가게", on: Day(2026, 12, 3)!, in: &ledger)
        add(5_000, at: "옷 가게", on: Day(2026, 12, 5)!, kind: .refund, in: &ledger)
        let part = add(3_000, at: "신발 가게", on: Day(2026, 12, 6)!, kind: .refund, in: &ledger)
        try! ledger.applyRefund(part, to: shoes)
        let analysis = ledger.analysis(ofMonth: today, today: today, plan: plan())
        #expect(analysis.uses == [.init(name: "신발", count: 1, amount: 5_000)])
    }

    @Test("미정은 따로 보여주고 늘었다고 하지 않으며, 예산에 넣은 이체는 이체로 보여준다")
    func unknownAndTransfers() throws {
        var ledger = Ledger()
        add(100, on: november, in: &ledger)
        add(900, on: Day(2026, 12, 1)!, in: &ledger)
        add(800, on: Day(2026, 12, 2)!, in: &ledger)
        let sent = add(600, at: "친구", on: Day(2026, 12, 3)!, kind: .transferSent, in: &ledger)
        add(9_999, at: "친구", on: Day(2026, 12, 4)!, kind: .transferSent, in: &ledger)
        try ledger.setTransferCounts(true, for: sent)
        let analysis = ledger.analysis(ofMonth: today, today: today, plan: plan())
        #expect(
            analysis.uses == [
                .init(name: nil, count: 2, amount: 1_700),
                .init(name: "이체", count: 1, amount: 600),
            ])
        #expect(analysis.comparison != nil)
        #expect(analysis.growth == nil)
    }

    @Test("한 번만 쓴 용도, 지난달에 없던 용도, 줄어든 용도는 늘었다고 하지 않는다")
    func growthNeedsTwo() {
        var ledger = Ledger()
        for (purpose, amount) in [("책", 100), ("카페", 5_000)] {
            add(amount, purpose, on: november, in: &ledger)
        }
        add(9_000, "책", on: Day(2026, 12, 1)!, in: &ledger)
        for day in 2...3 {
            add(700, "카페", on: Day(2026, 12, day)!, in: &ledger)
            add(800, "영화", on: Day(2026, 12, day)!, in: &ledger)
        }
        #expect(ledger.analysis(ofMonth: today, today: today, plan: plan()).growth == nil)
        add(100, "책", on: Day(2026, 12, 4)!, in: &ledger)
        let growth = ledger.analysis(ofMonth: today, today: today, plan: plan()).growth
        #expect(growth?.use.name == "책")
        #expect(growth?.increase == 9_000)
    }

    @Test("가게는 3번부터 보여주고, 여러 가게가 같이 쓰는 문구는 세지 않는다")
    func shops() {
        var ledger = Ledger()
        for day in 1...5 {
            add(300, at: Ledger.sharedNames.first!, on: Day(2026, 12, day)!, in: &ledger)
            add(200, on: Day(2026, 12, day)!, in: &ledger)
        }
        for day in 1...2 { add(500, at: "Cafe", on: Day(2026, 12, day)!, in: &ledger) }
        #expect(ledger.analysis(ofMonth: today, today: today, plan: plan()).shop == nil)
        add(500, at: "CAFE", on: Day(2026, 12, 3)!, in: &ledger)
        #expect(
            ledger.analysis(ofMonth: today, today: today, plan: plan()).shop
                == .init(name: "CAFE", count: 3, amount: 1_500))
    }

    @Test("달 중간에 시작한 달은 시작한 날부터 센다")
    func keptFromStart() {
        var ledger = Ledger()
        add(50_000, on: Day(2026, 11, 3)!, in: &ledger)
        add(1_000, on: Day(2026, 11, 21)!, in: &ledger)
        add(1_200, on: Day(2026, 11, 22)!, in: &ledger)
        var plan = BudgetPlan()
        plan.setMonthly(90_000, today: Day(2026, 11, 21)!)
        plan.setFirstMonth(10_000, today: Day(2026, 11, 21)!)
        // 21일은 하루 몫 1,000엔을 딱 맞게 썼고, 22일은 1,000엔을 넘었다.
        #expect(
            ledger.analysis(ofMonth: november, today: today, plan: plan).kept
                == .init(days: 9, total: 10))
        // 생활비가 없던 달에는 하루 몫도 없다.
        #expect(
            ledger.analysis(ofMonth: november, today: today, plan: BudgetPlan()).kept == nil)
    }

    @Test("지킨 날의 비율은 캐릭터와 같은 기준을 쓴다")
    func shapes() {
        let shapes = [31, 24, 23, 16, 15, 8, 7, 1, 0].map {
            MonthAnalysis.Kept(days: $0, total: 31).shape.stage
        }
        #expect(shapes == [1, 1, 2, 2, 3, 3, 4, 4, 5])
    }
}
