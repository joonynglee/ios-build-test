import Foundation
import Testing

@testable import WalletCore

private let sunday = Day(2026, 12, 13)!

@Suite("환율 물어보기")
struct RateQueryTests {
    private let query = RateQuery.queries(for: [
        RateRequest(from: .won, to: .yen, day: sunday)
    ])[0]

    @Test("주소에는 통화와 날짜만 있고, 그날이 없을 때를 위해 7일 앞부터 묻는다")
    func address() {
        #expect(
            query.address
                == "https://api.frankfurter.dev/v2/rates.csv?base=KRW&quotes=JPY&from=2026-12-06&to=2026-12-13"
        )
        let newYear = RateQuery(from: .dollar, to: .yen, days: [Day(2027, 1, 3)!])
        #expect(newYear.address.hasSuffix("&from=2026-12-27&to=2027-01-03"))
    }

    @Test("통화가 같은 날짜들은 한 번에 묻는다")
    func grouping() {
        let queries = RateQuery.queries(for: [
            RateRequest(from: .won, to: .yen, day: sunday),
            RateRequest(from: .won, to: .yen, day: Day(2026, 11, 30)!),
            RateRequest(from: .dollar, to: .yen, day: sunday),
        ])
        #expect(queries.count == 2)
        #expect(queries[0].days == [Day(2026, 11, 30)!, sunday])
        #expect(queries[1].from == .dollar)
        #expect(RateQuery.queries(for: []).isEmpty)
    }

    /// 숫자는 지어낸 것이다. 줄의 모양은 2026-12-30에 받은 답과 같다.
    @Test("그날의 환율을 소수까지 그대로 읽는다")
    func reading() throws {
        let answer = """
            date,base,quote,rate
            2026-12-12,KRW,JPY,0.12116
            2026-12-13,KRW,JPY,0.12205

            """
        let found = try query.rates(from: answer)
        #expect(found.count == 1)
        #expect(found[0].day == sunday)
        #expect(found[0].rate.value == Decimal(string: "0.12205"))
        #expect(found[0].rate.day == sunday)
    }

    @Test("그날 것이 없으면 그 전의 가장 가까운 날 것을 쓴다")
    func earlierDay() throws {
        let answer = "date,base,quote,rate\r\n2026-12-10,KRW,JPY,0.121\r\n2026-12-11,KRW,JPY,0.122\r\n"
        let found = try query.rates(from: answer)
        #expect(found[0].day == sunday)
        #expect(found[0].rate.day == Day(2026, 12, 11))
        #expect(found[0].rate.convert(50_000) == 6_100)
    }

    @Test("그날까지의 환율이 하나도 없으면 비워 둔다")
    func nothing() throws {
        #expect(try query.rates(from: "date,base,quote,rate\n").isEmpty)
        #expect(
            try query.rates(from: "date,base,quote,rate\n2026-12-14,KRW,JPY,0.1\n").isEmpty)
    }

    @Test(
        "모르는 모양의 답은 쓰지 않는다",
        arguments: [
            "", "<html>", "date,base,quote,rate\n2026-12-13,USD,JPY,162.7",
            "date,base,quote,rate\n2026-12-13,KRW,JPY,", "date,base,quote,rate\n2026-12-13,KRW,JPY,0",
            "date,base,quote,rate\n2026-12-13,KRW,JPY,0.12x",
            "date,base,quote,rate\n2026-12-13,KRW,JPY,0.12.5",
            "date,base,quote,rate\n2026-02-30,KRW,JPY,0.12",
        ])
    func unreadable(_ answer: String) {
        #expect(throws: RateQuery.Failure.self) { try query.rates(from: answer) }
    }
}

@Suite("가계부 통화를 바꾸기 전에 받을 환율")
struct RatesToChangeTests {
    private let japan = TimeZone(secondsFromGMT: 9 * 3600)!
    /// 2026-12-13 12:00 (일본).
    private let noon = Date(timeIntervalSince1970: 1_797_130_800)

    private func rate(_ from: Currency, _ to: Currency, _ value: String) -> ExchangeRate {
        ExchangeRate(from: from, to: to, value: Decimal(string: value)!, day: sunday)!
    }

    @Test("필요하다고 한 환율만 받으면 기록과 생활비를 모두 그날의 환율로 바꿀 수 있다")
    func enough() throws {
        var rates = ExchangeRates()
        rates.add(rate(.won, .yen, "0.122"), for: sunday)
        var ledger = Ledger()
        for (amount, currency) in [(900, Currency.yen), (15_000, .won), (500, .dollar)] {
            ledger.record(
                Transaction(
                    kind: .payment, method: .cash, amount: amount, currency: currency, name: "",
                    occurredAt: noon, timeZone: japan)!, rates: rates)
        }
        var plan = BudgetPlan()
        plan.setMonthly(80_000, today: Day(2026, 11, 1)!)
        plan.setMonthly(90_000, today: sunday)

        let needed = ledger.ratesNeeded(toChangeTo: .won)
            .union(plan.ratesNeeded(toChangeTo: .won, today: sunday))
        #expect(
            needed == [
                RateRequest(from: .yen, to: .won, day: sunday),
                RateRequest(from: .dollar, to: .won, day: sunday),
                RateRequest(from: .yen, to: .won, day: Day(2026, 11, 30)!),
            ])
        #expect(rates.missing(needed) == needed)
        for request in needed {
            rates.add(
                rate(request.from, .won, request.from == .yen ? "8.2" : "1330"), for: request.day)
        }
        #expect(rates.missing(needed).isEmpty)

        ledger.changeCurrency(to: .won, rates: rates)
        try plan.changeCurrency(to: .won, today: sunday, rates: rates)
        #expect(ledger.ratesNeeded.isEmpty)
        #expect(ledger.entries.map(\.booked) == [7_380, 15_000, 6_650])
        #expect(plan.monthlyAmount(on: sunday) == 738_000)
        #expect(plan.monthlyAmount(on: Day(2026, 11, 20)!) == 656_000)
        #expect(ledger.ratesNeeded(toChangeTo: .won).isEmpty)
        #expect(plan.ratesNeeded(toChangeTo: .won, today: sunday).isEmpty)
    }

    @Test("실제 금액으로 고친 기록은, 적은 통화가 가계부 통화와 같아져도 다시 고칠 수 있다")
    func actualAfterChange() throws {
        var rates = ExchangeRates()
        rates.add(rate(.won, .yen, "0.122"), for: sunday)
        rates.add(rate(.yen, .won, "8.2"), for: sunday)
        var ledger = Ledger()
        let payment = Transaction(
            kind: .payment, method: .cash, amount: 50_000, currency: .won, name: "",
            occurredAt: noon, timeZone: japan)!
        ledger.record(payment, rates: rates)
        try ledger.setActualAmount(6_250, for: payment.id)
        ledger.changeCurrency(to: .won, rates: rates)
        #expect(ledger.spent(on: sunday) == 51_250)

        #expect(ledger.canSetActualAmount(for: ledger.entries[0]))
        try ledger.setActualAmount(50_300, for: payment.id)
        #expect(ledger.spent(on: sunday) == 50_300)
    }
}

@Suite("금액을 나눠 보기")
struct MoneyPartsTests {
    @Test("소수점 아래가 0이면 보여주지 않는다")
    func parts() {
        #expect(Money(1_250, .dollar).whole == 12)
        #expect(Money(1_250, .dollar).fraction == "50")
        #expect(Money(1_205, .yuan).fraction == "05")
        #expect(Money(1_200, .dollar).fraction == nil)
        #expect(Money(5, .dollar).whole == 0)
        #expect(Money(1_250, .won).whole == 1_250)
        #expect(Money(1_250, .won).fraction == nil)
    }
}
