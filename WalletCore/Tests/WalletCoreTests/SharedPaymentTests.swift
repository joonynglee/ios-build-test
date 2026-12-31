import Foundation
import Testing

@testable import WalletCore

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!
/// 2026-12-31 13:40 (일본)
private let paidAt = Date(timeIntervalSince1970: 1_798_692_000)
private let today = Day(2026, 12, 31)!

private func shared(
    _ name: String = "サンプルカフェ新宿店", _ amount: Int = 680, after: Double = 0,
    origin: Transaction.Origin = .shared
) -> Transaction {
    Transaction(
        kind: .payment, method: .payPay, amount: amount, name: name, occurredAt: paidAt + after,
        timeZone: japan, origin: origin)!
}

@Suite("공유해서 적기")
struct SharedPaymentTests {
    private func ledger(_ answers: [(String, String)] = []) throws -> Ledger {
        var ledger = Ledger()
        for (index, (name, purpose)) in answers.enumerated() {
            let old = shared(name, 500, after: Double(-86_400 * (index + 1)))
            ledger.record(old)
            try ledger.setPurpose(purpose, for: old.id)
        }
        return ledger
    }

    private func spent(_ ledger: Ledger) -> Int { ledger.spent(on: today) }

    @Test("아는 가게면 바로 저장하고 용도를 알려준다")
    func known() throws {
        var ledger = try ledger([("サンプルカフェ新宿店", "카페")])
        let new = shared()
        ledger.record(new)
        #expect(ledger.sharedStep(for: new.id) == .recorded(purpose: "카페"))
        #expect(spent(ledger) == 680)
    }

    @Test("끼니는 결제 시각에 맞춰 알려준다")
    func meal() throws {
        var ledger = try ledger([("ラーメン", "저녁")])
        let new = shared("ラーメン")
        ledger.record(new)
        #expect(ledger.sharedStep(for: new.id) == .recorded(purpose: "점심 식사"))
    }

    @Test("처음 보는 가게면 용도를 묻고, 답하기 전에도 금액은 예산에서 빠진다")
    func new() throws {
        var ledger = Ledger()
        let new = shared()
        ledger.record(new)
        #expect(ledger.sharedStep(for: new.id) == .asksPurpose)
        #expect(spent(ledger) == 680)
        try ledger.setPurpose("카페", for: new.id)
        #expect(ledger.sharedStep(for: new.id) == .recorded(purpose: "카페"))
    }

    @Test("매번 묻는 가게와 이름을 못 읽은 결제는 용도를 묻는다", arguments: ["サンプル商店", ""])
    func alwaysAsks(_ name: String) throws {
        var ledger = try ledger([(name, "간식"), (name, "생필품")])
        let new = shared(name)
        ledger.record(new)
        #expect(ledger.sharedStep(for: new.id) == .asksPurpose)
    }

    @Test("같은 이미지를 두 번 공유하면 용도보다 중복인지 먼저 묻고, 예산에는 한 번만 넣는다")
    func twice() throws {
        var ledger = Ledger()
        let first = shared()
        let second = shared()
        ledger.record(first)
        ledger.record(second)
        #expect(ledger.sharedStep(for: second.id) == .asksDuplicate(of: ledger.entries[0]))
        #expect(spent(ledger) == 680)

        var same = ledger
        try same.confirmDuplicate(second.id)
        #expect(same.sharedStep(for: second.id) == .finished)
        #expect(spent(same) == 680)

        try ledger.confirmSeparate(second.id)
        #expect(ledger.sharedStep(for: second.id) == .asksPurpose)
        #expect(spent(ledger) == 1_360)
    }

    @Test("알림으로 이미 적은 결제를 공유하면 가게 이름이 달라도 묻는다")
    func afterNotification() {
        var ledger = Ledger()
        let new = shared()
        ledger.record(shared("サンプルカフェ", after: 20, origin: .notification))
        ledger.record(new)
        #expect(ledger.sharedStep(for: new.id) == .asksDuplicate(of: ledger.entries[0]))
    }

    @Test("취소하거나 되돌리면 공유하기 전과 똑같다")
    func undo() throws {
        let before = try ledger([("サンプルカフェ新宿店", "카페")])
        var ledger = before
        let new = shared()
        ledger.record(new)
        try ledger.deletePayment(new.id)
        #expect(ledger == before)
        #expect(ledger.sharedStep(for: new.id) == .finished)
    }

    // MARK: 확실히 읽지 못한 것

    private func draft(
        amount: Int? = 2_480, isSure: Bool = true, name: String? = "サンプル商店",
        at date: Date? = paidAt
    ) -> PayPayReceipt.Draft {
        .init(amount: amount, isAmountSure: isSure, name: name, occurredAt: date)
    }

    @Test("무엇을 못 읽었는지 알려주고, 금액이나 시각이 비어 있으면 그대로 저장할 수 없다")
    func unsure() {
        #expect(draft(isSure: false).unsure == [.amount])
        #expect(draft(isSure: false).isComplete)
        #expect(draft(amount: nil, isSure: false).unsure == [.amount])
        #expect(!draft(amount: nil, isSure: false).isComplete)
        #expect(draft(at: nil).unsure == [.time])
        #expect(!draft(at: nil).isComplete)
        #expect(draft(name: nil).unsure == [.name])
        #expect(draft(name: nil).isComplete)
        #expect(
            draft(amount: nil, isSure: false, name: nil, at: nil).unsure
                == [.amount, .time, .name])
    }

    @Test("사용자가 고친 금액과 시각으로, PayPay로 공유한 결제가 된다")
    func corrected() throws {
        let payment = try #require(
            draft(isSure: false).payment(amount: 2_840, occurredAt: paidAt - 60, timeZone: japan))
        #expect(payment.money == Money(2_840, .yen))
        #expect(payment.name == "サンプル商店")
        #expect(payment.method == .payPay)
        #expect(payment.origin == .shared)
        #expect(payment.day == today)
        #expect(payment.hour == 13)
        #expect(payment.minute == 39)
        #expect(draft().payment(amount: 0, occurredAt: paidAt, timeZone: japan) == nil)
        #expect(draft(name: nil).payment(amount: 1, occurredAt: paidAt, timeZone: japan)?.name == "")
    }
}
