import Foundation
import Testing

@testable import WalletCore

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!
/// 2026-06-01 12:00 (일본)
private let noon = Date(timeIntervalSince1970: 1_780_282_800)

@Suite("PayPay를 닫을 때 답장")
struct PayPayReplyTests {
    private func read(_ text: String) -> PayPayReply.Reading {
        PayPayReply.read(text, closedAt: noon, timeZone: japan)
    }

    private func expect(_ text: String, _ amount: Int, _ purpose: String?) {
        guard case .payment(let payment, let found) = read(text) else {
            Issue.record("읽지 못함: \(text)")
            return
        }
        #expect(payment.amount == amount, "\(text)")
        #expect(found == purpose, "\(text)")
    }

    @Test(
        "SPEC의 표: 금액과 용도를 읽는다",
        arguments: [
            ("968 점심", 968, "점심"), ("점심 968", 968, "점심"), ("968엔 점심", 968, "점심"),
            ("1,200 카페", 1_200, "카페"), ("968", 968, nil),
        ] as [(String, Int, String?)])
    func table(text: String, amount: Int, purpose: String?) {
        expect(text, amount, purpose)
    }

    @Test("SPEC의 표: 확실하지 않으면 적지 않고 다시 묻는다", arguments: ["점심", "커피 2잔 900", "0 점심"])
    func tableAsksAgain(text: String) {
        #expect(read(text) == .askAmount)
    }

    @Test(
        "전각 숫자와 전각 쉼표도 읽는다",
        arguments: [
            ("９６８", 968, nil), ("９６８　점심", 968, "점심"), ("１，２００엔 카페", 1_200, "카페"),
        ] as [(String, Int, String?)])
    func fullWidth(text: String, amount: Int, purpose: String?) {
        expect(text, amount, purpose)
    }

    @Test(
        "띄어쓰기와 줄바꿈이 달라도 읽고, 용도의 글자는 그대로 둔다",
        arguments: [
            ("  968   점심 \n", 968, "점심"), ("968\n점심", 968, "점심"), ("968 엔 점심", 968, "점심"),
            ("968엔", 968, nil), ("1200 카페", 1_200, "카페"), ("968 친구 선물", 968, "친구 선물"),
            ("친구 968 선물", 968, "친구 선물"), ("968 Ｃafe", 968, "Ｃafe"),
            ("9,999,999 차", 9_999_999, "차"),
        ] as [(String, Int, String?)])
    func spacing(text: String, amount: Int, purpose: String?) {
        expect(text, amount, purpose)
    }

    @Test(
        "금액이 이상하면 추측하지 않는다",
        arguments: [
            "", "   ", "엔 점심", "1,20 카페", "1,2000 카페", ",968 점심", "968, 점심", "-968 점심", "9.68 점심",
            "968달러 점심", "968엔점심", "９６８ 2잔", "10,000,000 차", "99999999999999999999 차", "九百 점심",
        ])
    func brokenAmounts(text: String) {
        #expect(read(text) == .askAmount, "\(text)")
    }

    @Test("PayPay로 닫은 때에 엔으로 결제한 것으로 보고, 가게는 모른다")
    func details() throws {
        guard case .payment(let payment, _) = read("968 점심") else {
            Issue.record("읽지 못함")
            return
        }
        #expect(payment.kind == .payment)
        #expect(payment.method == .payPay)
        #expect(payment.currency == .yen)
        #expect(payment.origin == .reply)
        #expect(payment.occurredAt == noon)
        #expect(payment.day == Day(2026, 6, 1))
        #expect(payment.name.isEmpty)
        #expect(payment.number == nil)
    }

    @Test("가게를 모르므로 용도를 기억하거나 다른 기록에 채우지 않는다")
    func doesNotRemember() throws {
        var ledger = Ledger()
        for (minutes, text) in [(0.0, "100"), (20, "200 카페"), (40, "300")] {
            let reading = PayPayReply.read(text, closedAt: noon + minutes * 60, timeZone: japan)
            guard case .payment(let payment, let purpose) = reading else {
                Issue.record("읽지 못함: \(text)")
                continue
            }
            #expect(ledger.record(payment) == .saved(.recorded))
            if let purpose { try ledger.setPurpose(purpose, for: payment.id) }
        }
        #expect(ledger.entries.map(\.purposeLabel) == [nil, "카페", nil])
        #expect(ledger.spent(on: Day(2026, 6, 1)!) == 600)
    }
}

@Suite("PayPay를 닫을 때 물을지")
struct AskAfterClosingTests {
    private func ledger(
        paid secondsAgo: Double, method: Transaction.Method = .payPay,
        kind: Transaction.Kind = .payment, origin: Transaction.Origin? = .shared
    ) -> Ledger {
        var ledger = Ledger()
        ledger.record(
            Transaction(
                kind: kind, method: method, amount: 500, name: "가게",
                occurredAt: noon - secondsAgo, timeZone: japan, origin: origin)!)
        return ledger
    }

    @Test("기록이 없으면 묻는다")
    func empty() {
        #expect(Ledger().shouldAskAfterClosingPayPay(at: noon))
    }

    @Test("10분 안에 결제한 PayPay 기록이 있으면 묻지 않는다", arguments: [0.0, 60, 600])
    func recent(secondsAgo: Double) {
        #expect(!ledger(paid: secondsAgo).shouldAskAfterClosingPayPay(at: noon))
    }

    @Test("어떻게 적었든, 방법을 모르는 옛 기록이든 PayPay 결제면 묻지 않는다")
    func anyOrigin() {
        // 한 달 합계에서 나온 금액은 한 건의 결제가 아니다. MonthReportTests에서 본다.
        for origin in Transaction.Origin.allCases.filter({ $0 != .report }).map(Optional.some) + [nil] {
            #expect(!ledger(paid: 60, origin: origin).shouldAskAfterClosingPayPay(at: noon))
        }
    }

    @Test("10분이 넘었거나 닫은 뒤의 결제면 묻는다", arguments: [601.0, 86_400, -60])
    func notRecent(secondsAgo: Double) {
        #expect(ledger(paid: secondsAgo).shouldAskAfterClosingPayPay(at: noon))
    }

    @Test("현금 결제와 이체와 환불은 PayPay 결제가 아니다")
    func otherRecords() {
        #expect(ledger(paid: 60, method: .cash).shouldAskAfterClosingPayPay(at: noon))
        #expect(ledger(paid: 60, kind: .transferSent).shouldAskAfterClosingPayPay(at: noon))
        #expect(ledger(paid: 60, kind: .refund).shouldAskAfterClosingPayPay(at: noon))
    }

    @Test("예전 결제를 방금 공유했으면 결제한 시각으로 보고 묻는다")
    func oldPaymentSharedNow() {
        #expect(ledger(paid: 3 * 3_600).shouldAskAfterClosingPayPay(at: noon))
    }
}
