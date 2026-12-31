import Foundation
import Testing

@testable import WalletCore

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!

/// 2026년 6월(기본) `day`일 `hour`시 `minute`분, 일본 시간.
private func at(_ day: Int, _ hour: Int = 12, _ minute: Int = 0, _ second: Int = 0, month: Int = 6)
    -> Date
{
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = japan
    return calendar.date(
        from: DateComponents(
            year: 2026, month: month, day: day, hour: hour, minute: minute, second: second))!
}

private func make(
    _ kind: Transaction.Kind, _ amount: Int, _ name: String, _ date: Date,
    number: String? = nil, refunds: String? = nil
) -> Transaction {
    Transaction(
        kind: kind, method: .payPay, amount: amount, name: name, occurredAt: date,
        timeZone: japan, number: number, refundedPaymentNumber: refunds)!
}

private func make(
    _ kind: Transaction.Kind, _ amount: Int, _ date: Date,
    number: String? = nil, refunds: String? = nil
) -> Transaction {
    make(kind, amount, "가게", date, number: number, refunds: refunds)
}

extension Ledger {
    fileprivate func june(_ day: Int) -> BudgetStatus {
        budgetStatus(monthlyBudget: 60_000, today: Day(2026, 6, day)!)
    }
}

@Suite("장부와 예산")
struct LedgerBudgetTests {
    @Test("결제는 바로 오늘 쓸 돈에서 빠진다")
    func paymentCounts() {
        var ledger = Ledger()
        #expect(ledger.record(make(.payment, 500, at(1))) == .saved(.recorded))
        #expect(ledger.june(1).leftToday == 1_500)
        #expect(ledger.june(2).todayShare == 2_051)
    }

    @Test("지난달과 미래의 결제는 오늘 예산에 영향이 없다")
    func otherDaysAreIgnored() {
        var ledger = Ledger()
        ledger.record(make(.payment, 9_000, at(31, month: 5)))
        ledger.record(make(.payment, 9_000, at(2)))
        #expect(ledger.june(1).leftToday == 2_000)
    }

    @Test("그날 쓴 돈에는 예산에 넣는 것만 들어가고, 환불은 결제한 날에서 빠진다")
    func spentOnDay() throws {
        var ledger = Ledger()
        let paid = make(.payment, 900, "가게", at(1))
        let sent = make(.transferSent, 300, "친구", at(1))
        ledger.record(paid)
        ledger.record(sent)
        ledger.record(make(.payment, 500, "다른 가게", at(2)))
        #expect(ledger.spent(on: Day(2026, 6, 1)!) == 900)

        try ledger.setTransferCounts(true, for: sent.id)
        #expect(ledger.spent(on: Day(2026, 6, 1)!) == 1_200)

        let refund = make(.refund, 200, "가게", at(2))
        ledger.record(refund)
        try ledger.applyRefund(refund.id, to: paid.id)
        #expect(ledger.spent(on: Day(2026, 6, 1)!) == 1_000)
        #expect(ledger.spent(on: Day(2026, 6, 2)!) == 500)
        #expect(ledger.spent(on: Day(2026, 6, 3)!) == 0)
    }

    @Test("0엔 이하는 기록할 수 없다", arguments: [0, -100])
    func invalidAmount(amount: Int) {
        #expect(
            Transaction(
                kind: .payment, method: .payPay, amount: amount, name: "가게", occurredAt: at(1),
                timeZone: japan)
                == nil)
    }

    @Test("저장했다가 다시 읽어도 똑같다")
    func codable() throws {
        var ledger = Ledger()
        let payment = make(.payment, 500, at(1), number: "A")
        ledger.record(payment)
        ledger.record(make(.payment, 500, at(1)))
        ledger.record(make(.refund, 200, at(2), refunds: "A"))
        ledger.record(make(.refund, 999, at(2)))
        let copy = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        #expect(copy == ledger)
        #expect(copy.entries.count == 4)
    }
}

@Suite("이체")
struct TransferTests {
    @Test("기본은 예산에서 제외", arguments: [Transaction.Kind.transferSent, .transferReceived])
    func excludedByDefault(kind: Transaction.Kind) {
        var ledger = Ledger()
        ledger.record(make(kind, 1_000, "친구", at(1)))
        #expect(ledger.entries.count == 1)
        #expect(ledger.june(1).leftToday == 2_000)
    }

    @Test("반영을 고르면 보낸 돈은 빠지고 받은 돈은 늘어난다. 되돌릴 수도 있다")
    func countedWhenChosen() throws {
        var ledger = Ledger()
        let sent = make(.transferSent, 1_000, "친구", at(1))
        let received = make(.transferReceived, 300, "친구", at(1))
        ledger.record(sent)
        ledger.record(received)
        try ledger.setTransferCounts(true, for: sent.id)
        #expect(ledger.june(1).leftToday == 1_000)
        try ledger.setTransferCounts(true, for: received.id)
        #expect(ledger.june(1).leftToday == 1_300)
        try ledger.setTransferCounts(false, for: sent.id)
        #expect(ledger.june(1).leftToday == 2_300)
    }

    @Test("결제에는 이체 설정을 쓸 수 없다")
    func onlyForTransfers() {
        var ledger = Ledger()
        let payment = make(.payment, 500, at(1))
        ledger.record(payment)
        #expect(throws: Ledger.Failure.notAllowed) {
            try ledger.setTransferCounts(true, for: payment.id)
        }
    }
}

@Suite("중복")
struct DuplicateTests {
    @Test("거래 번호와 금액이 같으면 한 번만 기록")
    func sameNumber() {
        var ledger = Ledger()
        let first = make(.payment, 500, at(1), number: "A")
        ledger.record(first)
        // 알림이 몇 시간 늦게 다시 와도 마찬가지다.
        #expect(
            ledger.record(make(.payment, 500, at(1, 18), number: "A"))
                == .alreadyRecorded(first.id))
        #expect(ledger.entries.count == 1)
        #expect(ledger.june(1).leftToday == 1_500)
    }

    @Test("거래 번호는 같은데 금액이 다르면 묻는다")
    func sameNumberDifferentAmount() {
        var ledger = Ledger()
        let first = make(.payment, 500, at(1), number: "A")
        ledger.record(first)
        #expect(
            ledger.record(make(.payment, 700, at(1), number: "A"))
                == .saved(.askingDuplicate(of: first.id)))
        #expect(ledger.june(1).leftToday == 1_500)
    }

    @Test("거래 번호가 다르면 같은 시각이어도 따로 센다")
    func differentNumbers() {
        var ledger = Ledger()
        ledger.record(make(.payment, 500, at(1), number: "A"))
        #expect(ledger.record(make(.payment, 500, at(1), number: "B")) == .saved(.recorded))
        #expect(ledger.june(1).leftToday == 1_000)
    }

    @Test("번호가 없으면 정확히 5분까지만 묻는다")
    func timeWindow() {
        var ledger = Ledger()
        let first = make(.payment, 500, at(1, 12, 0))
        ledger.record(first)
        var other = ledger
        #expect(
            ledger.record(make(.payment, 500, at(1, 12, 5)))
                == .saved(.askingDuplicate(of: first.id)))
        #expect(other.record(make(.payment, 500, at(1, 12, 5, 1))) == .saved(.recorded))
    }

    @Test("늦게 도착한 더 이른 알림도 중복으로 묻는다")
    func arrivesOutOfOrder() {
        var ledger = Ledger()
        let manual = make(.payment, 500, at(1, 12, 3))
        ledger.record(manual)
        #expect(
            ledger.record(make(.payment, 500, at(1, 12, 0), number: "A"))
                == .saved(.askingDuplicate(of: manual.id)))
    }

    @Test("가게, 금액, 종류 중 하나라도 다르면 중복이 아니다")
    func differentDetails() {
        var ledger = Ledger()
        ledger.record(make(.payment, 500, "카페", at(1)))
        #expect(ledger.record(make(.payment, 500, "서점", at(1))) == .saved(.recorded))
        #expect(ledger.record(make(.payment, 501, "카페", at(1))) == .saved(.recorded))
        #expect(ledger.record(make(.transferSent, 500, "카페", at(1))) == .saved(.recorded))
    }

    @Test("따로 산 것이라고 답하면 그때 예산에서 빠진다")
    func answeredSeparate() throws {
        var ledger = Ledger()
        ledger.record(make(.payment, 500, at(1, 12, 0)))
        let second = make(.payment, 500, at(1, 12, 1))
        ledger.record(second)
        #expect(ledger.june(1).leftToday == 1_500)
        try ledger.confirmSeparate(second.id)
        #expect(ledger.june(1).leftToday == 1_000)
    }

    @Test("중복이라고 답하면 계속 제외하고, 잘못 답했으면 되돌릴 수 있다")
    func answeredDuplicate() throws {
        var ledger = Ledger()
        ledger.record(make(.payment, 500, at(1, 12, 0)))
        let second = make(.payment, 500, at(1, 12, 1))
        ledger.record(second)
        try ledger.confirmDuplicate(second.id)
        #expect(ledger.june(1).leftToday == 1_500)
        try ledger.confirmSeparate(second.id)
        #expect(ledger.june(1).leftToday == 1_000)
    }

    @Test("중복을 묻지 않은 기록이나 없는 기록에는 답할 수 없다")
    func invalidAnswers() {
        var ledger = Ledger()
        let payment = make(.payment, 500, at(1))
        ledger.record(payment)
        #expect(throws: Ledger.Failure.notAllowed) { try ledger.confirmDuplicate(payment.id) }
        #expect(throws: Ledger.Failure.notAllowed) { try ledger.confirmSeparate(payment.id) }
        #expect(throws: Ledger.Failure.notFound) { try ledger.confirmDuplicate(UUID()) }
    }
}

@Suite("환불")
struct RefundTests {
    @Test("환불은 결제한 날에서 빠지고 남은 날에 나뉜다")
    func reducesOriginalDay() {
        var ledger = Ledger()
        let payment = make(.payment, 3_000, at(1))
        ledger.record(payment)
        // (60,000 - 3,000) ÷ 23 = 2,478.2…
        #expect(ledger.june(8).leftToday == 2_478)
        #expect(
            ledger.record(make(.refund, 3_000, at(8))) == .saved(.refunded(payment: payment.id)))
        // 60,000 ÷ 23 = 2,608.6…  오늘 한 번에 3,000엔이 늘지 않는다.
        #expect(ledger.june(8).leftToday == 2_608)
        #expect(ledger.june(8).spentToday == 0)
    }

    @Test("오늘 결제를 오늘 환불하면 원래대로 돌아온다")
    func sameDay() {
        var ledger = Ledger()
        ledger.record(make(.payment, 800, at(1, 10)))
        ledger.record(make(.refund, 800, at(1, 15)))
        #expect(ledger.june(1).leftToday == 2_000)
    }

    @Test("지난달 결제의 환불은 이번 달 예산을 바꾸지 않는다")
    func previousMonth() {
        var ledger = Ledger()
        ledger.record(make(.payment, 5_000, at(30, month: 5)))
        ledger.record(make(.refund, 5_000, at(1)))
        #expect(ledger.june(1).leftToday == 2_000)
        let may31 = ledger.budgetStatus(monthlyBudget: 60_000, today: Day(2026, 5, 31)!)
        #expect(may31.leftToday == 60_000)
    }

    @Test("거래 번호가 있으면 일부 환불도 여러 번 자동으로 연결한다")
    func partialRefundsByNumber() {
        var ledger = Ledger()
        let payment = make(.payment, 1_000, at(1), number: "A")
        ledger.record(payment)
        let linked = Ledger.RecordResult.saved(.refunded(payment: payment.id))
        #expect(ledger.record(make(.refund, 300, at(1, 13), refunds: "A")) == linked)
        #expect(ledger.record(make(.refund, 700, at(1, 14), refunds: "A")) == linked)
        #expect(ledger.june(1).leftToday == 2_000)
        // 이미 전액 환불됐으므로 더는 연결하지 않는다.
        #expect(
            ledger.record(make(.refund, 1, at(1, 15), refunds: "A"))
                == .saved(.askingRefundedPayment))
        #expect(ledger.june(1).leftToday == 2_000)
    }

    @Test("같은 환불 알림이 두 번 와도 한 번만 돌려준다")
    func duplicateRefund() {
        var ledger = Ledger()
        ledger.record(make(.payment, 1_000, at(1), number: "A"))
        let refund = make(.refund, 300, at(1, 13), refunds: "A")
        ledger.record(refund)
        #expect(
            ledger.record(make(.refund, 300, at(1, 13, 1), refunds: "A"))
                == .saved(.askingDuplicate(of: refund.id)))
        #expect(ledger.june(1).leftToday == 1_300)
    }

    @Test("따로 받은 환불이라고 답하면 그때 연결한다")
    func separateRefund() throws {
        var ledger = Ledger()
        ledger.record(make(.payment, 1_000, at(1), number: "A"))
        ledger.record(make(.refund, 300, at(1, 13), refunds: "A"))
        let second = make(.refund, 300, at(1, 13, 1), refunds: "A")
        ledger.record(second)
        try ledger.confirmSeparate(second.id)
        #expect(ledger.june(1).leftToday == 1_600)
    }

    @Test("후보가 둘이면 추측하지 않고 묻고, 고르면 반영한다")
    func ambiguous() throws {
        var ledger = Ledger()
        let older = make(.payment, 500, at(1))
        let newer = make(.payment, 500, at(3))
        let refund = make(.refund, 500, at(5))
        ledger.record(older)
        ledger.record(newer)
        #expect(ledger.record(refund) == .saved(.askingRefundedPayment))
        // (60,000 - 1,000) ÷ 26
        #expect(ledger.june(5).todayShare == 2_269)
        #expect(ledger.refundCandidates(for: refund.id).map(\.id) == [newer.id, older.id])
        try ledger.applyRefund(refund.id, to: older.id)
        // (60,000 - 500) ÷ 26
        #expect(ledger.june(5).todayShare == 2_288)
    }

    @Test("번호 없는 일부 환불, 이름 없는 환불, 결제 전의 환불은 묻는다")
    func uncertain() {
        var ledger = Ledger()
        ledger.record(make(.payment, 1_000, "카페", at(2)))
        ledger.record(make(.payment, 700, "", at(2)))
        let ask = Ledger.RecordResult.saved(.askingRefundedPayment)
        #expect(ledger.record(make(.refund, 400, "카페", at(3))) == ask)
        #expect(ledger.record(make(.refund, 700, "", at(3))) == ask)
        #expect(ledger.record(make(.refund, 1_000, "카페", at(1))) == ask)
    }

    @Test("후보는 같은 가게가 먼저 나온다")
    func candidateOrder() {
        var ledger = Ledger()
        let cafe = make(.payment, 1_000, "카페", at(1))
        let shop = make(.payment, 1_000, "서점", at(3))
        let small = make(.payment, 100, "카페", at(3))
        let refund = make(.refund, 400, "카페", at(4))
        [cafe, shop, small, refund].forEach { ledger.record($0) }
        #expect(ledger.refundCandidates(for: refund.id).map(\.id) == [cafe.id, shop.id])
    }

    @Test("결제보다 큰 환불은 연결할 수 없다")
    func exceedsPayment() {
        var ledger = Ledger()
        let payment = make(.payment, 500, at(1))
        let refund = make(.refund, 600, at(2))
        ledger.record(payment)
        ledger.record(refund)
        #expect(throws: Ledger.Failure.refundExceedsPayment) {
            try ledger.applyRefund(refund.id, to: payment.id)
        }
        #expect(ledger.june(1).leftToday == 1_500)
    }

    @Test("여러 가게가 같이 쓰는 문구의 환불은 결제가 하나뿐이어도 묻는다",
        arguments: ["国内加盟店への支払いを受付", "海外加盟店への支払いを受付"])
    func sharedNameRefund(name: String) throws {
        var ledger = Ledger()
        let payment = make(.payment, 500, name, at(1))
        let refund = make(.refund, 500, name, at(1, 20))
        ledger.record(payment)
        #expect(ledger.record(refund) == .saved(.askingRefundedPayment))
        #expect(ledger.june(1).leftToday == 1_500)
        #expect(ledger.refundCandidates(for: refund.id).map(\.id) == [payment.id])
        try ledger.applyRefund(refund.id, to: payment.id)
        #expect(ledger.june(1).leftToday == 2_000)
    }

    @Test("여러 가게가 같이 쓰는 문구여도 원래 결제의 거래 번호가 있으면 연결한다")
    func sharedNameRefundWithNumber() {
        var ledger = Ledger()
        let name = "国内加盟店への支払いを受付"
        let payment = make(.payment, 500, name, at(1), number: "A1")
        ledger.record(payment)
        #expect(
            ledger.record(make(.refund, 500, name, at(1, 20), refunds: "A1"))
                == .saved(.refunded(payment: payment.id)))
    }

    @Test("잘못 연결한 환불을 다른 결제로 옮길 수 있다")
    func moveRefund() throws {
        var ledger = Ledger()
        let may = make(.payment, 500, at(31, month: 5))
        let june = make(.payment, 800, at(1))
        let refund = make(.refund, 500, at(1, 20))
        [may, june, refund].forEach { ledger.record($0) }
        #expect(ledger.june(1).leftToday == 1_200)
        try ledger.applyRefund(refund.id, to: june.id)
        #expect(ledger.june(1).leftToday == 1_700)
        // 같은 결제에 다시 연결해도 두 번 빠지지 않는다.
        try ledger.applyRefund(refund.id, to: june.id)
        #expect(ledger.june(1).leftToday == 1_700)
    }

    @Test("중복으로 확인 중인 결제에는 환불을 연결하지 않는다")
    func pendingPaymentIsNotRefundable() {
        var ledger = Ledger()
        let first = make(.payment, 500, at(1, 12, 0))
        let second = make(.payment, 500, at(1, 12, 1))
        let refund = make(.refund, 500, at(1, 13))
        ledger.record(first)
        ledger.record(second)
        #expect(ledger.record(refund) == .saved(.refunded(payment: first.id)))
        #expect(throws: Ledger.Failure.notAllowed) {
            try ledger.applyRefund(refund.id, to: second.id)
        }
    }
}

@Suite("용도 기억")
struct PurposeTests {
    private func purposes(_ ledger: Ledger) -> [String?] { ledger.entries.map(\.purposeLabel) }

    @Test("처음 가는 가게는 미정이지만 금액은 바로 반영된다")
    func newStore() {
        var ledger = Ledger()
        ledger.record(make(.payment, 500, "카페", at(1)))
        #expect(purposes(ledger) == [nil])
        #expect(ledger.june(1).leftToday == 1_500)
    }

    @Test("한 번 답한 가게는 다음부터 자동으로 기록된다")
    func remembered() throws {
        var ledger = Ledger()
        let first = make(.payment, 500, "Cafe", at(1))
        ledger.record(first)
        try ledger.setPurpose("  커피\n", for: first.id)
        ledger.record(make(.payment, 700, "CAFE", at(2)))
        ledger.record(make(.payment, 700, "서점", at(2)))
        #expect(purposes(ledger) == ["커피", "커피", nil])
    }

    @Test("알 수 없는 이름도 그대로 두고, 답한 말로 다음부터 자동 기록한다")
    func strangeName() throws {
        var ledger = Ledger()
        let first = make(.payment, 500, "TERMINAL-0042", at(1))
        ledger.record(first)
        #expect(purposes(ledger) == [nil])
        try ledger.setPurpose("카페", for: first.id)
        ledger.record(make(.payment, 700, "TERMINAL-0042", at(2)))
        #expect(purposes(ledger) == ["카페", "카페"])
        #expect(ledger.entries.map(\.transaction.name) == ["TERMINAL-0042", "TERMINAL-0042"])
    }

    @Test("같은 이름에 다른 답을 하면 그다음부터는 매번 묻고, 전에 한 답을 보여준다")
    func differentAnswers() throws {
        var ledger = Ledger()
        let first = make(.payment, 500, "サンプル商店", at(1))
        let second = make(.payment, 600, "サンプル商店", at(2))
        let third = make(.payment, 700, "サンプル商店", at(3))
        let fourth = make(.payment, 800, "サンプル商店", at(4))
        ledger.record(first)
        #expect(ledger.previousAnswers(for: first.id) == [])
        try ledger.setPurpose("카페", for: first.id)
        ledger.record(second)
        try ledger.setPurpose("마트", for: second.id)
        ledger.record(third)
        #expect(purposes(ledger) == ["카페", "마트", nil])
        #expect(ledger.previousAnswers(for: third.id) == ["마트", "카페"])

        // 전에 한 답을 골라도 계속 묻는다.
        try ledger.setPurpose("카페", for: third.id)
        ledger.record(fourth)
        #expect(purposes(ledger) == ["카페", "마트", "카페", nil])
        #expect(ledger.previousAnswers(for: fourth.id) == ["카페", "마트"])
    }

    @Test("같은 결제의 답을 고치면 새 답이 앞의 답을 대신한다")
    func correctedTypo() throws {
        var ledger = Ledger()
        let first = make(.payment, 500, "サンプル商店", at(1))
        ledger.record(first)
        try ledger.setPurpose("카패", for: first.id)
        try ledger.setPurpose("카페", for: first.id)
        ledger.record(make(.payment, 600, "サンプル商店", at(2)))
        #expect(purposes(ledger) == ["카페", "카페"])
    }

    @Test("답의 영어 대소문자만 다르면 같은 답이다")
    func answerCase() throws {
        var ledger = Ledger()
        let first = make(.payment, 500, "サンプル商店", at(1))
        let second = make(.payment, 600, "サンプル商店", at(2))
        ledger.record(first)
        try ledger.setPurpose("cafe", for: first.id)
        ledger.record(second)
        try ledger.setPurpose("Cafe", for: second.id)
        ledger.record(make(.payment, 700, "サンプル商店", at(3)))
        #expect(purposes(ledger) == ["cafe", "Cafe", "Cafe"])
    }

    @Test("여러 가게가 같이 쓰는 문구는 답해도 다음에 또 묻는다",
        arguments: ["国内加盟店への支払いを受付", "海外加盟店への支払いを受付"])
    func sharedName(name: String) throws {
        var ledger = Ledger()
        let second = make(.payment, 600, name, at(2))
        let third = make(.payment, 700, name, at(3))
        ledger.record(make(.payment, 500, name, at(1)))
        ledger.record(second)
        try ledger.setPurpose("카페", for: second.id)
        ledger.record(third)
        #expect(purposes(ledger) == [nil, "카페", nil])
        #expect(ledger.previousAnswers(for: third.id) == [])
    }

    @Test("답이 여러 개인 이름의 미정 기록은 함께 채우지 않는다")
    func doesNotFillWhenAnswersDiffer() throws {
        var ledger = Ledger()
        let payments = (1...4).map { make(.payment, $0 * 100, "サンプル商店", at($0)) }
        ledger.record(payments[0])
        try ledger.setPurpose("카페", for: payments[0].id)
        ledger.record(payments[1])
        try ledger.setPurpose("마트", for: payments[1].id)
        ledger.record(payments[2])
        ledger.record(payments[3])
        try ledger.setPurpose("마트", for: payments[3].id)
        #expect(purposes(ledger) == ["카페", "마트", nil, "마트"])
    }

    @Test("같은 라멘집도 낮에는 점심 식사, 밤에는 저녁 식사가 된다")
    func mealFollowsTime() throws {
        var ledger = Ledger()
        let lunch = make(.payment, 900, "サンプルラーメン", at(1, 12))
        let dinner = make(.payment, 1_000, "サンプルラーメン", at(2, 20))
        ledger.record(lunch)
        try ledger.setPurpose("점심", for: lunch.id)
        ledger.record(dinner)
        #expect(purposes(ledger) == ["점심 식사", "저녁 식사"])

        // 어느 끼니로 답해도 같은 답이라서 계속 자동으로 기록한다.
        try ledger.setPurpose("저녁", for: dinner.id)
        ledger.record(make(.payment, 800, "サンプルラーメン", at(3, 8)))
        #expect(purposes(ledger) == ["점심 식사", "저녁 식사", "아침 식사"])
    }

    @Test("끼니가 바뀌는 시각",
        arguments: [
            (3, 59, "야식"), (4, 0, "아침 식사"), (9, 59, "아침 식사"), (10, 0, "점심 식사"),
            (15, 59, "점심 식사"), (16, 0, "저녁 식사"), (21, 59, "저녁 식사"),
            (22, 0, "야식"), (0, 0, "야식"),
        ])
    func mealBoundaries(hour: Int, minute: Int, expected: String) throws {
        var ledger = Ledger()
        let payment = make(.payment, 900, "サンプルラーメン", at(1, hour, minute))
        ledger.record(payment)
        try ledger.setPurpose("식사", for: payment.id)
        #expect(purposes(ledger) == [expected])
    }

    @Test("끼니를 뜻하는 답은 모두 식사로 기억한다",
        arguments: ["아침", "점심", "저녁", "야식", "식사", "점심 식사"])
    func mealWords(answer: String) throws {
        var ledger = Ledger()
        let payment = make(.payment, 900, "サンプルラーメン", at(1, 20))
        ledger.record(payment)
        try ledger.setPurpose(answer, for: payment.id)
        #expect(ledger.entries[0].purpose == "식사")
        #expect(purposes(ledger) == ["저녁 식사"])
    }

    @Test("전에 한 답에 식사가 있으면 이번 결제 시각에 맞춰 보여준다")
    func previousMealAnswer() throws {
        var ledger = Ledger()
        let first = make(.payment, 500, "サンプル商店", at(1, 12))
        let second = make(.payment, 600, "サンプル商店", at(2, 12))
        let third = make(.payment, 700, "サンプル商店", at(3, 20))
        ledger.record(first)
        try ledger.setPurpose("점심", for: first.id)
        ledger.record(second)
        try ledger.setPurpose("간식", for: second.id)
        ledger.record(third)
        #expect(ledger.previousAnswers(for: third.id) == ["간식", "저녁 식사"])
    }

    @Test("같은 가게의 답하지 않은 기록도 함께 채운다")
    func fillsUnanswered() throws {
        var ledger = Ledger()
        let second = make(.payment, 600, "카페", at(2))
        ledger.record(make(.payment, 500, "카페", at(1)))
        ledger.record(second)
        ledger.record(make(.payment, 500, "서점", at(2)))
        try ledger.setPurpose("커피", for: second.id)
        #expect(purposes(ledger) == ["커피", "커피", nil])
    }

    @Test("이름을 모르는 가게의 용도는 기억하지 않는다")
    func unnamedStore() throws {
        var ledger = Ledger()
        let first = make(.payment, 500, "", at(1))
        ledger.record(first)
        ledger.record(make(.payment, 600, "", at(1)))
        try ledger.setPurpose("커피", for: first.id)
        ledger.record(make(.payment, 700, "", at(2)))
        #expect(purposes(ledger) == ["커피", nil, nil])
    }

    @Test("이체에도 용도를 적을 수 있지만 기억하지는 않는다")
    func transfers() throws {
        var ledger = Ledger()
        let sent = make(.transferSent, 1_000, "친구", at(1))
        ledger.record(sent)
        try ledger.setPurpose("밥값", for: sent.id)
        ledger.record(make(.transferSent, 2_000, "친구", at(2)))
        ledger.record(make(.payment, 2_000, "친구", at(2)))
        #expect(purposes(ledger) == ["밥값", nil, nil])
    }

    @Test("이체에 끼니로 답하면 보낸 시각과 상관없이 그대로 보여준다")
    func transferMeal() throws {
        var ledger = Ledger()
        let sent = make(.transferSent, 1_000, "친구", at(1, 20))
        ledger.record(sent)
        try ledger.setPurpose("점심", for: sent.id)
        #expect(purposes(ledger) == ["점심"])
    }

    @Test("빈 답장과 환불에는 용도를 적을 수 없다")
    func rejected() throws {
        var ledger = Ledger()
        let payment = make(.payment, 500, "카페", at(1))
        let refund = make(.refund, 500, "카페", at(2))
        ledger.record(payment)
        ledger.record(refund)
        #expect(throws: Ledger.Failure.emptyPurpose) {
            try ledger.setPurpose(" \n", for: payment.id)
        }
        #expect(throws: Ledger.Failure.notAllowed) {
            try ledger.setPurpose("커피", for: refund.id)
        }
        #expect(purposes(ledger) == [nil, nil])
    }

    @Test("용도를 바꿔도 금액 계산은 변하지 않고, 저장했다 읽어도 기억한다")
    func survivesSaving() throws {
        var ledger = Ledger()
        let first = make(.payment, 500, "카페", at(1))
        ledger.record(first)
        let before = ledger.june(1)
        try ledger.setPurpose("커피", for: first.id)
        #expect(ledger.june(1) == before)

        var copy = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        copy.record(make(.payment, 700, "카페", at(2)))
        #expect(purposes(copy) == ["커피", "커피"])

        // 자동으로 채운 것과 직접 답한 것의 구분도 남아 있어야 한다.
        try copy.setPurpose("마트", for: copy.entries[1].id)
        copy = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(copy))
        copy.record(make(.payment, 800, "카페", at(3)))
        #expect(purposes(copy) == ["커피", "마트", nil])
    }
}
