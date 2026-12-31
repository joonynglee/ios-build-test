import Foundation
import Testing

@testable import WalletCore

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!
/// 2026-12-13 12:00 (일본). 일요일.
private let noon = Date(timeIntervalSince1970: 1_797_130_800)
private let today = Day(2026, 12, 13)!
private let yesterday = Day(2026, 12, 12)!

/// 환율은 모두 지어낸 것이다. 소수가 달라지지 않게 글자에서 만든다.
private func rate(_ from: Currency, _ to: Currency, _ value: String, on day: Day = today)
    -> ExchangeRate
{
    ExchangeRate(from: from, to: to, value: Decimal(string: value)!, day: day)!
}

private func rates(_ list: ExchangeRate...) -> ExchangeRates {
    var rates = ExchangeRates()
    for rate in list { rates.add(rate, for: rate.day) }
    return rates
}

/// 1원 = 0.122엔, 1달러 = 162.7엔.
private let toYen = rates(rate(.won, .yen, "0.122"), rate(.dollar, .yen, "162.7"))

private func make(
    _ amount: Int, _ currency: Currency, _ name: String = "", kind: Transaction.Kind = .payment,
    hours: Double = 0
) -> Transaction {
    Transaction(
        kind: kind, method: .cash, amount: amount, currency: currency, name: name,
        occurredAt: noon + hours * 3_600, timeZone: japan)!
}

@Suite("SPEC 10번의 꼭 넣을 테스트")
struct CurrencyTableTests {
    @Test("1원이 0.122엔일 때 50,000원을 적으면 6,100엔이 예산에서 빠진다")
    func won() throws {
        var ledger = Ledger()
        let result = try ledger.enterPayment(
            amount: 50_000, method: .other, purpose: "책", occurredAt: noon, timeZone: japan,
            currency: .won, rates: toYen)
        #expect(result == .saved)

        let status = ledger.budgetStatus(monthlyBudget: 90_000, today: today)
        #expect(status.spentToday == 6_100)
        #expect(status.leftThisMonth == 83_900)
        #expect(ledger.history(ofMonth: today).total == 6_100)
    }

    @Test("1달러가 162.7엔일 때 12.50달러를 적으면 2,034엔이고, 환율이 바뀌어도 그대로다")
    func dollar() {
        var ledger = Ledger()
        ledger.record(make(1_250, .dollar), rates: toYen)
        #expect(ledger.spent(on: today) == 2_034)

        let changed = rates(rate(.dollar, .yen, "200"), rate(.dollar, .yen, "210", on: yesterday))
        ledger.settle(with: changed)
        #expect(ledger.spent(on: today) == 2_034)
        #expect(ledger.ratesNeeded.isEmpty)
    }

    @Test("50,000원 기록을 실제 금액 6,250엔으로 고치면 6,250엔이 빠지고, 적은 금액은 그대로다")
    func actualAmount() throws {
        var ledger = Ledger()
        let payment = make(50_000, .won)
        ledger.record(payment, rates: toYen)
        try ledger.setActualAmount(6_250, for: payment.id)

        #expect(ledger.spent(on: today) == 6_250)
        #expect(ledger.entries[0].transaction.money == Money(50_000, .won))
        ledger.settle(with: rates(rate(.won, .yen, "0.2")))
        #expect(ledger.spent(on: today) == 6_250)
    }

    @Test("가계부를 원으로 바꾸면 50,000원으로 적은 기록은 정확히 50,000원이다")
    func changeCurrency() {
        var ledger = Ledger()
        ledger.record(make(50_000, .won), rates: toYen)
        ledger.changeCurrency(to: .won, rates: rates(rate(.yen, .won, "8.2")))
        #expect(ledger.currency == .won)
        #expect(ledger.spent(on: today) == 50_000)
    }

    @Test("미리보기에 12.50달러를 넣은 결과는 진짜로 기록한 결과와 같다")
    func preview() throws {
        var ledger = Ledger()
        ledger.record(make(900, .yen))
        let before = ledger
        let preview = try #require(
            ledger.preview(
                price: Money(1_250, .dollar), monthlyBudget: 90_000, today: today, rates: toYen))
        #expect(ledger == before)

        ledger.record(make(1_250, .dollar), rates: toYen)
        #expect(preview.afterBuying == ledger.budgetStatus(monthlyBudget: 90_000, today: today))
        #expect(preview.afterBuying.spentToday == 2_934)
        #expect(
            before.preview(
                price: Money(1_250, .dollar), monthlyBudget: 90_000, today: today,
                rates: ExchangeRates()) == nil)
        let nothing = before.preview(
            price: Money(0, .dollar), monthlyBudget: 90_000, today: today, rates: ExchangeRates())
        #expect(nothing?.afterBuying == before.budgetStatus(monthlyBudget: 90_000, today: today))
    }
}

@Suite("환율")
struct ExchangeRateTests {
    @Test("가장 작은 단위에서 반올림하고, 0이 되면 1로 한다")
    func rounding() {
        #expect(rate(.dollar, .yen, "162.7").convert(1_250) == 2_034)  // 2,033.75
        #expect(rate(.yen, .won, "8.5").convert(1) == 9)
        #expect(rate(.yen, .won, "8.49").convert(1) == 8)
        #expect(rate(.yen, .dollar, "0.0061").convert(1_500) == 915)  // 9.15달러
        #expect(rate(.won, .dollar, "0.0007").convert(1) == 1)
        #expect(rate(.dollar, .yuan, "7.1").convert(100) == 710)
        #expect(rate(.won, .yen, "0.122").convert(0) == 0)
        #expect(rate(.dollar, .won, "1399.123456789").convert(999_999_999) == 13_991_234_554)
    }

    @Test("0 이하의 환율과 같은 통화끼리의 환율은 만들 수 없다")
    func invalid() {
        #expect(ExchangeRate(from: .won, to: .yen, value: 0, day: today) == nil)
        #expect(ExchangeRate(from: .yen, to: .yen, value: 1, day: today) == nil)
    }

    @Test("쉬는 날에 받은 답은 그날의 환율로 보고, 며칠 환율인지 남긴다")
    func holiday() throws {
        var known = ExchangeRates()
        let friday = Day(2026, 12, 11)!
        known.add(rate(.dollar, .yen, "162.7", on: friday), for: today)
        known.add(rate(.dollar, .yen, "999", on: today), for: today)

        let found = try #require(known.rate(from: .dollar, to: .yen, on: today))
        #expect(found.isFinal)
        #expect(found.rate.day == friday)
        #expect(found.rate.value == Decimal(string: "162.7"))
        #expect(known.rate(from: .yen, to: .dollar, on: today) == nil)
    }

    @Test("저장했다가 읽어도 소수가 그대로다")
    func saved() throws {
        let list = rates(rate(.won, .yen, "0.122"), rate(.yuan, .yen, "24.123456789012345"))
        let data = try JSONEncoder().encode(list)
        #expect(try JSONDecoder().decode(ExchangeRates.self, from: data) == list)
    }
}

@Suite("다른 통화로 적은 기록")
struct ForeignEntryTests {
    @Test("환율이 하나도 없으면 기록은 남기고, 환율을 받은 뒤에 예산에 넣는다")
    func waiting() throws {
        var ledger = Ledger()
        ledger.record(make(1_250, .dollar))
        #expect(ledger.entries[0].booking == .waitingForRate)
        #expect(ledger.bookedAmount(of: ledger.entries[0]) == nil)
        #expect(ledger.spent(on: today) == 0)
        #expect(ledger.ratesNeeded == [RateRequest(from: .dollar, to: .yen, day: today)])

        ledger.settle(with: toYen)
        #expect(ledger.spent(on: today) == 2_034)
        #expect(ledger.ratesNeeded.isEmpty)
    }

    @Test("그날의 환율을 못 받았으면 가장 최근 환율로 먼저 넣고, 받으면 한 번만 고친다")
    func provisional() {
        var known = rates(
            rate(.dollar, .yen, "150", on: Day(2026, 12, 1)!),
            rate(.dollar, .yen, "160", on: Day(2026, 12, 10)!))
        var ledger = Ledger()
        ledger.record(make(1_250, .dollar), rates: known)
        #expect(ledger.spent(on: today) == 2_000)
        #expect(ledger.ratesNeeded.count == 1)

        // 다른 날의 환율만 새로 받았으면 고치지 않는다.
        known.add(rate(.dollar, .yen, "170", on: yesterday), for: yesterday)
        ledger.settle(with: known)
        #expect(ledger.spent(on: today) == 2_000)

        known.add(rate(.dollar, .yen, "162.7"), for: today)
        ledger.settle(with: known)
        #expect(ledger.spent(on: today) == 2_034)
        ledger.settle(with: rates(rate(.dollar, .yen, "200")))
        #expect(ledger.spent(on: today) == 2_034)
    }

    @Test("지난 날짜로 적으면 그 날짜의 환율을 쓴다")
    func pastDate() {
        let known = rates(
            rate(.dollar, .yen, "162.7"), rate(.dollar, .yen, "160", on: yesterday))
        var ledger = Ledger()
        ledger.record(make(1_250, .dollar, hours: -24), rates: known)
        #expect(ledger.spent(on: yesterday) == 2_000)
        #expect(ledger.spent(on: today) == 0)
    }

    @Test("PayPay는 엔으로만 적을 수 있다")
    func payPay() {
        var ledger = Ledger()
        #expect(throws: Ledger.Failure.notAllowed) {
            try ledger.enterPayment(
                amount: 100, method: .payPay, purpose: "", occurredAt: noon, timeZone: japan,
                currency: .won, rates: toYen)
        }
        #expect(ledger.entries.isEmpty)
    }

    @Test("중복은 적은 금액과 통화로 비교한다")
    func duplicate() {
        var ledger = Ledger()
        let first = make(1_250, .dollar, "가게")
        ledger.record(first, rates: toYen)
        #expect(ledger.record(make(1_250, .yen, "가게"), rates: toYen) == .saved(.recorded))
        #expect(ledger.record(make(2_034, .yen, "가게"), rates: toYen) == .saved(.recorded))
        #expect(
            ledger.record(make(1_250, .dollar, "가게"), rates: toYen)
                == .saved(.askingDuplicate(of: first.id)))
    }

    @Test("용도만 고치면 반영한 금액은 그대로고, 금액이나 날짜를 고치면 다시 바꾼다")
    func edit() throws {
        var ledger = Ledger()
        let payment = make(50_000, .won)
        ledger.record(payment, rates: toYen)
        let changed = rates(rate(.won, .yen, "0.2"), rate(.won, .yen, "0.1", on: yesterday))
        func edited(_ amount: Int, at date: Date? = nil) throws -> Ledger {
            var copy = ledger
            try copy.editPayment(
                payment.id, amount: amount, method: .cash, purpose: "책", occurredAt: date,
                timeZone: japan, rates: changed)
            return copy
        }
        #expect(try edited(50_000).spent(on: today) == 6_100)
        #expect(try edited(60_000).spent(on: today) == 12_000)
        #expect(try edited(50_000, at: noon - 86_400).spent(on: yesterday) == 5_000)

        // 실제로 빠져나간 돈은 날짜를 고쳐도 남고, 적은 금액을 고치면 지운다.
        try ledger.setActualAmount(6_250, for: payment.id)
        #expect(try edited(50_000, at: noon - 86_400).spent(on: yesterday) == 6_250)
        #expect(try edited(60_000).spent(on: today) == 12_000)
    }

    @Test("실제 금액은 다른 통화로 적은 결제에만 적을 수 있다")
    func actualOnlyForForeign() {
        var ledger = Ledger()
        let yen = make(1_000, .yen)
        let won = make(1_000, .won)
        ledger.record(yen, rates: toYen)
        ledger.record(won, rates: toYen)
        #expect(throws: Ledger.Failure.notAllowed) { try ledger.setActualAmount(900, for: yen.id) }
        #expect(throws: Ledger.Failure.notAllowed) { try ledger.setActualAmount(0, for: won.id) }
    }
}

@Suite("다른 통화의 환불")
struct ForeignRefundTests {
    @Test("환불은 결제에 쓴 환율로 바꾸고, 나눠 받아도 합계가 결제와 똑같다")
    func parts() throws {
        var ledger = Ledger()
        let payment = make(1_250, .dollar, "가게")
        ledger.record(payment, rates: toYen)
        // 환불받을 때의 환율은 다르다.
        let later = rates(rate(.dollar, .yen, "200"))
        for (hour, amount) in [417, 417, 416].enumerated() {
            let refund = make(amount, .dollar, "가게", kind: .refund, hours: Double(hour + 1))
            ledger.record(refund, rates: later)
            if case .askingRefundedPayment = ledger.entries.last!.state {
                try ledger.applyRefund(refund.id, to: payment.id)
            }
            if hour == 0 { #expect(ledger.spent(on: today) == 2_034 - 678) }  // 4.17달러
        }
        #expect(ledger.spent(on: today) == 0)
        #expect(ledger.ratesNeeded.isEmpty)
    }

    @Test("통화가 다르면 금액이 같아도 연결하지 않는다")
    func otherCurrency() {
        var ledger = Ledger()
        ledger.record(make(1_250, .dollar, "가게"), rates: toYen)
        let refund = make(1_250, .yen, "가게", kind: .refund, hours: 1)
        #expect(ledger.record(refund, rates: toYen) == .saved(.askingRefundedPayment))
        #expect(ledger.refundCandidates(for: refund.id).isEmpty)
    }

    @Test("실제 금액으로 고친 결제는 비율대로 돌려받는다")
    func actual() throws {
        var ledger = Ledger()
        let payment = make(50_000, .won, "가게")
        let refund = make(25_000, .won, "가게", kind: .refund, hours: 1)
        ledger.record(payment, rates: toYen)
        try ledger.setActualAmount(6_250, for: payment.id)
        ledger.record(refund, rates: toYen)
        try ledger.applyRefund(refund.id, to: payment.id)
        #expect(ledger.spent(on: today) == 3_125)
    }
}

@Suite("가계부 통화 바꾸기")
struct ChangeCurrencyTests {
    @Test("기록마다 그날의 환율로 다시 계산하고, 되돌리면 처음과 같다")
    func ledger() throws {
        var ledger = Ledger()
        let corrected = make(50_000, .won, "나")
        ledger.record(make(1_000, .yen, "가", hours: -24), rates: toYen)
        ledger.record(corrected, rates: toYen)
        ledger.record(make(1_250, .dollar, "다"), rates: toYen)
        try ledger.setActualAmount(6_250, for: corrected.id)
        let before = ledger

        ledger.changeCurrency(
            to: .won,
            rates: rates(
                rate(.yen, .won, "8", on: yesterday), rate(.yen, .won, "8.2"),
                rate(.dollar, .won, "1400")))
        #expect(ledger.spent(on: yesterday) == 8_000)
        // 고친 6,250엔에서 계산한 51,250원과 12.50달러의 17,500원.
        #expect(ledger.spent(on: today) == 51_250 + 17_500)

        ledger.changeCurrency(to: .yen, rates: toYen)
        #expect(ledger == before)
    }

    @Test("지난달 생활비는 그 달 말일의 환율로, 이번 달은 오늘의 환율로 바꾼다")
    func plan() throws {
        var plan = BudgetPlan()
        plan.setMonthly(90_000, today: Day(2026, 11, 5)!)
        plan.setFirstMonth(70_000, today: Day(2026, 11, 5)!)
        let known = rates(
            rate(.yen, .won, "8", on: Day(2026, 11, 30)!), rate(.yen, .won, "8.2"))
        try plan.changeCurrency(to: .won, today: today, rates: known)

        #expect(plan.currency == .won)
        #expect(plan.monthlyAmount(on: Day(2026, 11, 20)!) == 720_000)
        #expect(plan.monthlyAmount(on: today) == 738_000)
        #expect(plan.period(on: Day(2026, 11, 20)!)?.amount == 560_000)
        #expect(plan.period(on: Day(2026, 11, 20)!)?.start == Day(2026, 11, 5))
        #expect(plan.period(on: Day(2027, 1, 3)!)?.amount == 738_000)
    }

    @Test("환율이 하나도 없으면 생활비를 바꾸지 않는다")
    func missing() {
        var plan = BudgetPlan()
        plan.setMonthly(90_000, today: today)
        let before = plan
        #expect(throws: BudgetPlan.Failure.missingRate) {
            try plan.changeCurrency(to: .won, today: today, rates: toYen)
        }
        #expect(plan == before)
    }

    @Test("달러 가계부는 센트까지 나눈다")
    func dollarLedger() {
        var ledger = Ledger(currency: .dollar)
        ledger.record(make(1_500, .yen), rates: rates(rate(.yen, .dollar, "0.0061")))
        let status = ledger.budgetStatus(monthlyBudget: 600_00, today: today)
        #expect(status.todayShare == 31_57)
        #expect(status.spentToday == 9_15)
    }
}

/// 이 테스트가 깨지면 이미 저장된 기록을 읽을 수 없게 된 것이다. 글자를 고치지 말고 옛 모양도 읽게 만든다.
@Suite("통화를 넣은 저장 모양")
struct SavedCurrencyTests {
    private func saved(currency: String = "", extra: String = "") -> Data {
        Data(
            """
            {"isAnswered":false,"state":{"recorded":{}},"transferCounts":false,\(extra)
             "transaction":{"amount":50000,\(currency)"day":{"day":13,"month":12,"year":2026},
             "hour":12,"id":"6F1D3B1E-0C5B-4B7E-9A53-0E2F4C1A7D10","kind":"payment",
             "method":"cash","minute":0,"name":"","occurredAt":818823600}}
            """.utf8)
    }

    private func read(_ data: Data) throws -> Ledger {
        Ledger(entries: [try JSONDecoder().decode(Ledger.Entry.self, from: data)])
    }

    @Test("통화가 없는 옛 기록은 엔으로 적은 것이고, 쓴 돈도 그대로다")
    func old() throws {
        let ledger = try read(saved())
        #expect(ledger.entries[0].transaction.money == Money(50_000, .yen))
        #expect(ledger.entries[0].transaction.occurredAt == noon)
        #expect(ledger.entries[0].booking == .asIs)
        #expect(ledger.spent(on: today) == 50_000)
        #expect(ledger.ratesNeeded.isEmpty)
    }

    @Test("새 모양: 적은 금액, 환율, 환율의 날짜, 가계부 금액이 모두 남는다")
    func new() throws {
        let won = #""currency":"KRW","#
        let converted = try read(
            saved(
                currency: won,
                extra: """
                    "booking":{"converted":{"amount":6100,"isFinal":true,"rate":{"from":"KRW",
                    "to":"JPY","value":"0.122","day":{"day":11,"month":12,"year":2026}}}},
                    """))
        #expect(converted.entries[0].transaction.money == Money(50_000, .won))
        #expect(
            converted.entries[0].booking
                == .converted(
                    amount: 6_100, rate: rate(.won, .yen, "0.122", on: Day(2026, 12, 11)!),
                    isFinal: true))
        #expect(converted.spent(on: today) == 6_100)

        let actual = try read(
            saved(
                currency: won,
                extra: #""actual":{"amount":6250,"currency":"JPY"},"booking":{"asIs":{}},"#))
        #expect(actual.spent(on: today) == 6_250)

        let waiting = try read(saved(currency: won, extra: #""booking":{"waitingForRate":{}},"#))
        #expect(waiting.entries[0].booking == .waitingForRate)
    }

    @Test("저장했다가 되살려도 같다")
    func roundTrip() throws {
        var ledger = Ledger()
        let won = make(50_000, .won)
        ledger.record(won, rates: toYen)
        ledger.record(make(1_250, .dollar), rates: toYen)
        ledger.record(make(100, .yuan))
        ledger.record(make(980, .yen))
        try ledger.setActualAmount(6_250, for: won.id)
        let restored = try ledger.entries.map {
            try JSONDecoder().decode(Ledger.Entry.self, from: JSONEncoder().encode($0))
        }
        #expect(Ledger(entries: restored) == ledger)
    }

    @Test("통화가 없는 옛 생활비는 엔이다")
    func oldPlan() throws {
        let text = """
            {"monthly":[{"start":{"year":2026,"month":12,"day":1},"amount":90000}]}
            """
        let plan = try JSONDecoder().decode(BudgetPlan.self, from: Data(text.utf8))
        #expect(plan.currency == .yen)
        #expect(plan.monthlyAmount(on: today) == 90_000)
    }
}
