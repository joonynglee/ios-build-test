import Foundation
import Testing

@testable import WalletCore

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!
/// 2026-06-01 12:00 (일본)
private let noon = Date(timeIntervalSince1970: 1_780_282_800)
private let today = Day(2026, 6, 1)!
/// 방법을 모르는 옛 기록까지.
/// 정기 결제 말고, 사람이 결제한 뒤에 적는 방법들. 정기 결제는 RecurringTests에서 본다.
private let fromPeople: [Transaction.Origin] = [.shared, .reply, .notification, .manual]
private let origins: [Transaction.Origin?] =
    fromPeople.map(Optional.some) + [nil]

private func make(
    _ origin: Transaction.Origin?, _ name: String = "가게", amount: Int = 500, after: Double = 0,
    kind: Transaction.Kind = .payment, method: Transaction.Method = .payPay, number: String? = nil
) -> Transaction {
    Transaction(
        kind: kind, method: method, amount: amount, name: name, occurredAt: noon + after,
        timeZone: japan, number: number, origin: origin)!
}

@Suite("적은 방법이 다른 같은 결제")
struct OriginDuplicateTests {
    /// 앞의 것을 적은 장부에 뒤의 것을 적는다.
    private func record(_ first: Transaction, _ second: Transaction) -> (Ledger, Bool) {
        var ledger = Ledger()
        #expect(ledger.record(first) == .saved(.recorded))
        let result = ledger.record(second)
        if result == .saved(.askingDuplicate(of: first.id)) { return (ledger, true) }
        #expect(result == .saved(.recorded))
        return (ledger, false)
    }

    @Test("공유한 뒤 같은 결제의 알림이 오면, 가게 이름이 달라도 한 번만 반영하고 묻는다")
    func sharedThenNotification() {
        let (ledger, asks) = record(
            make(.shared, "가게 신주쿠점"), make(.notification, "가게", after: 40, number: "A"))
        #expect(asks)
        #expect(ledger.entries.count == 2)
        #expect(ledger.spent(on: today) == 500)
    }

    @Test("알림이 먼저 오고 나중에 공유해도 같다")
    func notificationThenShared() {
        let (ledger, asks) = record(
            make(.notification, "가게", after: 40, number: "A"), make(.shared, "가게 신주쿠점"))
        #expect(asks)
        #expect(ledger.spent(on: today) == 500)
    }

    @Test("적은 방법이 다르면 어느 짝이든 묻고, 같으면 가게가 다를 때 묻지 않는다")
    func everyPair() {
        for first in fromPeople {
            for second in fromPeople {
                let (_, asks) = record(make(first, "가"), make(second, "나", after: 60))
                #expect(asks == (first != second), "\(first), \(second)")
            }
        }
    }

    @Test("정확히 5분까지 묻고, 5분 1초면 따로 센다. 앞뒤 어느 쪽이든 같다", arguments: [1.0, -1])
    func window(sign: Double) {
        #expect(record(make(.shared, "가"), make(.reply, "", after: 300 * sign)).1)
        let (ledger, asks) = record(make(.shared, "가"), make(.reply, "", after: 301 * sign))
        #expect(!asks)
        #expect(ledger.spent(on: today) == 1_000)
    }

    @Test("방법을 모르는 옛 기록과는 가게까지 같을 때만 묻는다")
    func oldRecords() {
        for origin in fromPeople {
            #expect(!record(make(nil, "가"), make(origin, "나")).1)
            #expect(!record(make(origin, "가"), make(nil, "나")).1)
            #expect(record(make(nil, "가"), make(origin, "가")).1)
        }
        #expect(!record(make(nil, "가"), make(nil, "나")).1)
    }

    @Test("금액이 다르거나, PayPay가 아니거나, 결제가 아니면 묻지 않는다")
    func differentDetails() {
        let shared = make(.shared, "가")
        #expect(!record(shared, make(.notification, "나", amount: 501)).1)
        #expect(!record(shared, make(.manual, "", method: .cash)).1)
        #expect(!record(shared, make(.notification, "나", kind: .transferSent)).1)
        #expect(
            !record(
                make(.shared, "가", kind: .transferSent),
                make(.notification, "나", kind: .transferSent)
            ).1)
    }

    @Test("거래 번호가 서로 다르면 방법이 달라도 다른 거래다")
    func differentNumbers() {
        #expect(!record(make(.shared, "가", number: "A"), make(.notification, "나", number: "B")).1)
    }

    @Test("가게까지 같은 기록이 있으면, 더 가까운 다른 가게보다 그 기록과 비교한다")
    func prefersSameStore() {
        var ledger = Ledger()
        let same = make(.notification, "가", number: "A")
        ledger.record(same)
        ledger.record(make(.notification, "나", after: 200, number: "B"))
        #expect(
            ledger.record(make(.shared, "가", after: 200))
                == .saved(.askingDuplicate(of: same.id)))
    }

    @Test("따로 산 것이라고 답하면 그때 반영하고, 중복이라고 답하면 계속 뺀다")
    func answers() throws {
        let second = make(.notification, "나", after: 60)
        var (ledger, _) = record(make(.shared, "가"), second)
        try ledger.confirmDuplicate(second.id)
        #expect(ledger.spent(on: today) == 500)
        try ledger.confirmSeparate(second.id)
        #expect(ledger.spent(on: today) == 1_000)
    }

    @Test("공유한 결제를 직접 입력하면 적기 전에 묻는다. 현금이면 묻지 않는다")
    func manualEntry() throws {
        var ledger = Ledger()
        ledger.record(make(.shared, "가"))
        let before = ledger
        func enter(_ method: Transaction.Method) throws -> Ledger.ManualResult {
            try ledger.enterPayment(
                amount: 500, method: method, purpose: "", occurredAt: noon + 60, timeZone: japan)
        }
        #expect(try enter(.payPay) == .looksDuplicate(of: before.entries[0]))
        #expect(ledger == before)
        #expect(try enter(.cash) == .saved)
        #expect(ledger.entries.last?.transaction.origin == .manual)
    }
}

@Suite("적은 방법 남기기")
struct OriginTests {
    @Test("알림에서 읽은 결제는 알림으로 적은 것이다")
    func notification() {
        let reading = PayPayNotification.read(
            "取引が完了しました。\n金額：500円\n店舗名：サンプル商店", receivedAt: noon, timeZone: japan)
        guard case .transaction(let payment) = reading else {
            Issue.record("읽지 못함")
            return
        }
        #expect(payment.origin == .notification)
    }

    @Test("기록을 고쳐도 적은 방법은 그대로다")
    func edit() throws {
        var ledger = Ledger()
        let payment = make(.shared)
        ledger.record(payment)
        try ledger.editPayment(
            payment.id, amount: 700, method: .payPay, purpose: "카페", occurredAt: nil,
            timeZone: japan)
        #expect(ledger.entries[0].transaction.origin == .shared)
    }

    @Test("저장했다가 다시 읽어도 적은 방법이 남는다")
    func roundTrip() throws {
        for origin in origins {
            let saved = try JSONEncoder().encode(make(origin))
            #expect(try JSONDecoder().decode(Transaction.self, from: saved).origin == origin)
        }
    }

    /// 이 테스트가 깨지면 이미 저장된 기록을 읽을 수 없게 된 것이다. 글자를 고치지 말고 옛 모양도 읽게 만든다.
    @Test("방법이 없는 옛 기록도 그대로 열리고, 저장한 이름을 계속 읽을 수 있다")
    func savedFormat() throws {
        func read(_ origin: String) throws -> Transaction {
            let text = """
                {"amount":1200,"day":{"day":1,"month":6,"year":2026},"hour":12,\(origin)
                 "id":"6F1D3B1E-0C5B-4B7E-9A53-0E2F4C1A7D10","kind":"payment","method":"payPay",
                 "minute":0,"name":"","occurredAt":801975600}
                """
            return try JSONDecoder().decode(Transaction.self, from: Data(text.utf8))
        }
        let old = try read("")
        #expect(old.origin == nil)
        #expect(old.amount == 1_200)
        #expect(old.occurredAt == noon)

        let names: [(String, Transaction.Origin)] = [
            ("shared", .shared), ("reply", .reply), ("notification", .notification),
            ("manual", .manual), ("recurring", .recurring), ("report", .report),
        ]
        for (name, origin) in names {
            #expect(try read("\"origin\":\"\(name)\",").origin == origin)
        }
    }
}

@Suite("적은 방법까지 넣어 무작위로 적기")
struct RandomOriginTests {
    @Test("SPEC 5번의 다섯 줄대로만 묻고, 옛 네 줄의 결과는 방법을 넣기 전과 같다", arguments: 1...100)
    func sameAsTable(seed: Int) {
        var dice = Dice(state: UInt64(29_000 + seed))
        var ledger = Ledger()
        for _ in 1...40 {
            let new = randomRecord(&dice)

            // 방법을 모두 지우면 새 줄을 쓰지 않으므로, 옛 네 줄만의 결과다.
            var old = Ledger(
                entries: ledger.entries.map {
                    var entry = $0
                    entry.transaction = withoutOrigin($0.transaction)
                    return entry
                })
            let oldResult = old.record(withoutOrigin(new))
            let isNewRow = ledger.entries.contains { isFifthRow($0.transaction, new) }
            let result = ledger.record(new)
            if oldResult != .saved(.recorded) {
                #expect(result == oldResult)
            } else if isNewRow {
                guard case .saved(.askingDuplicate) = result else {
                    Issue.record("묻지 않고 \(result)")
                    continue
                }
            } else {
                #expect(result == .saved(.recorded))
            }
        }
    }

    private func randomRecord(_ dice: inout Dice) -> Transaction {
        let origin = origins[dice.roll(0...4)]
        let name = ["가", "나", ""][dice.roll(0...2)]
        let amount = dice.roll(1...3) * 100
        let seconds = Double(dice.roll(0...60) * 60)
        let kind: Transaction.Kind = dice.chance(80) ? .payment : .transferSent
        let method: Transaction.Method = dice.chance(80) ? .payPay : .cash
        let number = dice.chance(40) ? "n\(dice.roll(1...20))" : nil
        return make(
            origin, name, amount: amount, after: seconds, kind: kind, method: method,
            number: number)
    }

    /// 5번 표의 마지막 줄을 `Ledger`와 따로 적은 것.
    private func isFifthRow(_ a: Transaction, _ b: Transaction) -> Bool {
        guard let first = a.origin, let second = b.origin, first != second else { return false }
        guard a.kind == .payment, b.kind == .payment else { return false }
        guard a.method == .payPay, b.method == .payPay else { return false }
        guard a.number == nil || b.number == nil else { return false }
        return a.amount == b.amount && abs(a.occurredAt.timeIntervalSince(b.occurredAt)) <= 300
    }

    private func withoutOrigin(_ old: Transaction) -> Transaction {
        Transaction(
            id: old.id, kind: old.kind, method: old.method, amount: old.amount, name: old.name,
            occurredAt: old.occurredAt, timeZone: japan, number: old.number)!
    }
}
