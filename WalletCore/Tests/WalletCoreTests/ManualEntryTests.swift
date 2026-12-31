import Foundation
import Testing

@testable import WalletCore

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!
/// 2026-06-01 12:00 (일본)
private let noon = Date(timeIntervalSince1970: 1_780_282_800)
private let today = Day(2026, 6, 1)!

extension Ledger {
    @discardableResult
    fileprivate mutating func enter(
        _ amount: Int, _ purpose: String = "", minutes: Double = 0, isSeparate: Bool = false,
        method: WalletCore.Transaction.Method = .cash
    ) throws -> ManualResult {
        try enterPayment(
            amount: amount, method: method, purpose: purpose, occurredAt: noon + minutes * 60,
            timeZone: japan, isSeparate: isSeparate)
    }
}

@Suite("직접 입력")
struct ManualEntryTests {
    @Test("금액, 방법, 용도, 날짜를 그대로 적고 예산에서 뺀다")
    func save() throws {
        var ledger = Ledger()
        #expect(try ledger.enter(1_200, "마트") == .saved)

        let entry = try #require(ledger.entries.first)
        #expect(entry.transaction.amount == 1_200)
        #expect(entry.transaction.method == .cash)
        #expect(entry.transaction.kind == .payment)
        #expect(entry.transaction.day == today)
        #expect(entry.purposeLabel == "마트")
        #expect(ledger.spent(on: today) == 1_200)
    }

    @Test("용도를 비우면 미정이고, 끼니는 결제 시각에 맞춘다")
    func purpose() throws {
        var ledger = Ledger()
        try ledger.enter(100, "  ")
        try ledger.enter(200, "저녁")
        #expect(ledger.entries[0].purposeLabel == nil)
        #expect(ledger.entries[1].purposeLabel == "점심 식사")
    }

    @Test("이름을 모르므로 용도를 기억하거나 다른 기록에 채우지 않는다")
    func doesNotRemember() throws {
        var ledger = Ledger()
        try ledger.enter(100)
        try ledger.enter(200, "카페")
        try ledger.enter(300)
        #expect(ledger.entries.map(\.purposeLabel) == [nil, "카페", nil])
    }

    @Test("5분 안에 같은 금액이면 적지 않고 먼저 묻는다")
    func duplicate() throws {
        var ledger = Ledger()
        try ledger.enter(150, "간식")
        let before = ledger

        #expect(try ledger.enter(150, "간식", minutes: 5) == .looksDuplicate(of: before.entries[0]))
        #expect(ledger == before)

        #expect(try ledger.enter(150, "간식", minutes: 5, isSeparate: true) == .saved)
        #expect(ledger.spent(on: today) == 300)
        #expect(ledger.entries.allSatisfy { $0.state == .recorded })
    }

    @Test("5분이 넘거나 금액이 다르면 묻지 않는다")
    func notDuplicate() throws {
        var ledger = Ledger()
        try ledger.enter(150)
        #expect(try ledger.enter(150, minutes: 6) == .saved)
        #expect(try ledger.enter(151) == .saved)
    }

    @Test("0엔은 적을 수 없다")
    func zero() {
        var ledger = Ledger()
        #expect(throws: Ledger.Failure.notAllowed) { try ledger.enter(0) }
        #expect(ledger.entries.isEmpty)
    }
}

@Suite("기록 저장")
struct SavedLedgerTests {
    @Test("기록을 하나씩 저장했다가 되살려도 장부가 같다")
    func roundTrip() throws {
        var ledger = Ledger()
        try ledger.enter(150, "간식")
        try ledger.enter(150, minutes: 1, isSeparate: true)
        let store = Transaction(
            kind: .payment, method: .payPay, amount: 980, name: "라멘집", occurredAt: noon,
            timeZone: japan, number: "1")!
        ledger.record(store)
        ledger.record(
            Transaction(
                kind: .payment, method: .payPay, amount: 980, name: "라멘집", occurredAt: noon,
                timeZone: japan)!)
        try ledger.setPurpose("점심", for: store.id)
        ledger.record(
            Transaction(
                kind: .refund, method: .payPay, amount: 980, name: "라멘집",
                occurredAt: noon + 3_600, timeZone: japan, refundedPaymentNumber: "1")!)

        let saved = try ledger.entries.map { try JSONEncoder().encode($0) }
        let restored = Ledger(
            entries: try saved.map { try JSONDecoder().decode(Ledger.Entry.self, from: $0) })
        #expect(restored == ledger)
        #expect(restored.previousAnswers(for: store.id) == ["점심 식사"])
    }

    /// 이 테스트가 깨지면 이미 저장된 기록을 읽을 수 없게 된 것이다. 글자를 고치지 말고 옛 모양도 읽게 만든다.
    @Test("전에 저장한 모양을 계속 읽을 수 있다")
    func savedFormat() throws {
        func saved(_ state: String) -> Data {
            Data(
                """
                {"isAnswered":true,"purpose":"마트","state":\(state),"transferCounts":false,
                 "transaction":{"amount":1200,"day":{"day":1,"month":6,"year":2026},"hour":12,
                 "id":"6F1D3B1E-0C5B-4B7E-9A53-0E2F4C1A7D10","kind":"payment","method":"cash",
                 "minute":0,"name":"","occurredAt":801975600}}
                """.utf8)
        }
        let id = "6F1D3B1E-0C5B-4B7E-9A53-0E2F4C1A7D11"
        let other = UUID(uuidString: id)!
        let states: [(String, Ledger.State)] = [
            (#"{"recorded":{}}"#, .recorded),
            (#"{"askingDuplicate":{"of":"\#(id)"}}"#, .askingDuplicate(of: other)),
            (#"{"duplicate":{"of":"\#(id)"}}"#, .duplicate(of: other)),
            (#"{"askingRefundedPayment":{}}"#, .askingRefundedPayment),
            (#"{"refunded":{"payment":"\#(id)"}}"#, .refunded(payment: other)),
        ]
        for (text, state) in states {
            let entry = try JSONDecoder().decode(Ledger.Entry.self, from: saved(text))
            #expect(entry.state == state)
            #expect(entry.transaction.occurredAt == noon)
            #expect(entry.transaction.method == .cash)
            #expect(entry.transaction.day == today)
            #expect(entry.purposeLabel == "마트")
        }
    }
}
