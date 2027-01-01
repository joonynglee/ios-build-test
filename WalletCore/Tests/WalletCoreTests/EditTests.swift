import Foundation
import Testing

@testable import WalletCore

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!
private let hawaii = TimeZone(secondsFromGMT: -10 * 3600)!
/// 2026-06-10 12:00 (일본)
private let noon = Date(timeIntervalSince1970: 1_781_060_400)
private let june10 = Day(2026, 6, 10)!

private func hours(_ count: Double) -> TimeInterval { count * 3600 }

private func make(
    _ amount: Int, _ name: String = "", after: Double = 0, kind: Transaction.Kind = .payment
) -> Transaction {
    Transaction(
        kind: kind, method: .payPay, amount: amount, name: name, occurredAt: noon + hours(after),
        timeZone: japan)!
}

extension Ledger {
    /// 넘기지 않은 것은 그대로 둔다.
    fileprivate mutating func edit(
        _ id: UUID, amount: Int? = nil, method: WalletCore.Transaction.Method? = nil,
        purpose: String? = nil, at date: Date? = nil, in timeZone: TimeZone = japan
    ) throws {
        let entry = entries.first { $0.id == id }!
        try editPayment(
            id, amount: amount ?? entry.transaction.amount,
            method: method ?? entry.transaction.method,
            purpose: purpose ?? entry.purposeLabel ?? "", occurredAt: date, timeZone: timeZone)
    }
}

@Suite("기록 고치기")
struct EditTests {
    @Test("금액과 방법을 고치면 오늘 쓸 수 있는 돈이 바로 맞춰진다")
    func amount() throws {
        var ledger = Ledger()
        let payment = make(1_600)
        ledger.record(payment)
        try ledger.edit(payment.id, amount: 160, method: .cash)

        #expect(ledger.entries.count == 1)
        #expect(ledger.entries[0].id == payment.id)
        #expect(ledger.entries[0].transaction.method == .cash)
        #expect(ledger.spent(on: june10) == 160)
        #expect(ledger.budgetStatus(monthlyBudget: 63_000, today: june10).leftToday == 2_840)
    }

    @Test("날짜를 어제로 고치면 어제 쓴 돈이 되고, 끼니도 새 시각에 맞춘다")
    func date() throws {
        var ledger = Ledger()
        let payment = make(1_000)
        ledger.record(payment)
        try ledger.setPurpose("점심", for: payment.id)
        try ledger.edit(payment.id, at: noon - hours(17))

        #expect(ledger.spent(on: june10) == 0)
        #expect(ledger.spent(on: june10.yesterday) == 1_000)
        #expect(ledger.entries[0].purposeLabel == "저녁 식사")
    }

    @Test("날짜를 고치지 않으면 다른 나라에서 고쳐도 적은 날 그대로다")
    func keepsDayAbroad() throws {
        var ledger = Ledger()
        let payment = make(1_000)
        ledger.record(payment)
        try ledger.edit(payment.id, amount: 900, in: hawaii)

        let edited = ledger.entries[0].transaction
        #expect(edited.day == june10)
        #expect(edited.hour == 12)
        #expect(edited.occurredAt == noon)
    }

    @Test("용도를 비우면 미정이 된다")
    func clearPurpose() throws {
        var ledger = Ledger()
        let payment = make(1_000)
        ledger.record(payment)
        try ledger.setPurpose("카페", for: payment.id)
        try ledger.edit(payment.id, purpose: " ")
        #expect(ledger.entries[0].purposeLabel == nil)
    }

    @Test("자동으로 채운 용도를 그대로 두고 금액만 고치면 답한 것으로 보지 않는다")
    func untouchedPurposeIsNotAnAnswer() throws {
        var ledger = Ledger()
        let first = make(500, "가게")
        let second = make(700, "가게", after: 1)
        ledger.record(first)
        try ledger.setPurpose("카페", for: first.id)
        ledger.record(second)
        try ledger.edit(second.id, amount: 750)
        #expect(ledger.entries[1].purposeLabel == "카페")

        // 첫 답을 고치면 그 답이 앞의 답을 대신하므로, 계속 자동으로 기록한다.
        try ledger.setPurpose("간식", for: first.id)
        let third = make(900, "가게", after: 2)
        ledger.record(third)
        #expect(ledger.entries[2].purposeLabel == "간식")
    }

    @Test("0엔으로는 고칠 수 없고, 실패하면 아무것도 바뀌지 않는다")
    func zero() throws {
        var ledger = Ledger()
        let payment = make(1_000)
        ledger.record(payment)
        let before = ledger
        #expect(throws: Ledger.Failure.notAllowed) {
            try ledger.edit(payment.id, amount: 0, purpose: "카페")
        }
        #expect(throws: Ledger.Failure.notFound) {
            try ledger.editPayment(
                UUID(), amount: 1, method: .cash, purpose: "", occurredAt: nil, timeZone: japan)
        }
        #expect(ledger == before)
    }

    @Test("이미 환불받은 금액보다 적게, 환불받은 때보다 늦게 고칠 수 없다")
    func refunded() throws {
        var ledger = Ledger()
        let payment = make(1_000, "가게")
        let refund = make(1_000, "가게", after: 1, kind: .refund)
        ledger.record(payment)
        ledger.record(refund)
        #expect(ledger.entries[1].state == .refunded(payment: payment.id))

        #expect(throws: Ledger.Failure.refundExceedsPayment) {
            try ledger.edit(payment.id, amount: 999)
        }
        #expect(throws: Ledger.Failure.notAllowed) {
            try ledger.edit(payment.id, at: noon + hours(2))
        }
        try ledger.edit(payment.id, amount: 1_200)
        #expect(ledger.spent(on: june10) == 200)
    }
}

@Suite("기록 지우기")
struct DeleteTests {
    @Test("지우면 예산이 되돌아오고, 다른 기록은 그대로다")
    func delete() throws {
        var ledger = Ledger()
        let first = make(1_600)
        let second = make(400, after: 1)
        ledger.record(first)
        ledger.record(second)
        try ledger.deletePayment(first.id)

        #expect(ledger.entries.map(\.id) == [second.id])
        #expect(ledger.spent(on: june10) == 400)
        #expect(throws: Ledger.Failure.notFound) { try ledger.deletePayment(first.id) }
    }

    @Test("환불받은 결제를 지우면, 환불은 어느 결제인지 다시 묻는다")
    func refund() throws {
        var ledger = Ledger()
        let payment = make(1_000, "가게")
        ledger.record(payment)
        ledger.record(make(1_000, "가게", after: 1, kind: .refund))
        try ledger.deletePayment(payment.id)

        #expect(ledger.entries[0].state == .askingRefundedPayment)
        #expect(ledger.spent(on: june10) == 0)
        #expect(throws: Ledger.Failure.notAllowed) {
            try ledger.deletePayment(ledger.entries[0].id)
        }
    }

    @Test("중복인지 묻던 기록은, 앞의 기록을 지우면 그냥 기록이 된다")
    func askingDuplicate() throws {
        var ledger = Ledger()
        let first = make(500, "가게")
        ledger.record(first)
        ledger.record(make(500, "가게", after: 0.01))
        #expect(ledger.entries[1].state == .askingDuplicate(of: first.id))
        try ledger.deletePayment(first.id)
        #expect(ledger.entries[0].state == .recorded)
        #expect(ledger.spent(on: june10) == 500)
    }

    @Test("중복이라고 답한 기록은, 앞의 기록을 지워도 되살아나지 않는다")
    func confirmedDuplicate() throws {
        var ledger = Ledger()
        let first = make(500, "가게")
        let again = make(500, "가게", after: 0.01)
        ledger.record(first)
        ledger.record(again)
        try ledger.confirmDuplicate(again.id)
        try ledger.deletePayment(first.id)
        #expect(ledger.spent(on: june10) == 0)
    }

    @Test("되돌리면 순서, 예산, 함께 바뀐 환불과 중복 질문까지 그대로 돌아온다")
    func restore() throws {
        var ledger = Ledger()
        let first = make(1_000, "가게")
        ledger.record(make(300))
        ledger.record(first)
        ledger.record(make(1_000, "가게", after: 0.01))
        ledger.record(make(700, after: 2))
        let before = ledger
        let deletion = try ledger.deletePayment(first.id)
        #expect(ledger != before)
        try ledger.restore(deletion)
        #expect(ledger == before)
        // 두 번 눌러도 두 개가 되지 않는다.
        try ledger.restore(deletion)
        #expect(ledger == before)
    }

    @Test("지운 뒤에 적은 기록은 되돌려도 남는다")
    func restoreAfterNewPayment() throws {
        var ledger = Ledger()
        let first = make(1_600)
        ledger.record(first)
        let deletion = try ledger.deletePayment(first.id)
        ledger.record(make(400, after: 1))
        try ledger.restore(deletion)
        #expect(ledger.spent(on: june10) == 2_000)
    }

    @Test("그사이 가계부 통화를 바꿨으면 되돌리지 않는다")
    func restoreInOtherCurrency() throws {
        var ledger = Ledger()
        let first = make(1_600)
        ledger.record(first)
        let deletion = try ledger.deletePayment(first.id)
        ledger.changeCurrency(to: .won, rates: ExchangeRates())
        #expect(throws: Ledger.Failure.notAllowed) { try ledger.restore(deletion) }
        #expect(ledger.entries.isEmpty)
    }
}

@Suite("전에 쓴 용도")
struct SuggestionTests {
    @Test("같은 가게에 한 답이 먼저, 그다음은 최근 것부터. 끼니는 그 결제의 시각에 맞춘다")
    func order() throws {
        var ledger = Ledger()
        for (index, item) in [("가", "책"), ("나", "점심"), ("다", "카페"), ("라", "카페")].enumerated() {
            let payment = make(100 + index, item.0, after: Double(index) / 10)
            ledger.record(payment)
            try ledger.setPurpose(item.1, for: payment.id)
        }
        let evening = make(900, "가", after: 6)
        ledger.record(evening)
        #expect(ledger.purposeSuggestions(for: evening.id) == ["책", "카페", "저녁 식사"])
        #expect(ledger.purposeSuggestions(for: evening.id, limit: 2) == ["책", "카페"])
        #expect(ledger.purposeSuggestions(for: UUID()) == [])
    }
}

@Suite("내역의 한 달")
struct MonthHistoryTests {
    @Test("날마다 쓴 돈과 한 달 합계. 다른 달, 이체, 답하지 않은 중복은 넣지 않는다")
    func month() throws {
        var ledger = Ledger()
        ledger.record(make(1_000, "가"))
        ledger.record(make(300, "나", after: 24))
        ledger.record(make(300, "나", after: 24.01))
        ledger.record(make(5_000, "친구", kind: .transferSent))
        ledger.record(make(9_000, "다", after: 24 * 25))
        // 이틀 뒤에 환불받아도 결제한 날에서 뺀다.
        ledger.record(make(1_000, "가", after: 48, kind: .refund))
        ledger.record(make(700, "라", after: 1))

        let history = ledger.history(ofMonth: june10)
        #expect(history.start == Day(2026, 6, 1))
        #expect(history.daily.count == 30)
        #expect(history.spent(on: june10) == 700)
        #expect(history.spent(on: Day(2026, 6, 11)!) == 300)
        #expect(history.spent(on: Day(2026, 6, 12)!) == 0)
        #expect(history.spent(on: Day(2026, 7, 5)!) == 0)
        #expect(history.total == 1_000)
        #expect(ledger.history(ofMonth: Day(2026, 7, 31)!).total == 9_000)
        for day in 1...30 {
            #expect(history.daily[day - 1] == ledger.spent(on: Day(2026, 6, day)!))
        }
    }

    @Test("기록이 시작된 날")
    func firstDay() {
        var ledger = Ledger()
        #expect(ledger.firstDay == nil)
        ledger.record(make(100))
        ledger.record(make(200, after: -24 * 40))
        #expect(ledger.firstDay == Day(2026, 5, 1))
    }

    @Test("달 옮기기와 요일")
    func days() {
        let january = Day(2027, 1, 31)!
        #expect(january.previousMonth == Day(2026, 12, 1))
        #expect(january.nextMonth == Day(2027, 2, 1))
        #expect(Day(2026, 12, 5)!.nextMonth == Day(2027, 1, 1))
        #expect(january.nextMonth.lastOfMonth == Day(2027, 2, 28))
        #expect(Day(2028, 2, 1)!.daysInMonth == 29)

        #expect(Day(2026, 12, 13)!.weekday == 0)
        #expect(Day(2026, 12, 5)!.weekday == 6)
        #expect(Day(2027, 1, 1)!.weekday == 5)
        #expect(Day(2028, 2, 29)!.weekday == 2)
        #expect(Day(2028, 3, 1)!.weekday == 3)
    }
}
