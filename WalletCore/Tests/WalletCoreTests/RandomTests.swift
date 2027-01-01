import Foundation
import Testing

@testable import WalletCore

/// 씨앗이 같으면 늘 같은 순서로 나오는 난수. 실패하면 그 씨앗으로 다시 볼 수 있다.
struct Dice: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        return z ^ (z >> 31)
    }

    mutating func roll(_ range: ClosedRange<Int>) -> Int { Int.random(in: range, using: &self) }
    mutating func chance(_ percent: Int) -> Bool { roll(1...100) <= percent }
}

private let japan = TimeZone(secondsFromGMT: 9 * 3600)!
private let months = [Day(2026, 10, 1)!, Day(2026, 11, 1)!, Day(2026, 12, 1)!]

private func date(_ day: Day, minute: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = japan
    return calendar.date(
        from: DateComponents(
            year: day.year, month: day.month, day: day.day, hour: minute / 60, minute: minute % 60))!
}

/// `Ledger`와 다른 방법으로 센다. 날마다의 지출을 바로 알 수 있게 결제마다 필요한 것만 적어 둔다.
private struct Notebook {
    struct Payment {
        var amount: Int
        var time: Date
        var day: Day
        var number: String?
    }
    struct Refund {
        let amount: Int
        let time: Date
        var payment: UUID?
    }
    struct Transfer {
        let amount: Int
        let day: Day
        let isSent: Bool
        var counts = false
    }

    var payments: [UUID: Payment] = [:]
    var refunds: [UUID: Refund] = [:]
    var transfers: [UUID: Transfer] = [:]

    func refunded(_ id: UUID, except refund: UUID? = nil) -> Int {
        refunds.filter { $0.value.payment == id && $0.key != refund }.values
            .reduce(0) { $0 + $1.amount }
    }

    /// 그 달 1일부터 말일까지 하루하루 쓴 돈.
    func daily(_ month: Day) -> [Int] {
        var days = Array(repeating: 0, count: month.daysInMonth)
        for payment in payments.values where payment.day.isSameMonth(as: month) {
            days[payment.day.day - 1] += payment.amount
        }
        for refund in refunds.values {
            guard let day = refund.payment.flatMap({ payments[$0]?.day }),
                day.isSameMonth(as: month)
            else { continue }
            days[day.day - 1] -= refund.amount
        }
        for transfer in transfers.values
        where transfer.counts && transfer.day.isSameMonth(as: month) {
            days[transfer.day.day - 1] += transfer.isSent ? transfer.amount : -transfer.amount
        }
        return days
    }
}

/// 무작위로 기록하고, 고치고, 지우고, 환불하고, 이체를 넣고 뺀다.
private struct Player {
    var dice: Dice
    var ledger = Ledger()
    var book = Notebook()
    private var count = 0

    init(seed: UInt64) { dice = Dice(state: seed) }

    mutating func pick<Value>(_ values: [UUID: Value]) -> UUID? {
        // 사전의 순서는 켤 때마다 달라서, 씨앗만으로 같은 순서가 되게 기록한 순서로 고른다.
        ledger.entries.map(\.id).filter { values[$0] != nil }.randomElement(using: &dice)
    }

    mutating func someDay() -> Day {
        let month = months[dice.roll(0...2)]
        return Day(month.year, month.month, dice.roll(1...month.daysInMonth))!
    }

    mutating func play() throws {
        count += 1
        switch dice.roll(1...100) {
        case ...30: try enter()
        case ...45: recordPayment()
        case ...60: recordRefund()
        case ...68: try transfer()
        case ...84: try edit()
        case ...92: try delete()
        default: try moveRefund()
        }
    }

    private mutating func enter() throws {
        let day = someDay()
        let time = date(day, minute: dice.roll(0...1439))
        let amount = dice.roll(1...20_000)
        let purpose = ["", "카페", "점심", "장보기", "책"][dice.roll(0...4)]
        let result = try ledger.enterPayment(
            amount: amount, method: .cash, purpose: purpose, occurredAt: time, timeZone: japan,
            isSeparate: true)
        #expect(result == .saved)
        book.payments[ledger.entries.last!.id] = .init(amount: amount, time: time, day: day)
    }

    private mutating func recordPayment() {
        let day = someDay()
        let time = date(day, minute: dice.roll(0...1439))
        let amount = dice.roll(1...20_000)
        let new = Transaction(
            kind: .payment, method: .payPay, amount: amount, name: "가게 \(dice.roll(1...6))",
            occurredAt: time, timeZone: japan, number: "p\(count)")!
        #expect(ledger.record(new) == .saved(.recorded))
        book.payments[new.id] = .init(amount: amount, time: time, day: day, number: "p\(count)")
    }

    /// 번호로 원래 결제를 찾는 환불. 남은 금액보다 많이 돌려받을 수는 없다.
    private mutating func recordRefund() {
        guard let id = pick(book.payments.filter { $0.value.number != nil }) else { return }
        let payment = book.payments[id]!
        let left = payment.amount - book.refunded(id)
        guard left > 0 else { return }
        let amount = dice.chance(30) ? left : dice.roll(1...left)
        let time = payment.time.addingTimeInterval(Double(dice.roll(0...40) * 86_400))
        let new = Transaction(
            kind: .refund, method: .payPay, amount: amount, name: "가게", occurredAt: time,
            timeZone: japan, number: "r\(count)", refundedPaymentNumber: payment.number)!
        #expect(ledger.record(new) == .saved(.refunded(payment: id)))
        book.refunds[new.id] = .init(amount: amount, time: time, payment: id)
    }

    private mutating func transfer() throws {
        if dice.chance(50), let id = pick(book.transfers) {
            let counts = dice.chance(50)
            try ledger.setTransferCounts(counts, for: id)
            book.transfers[id]!.counts = counts
            return
        }
        let day = someDay()
        let isSent = dice.chance(50)
        let amount = dice.roll(1...9_000)
        let new = Transaction(
            kind: isSent ? .transferSent : .transferReceived, method: .payPay, amount: amount,
            name: "친구", occurredAt: date(day, minute: 600), timeZone: japan, number: "t\(count)")!
        ledger.record(new)
        book.transfers[new.id] = .init(amount: amount, day: day, isSent: isSent)
    }

    private mutating func edit() throws {
        guard let id = pick(book.payments) else { return }
        let old = book.payments[id]!
        let amount = dice.roll(1...20_000)
        let day = dice.chance(50) ? someDay() : nil
        let time = day.map { date($0, minute: 720) }
        let refunds = book.refunds.values.filter { $0.payment == id }
        let isAllowed =
            book.refunded(id) <= amount && refunds.allSatisfy { $0.time >= time ?? old.time }
        let before = ledger
        do {
            try ledger.editPayment(
                id, amount: amount, method: .other, purpose: "선물", occurredAt: time,
                timeZone: japan)
            #expect(isAllowed)
            book.payments[id]!.amount = amount
            if let day, let time { (book.payments[id]!.day, book.payments[id]!.time) = (day, time) }
        } catch {
            #expect(!isAllowed)
            #expect(ledger == before, "실패했는데 장부가 바뀌었다")
        }
    }

    private mutating func delete() throws {
        guard let id = pick(book.payments) else { return }
        let before = ledger
        let deletion = try ledger.deletePayment(id)
        var undone = ledger
        try undone.restore(deletion)
        #expect(undone == before, "되돌렸는데 장부가 다르다")
        book.payments[id] = nil
        for refund in book.refunds.keys where book.refunds[refund]!.payment == id {
            book.refunds[refund]!.payment = nil
        }
    }

    private mutating func moveRefund() throws {
        guard let id = pick(book.refunds), let target = pick(book.payments) else { return }
        let refund = book.refunds[id]!
        let payment = book.payments[target]!
        let left = payment.amount - book.refunded(target, except: id)
        let isAllowed = payment.time <= refund.time && refund.amount <= left
        #expect(ledger.refundCandidates(for: id).contains { $0.id == target } == isAllowed)
        do {
            try ledger.applyRefund(id, to: target)
            #expect(isAllowed)
            book.refunds[id]!.payment = target
        } catch {
            #expect(!isAllowed)
        }
    }
}

@Suite("무작위로 오래 써 보기")
struct RandomTests {
    @Test("날마다 쓴 돈, 오늘 몫, 미리보기, 분석이 따로 센 것과 같다", arguments: 1...150)
    func sameAsNotebook(seed: Int) throws {
        var player = Player(seed: UInt64(seed))
        for turn in 1...80 {
            try player.play()
            guard turn % 4 == 0 else { continue }
            let (ledger, book) = (player.ledger, player.book)
            for month in months {
                #expect(ledger.history(ofMonth: month).daily == book.daily(month))
            }

            let today = player.someDay()
            let budget = player.dice.roll(1...300_000)
            let daily = book.daily(today)
            let before = daily.prefix(today.day - 1).reduce(0, +)
            let status = ledger.budgetStatus(monthlyBudget: budget, today: today)
            #expect(status.spentToday == daily[today.day - 1])
            #expect(status.spentThisMonth == before + daily[today.day - 1])
            // 남은 날에 오늘 몫을 똑같이 써도 생활비를 넘지 않고, 버린 나머지는 남은 날 수보다 작다.
            let left = max(0, budget - before)
            let total = status.todayShare * today.daysLeftInMonth
            #expect(total <= left && left - total < today.daysLeftInMonth)

            // 미리 본 것과 진짜로 적은 것이 같다.
            let price = player.dice.roll(1...30_000)
            let preview = ledger.preview(price: price, monthlyBudget: budget, today: today)
            var bought = ledger
            _ = try bought.enterPayment(
                amount: price, method: .payPay, purpose: "", occurredAt: date(today, minute: 1),
                timeZone: japan, isSeparate: true)
            #expect(
                preview.afterBuying == bought.budgetStatus(monthlyBudget: budget, today: today))
            if today.daysLeftInMonth > 1 {
                let tomorrow = Day(today.year, today.month, today.day + 1)!
                let next = bought.budgetStatus(monthlyBudget: budget, today: tomorrow)
                #expect(preview.tomorrowShare == next.todayShare)
            }
        }
        let saved = try JSONEncoder().encode(player.ledger)
        #expect(try JSONDecoder().decode(Ledger.self, from: saved) == player.ledger)
    }

    @Test("분석의 용도별 금액을 다 더하면 그 달에 쓴 돈이다", arguments: 1...60)
    func analysisAddsUp(seed: Int) throws {
        var player = Player(seed: UInt64(1_000 + seed))
        for _ in 1...120 { try player.play() }
        let book = player.book
        var plan = BudgetPlan()
        plan.setMonthly(player.dice.roll(10_000...300_000), today: months[0])
        let today = Day(2026, 12, 31)!
        for month in months {
            let analysis = player.ledger.analysis(ofMonth: month, today: today, plan: plan)
            let payments = book.payments.filter { $0.value.day.isSameMonth(as: month) }
                .map { $0.value.amount - book.refunded($0.key) }
            let sent = book.transfers.values.filter {
                $0.isSent && $0.counts && $0.day.isSameMonth(as: month)
            }.map(\.amount)
            let used = (payments + sent).filter { $0 > 0 }
            #expect(
                analysis.uses.reduce(0) { $0 + $1.amount } + (analysis.rest?.amount ?? 0)
                    == used.reduce(0, +))
            #expect(analysis.uses.map(\.amount) == analysis.uses.map(\.amount).sorted(by: >))
            #expect(analysis.uses.count <= 5)

            // 하루 몫을 지킨 날을 하루씩 다시 센다.
            guard month != months[2], let kept = analysis.kept else { continue }
            let budget = plan.monthlyAmount(on: month)!
            let daily = book.daily(month)
            let days = (1...month.daysInMonth).filter { day in
                let before = daily.prefix(day - 1).reduce(0, +)
                let share = max(0, budget - before) / (month.daysInMonth - day + 1)
                return daily[day - 1] <= share
            }
            #expect(kept == .init(days: days.count, total: month.daysInMonth))
        }
    }

    @Test("통화를 바꿔도 적은 금액은 그대로고, 엔으로 돌아오면 처음과 같다", arguments: 1...60)
    func currencies(seed: Int) throws {
        var dice = Dice(state: UInt64(5_000 + seed))
        var rates = ExchangeRates()
        let yen: [Currency: Decimal] = [
            .yen: 1, .won: Decimal(string: "0.1217")!, .dollar: Decimal(string: "156.83")!,
            .yuan: Decimal(string: "22.041")!,
        ]
        for day in 1...31 {
            for from in Currency.allCases {
                for to in Currency.allCases where from != to {
                    let day = Day(2026, 12, day)!
                    rates.add(
                        ExchangeRate(from: from, to: to, value: yen[from]! / yen[to]!, day: day)!,
                        for: day)
                }
            }
        }
        var ledger = Ledger()
        for _ in 1...40 {
            let currency = Currency.allCases[dice.roll(0...3)]
            _ = try ledger.enterPayment(
                amount: dice.roll(1...50_000), method: .other, purpose: "",
                occurredAt: date(Day(2026, 12, dice.roll(1...31))!, minute: dice.roll(0...1439)),
                timeZone: japan, isSeparate: true, currency: currency, rates: rates)
        }
        let original = ledger
        for currency in [Currency.won, .dollar, .yuan, .yen] {
            ledger.changeCurrency(to: currency, rates: rates)
            #expect(ledger.ratesNeeded.isEmpty)
            #expect(ledger.entries.map(\.transaction) == original.entries.map(\.transaction))
            #expect(ledger.entries.allSatisfy { ($0.booked ?? 0) > 0 })
            let total = ledger.history(ofMonth: months[2]).total
            #expect(total == ledger.entries.reduce(0) { $0 + $1.booked! })
        }
        #expect(ledger == original)
    }

    @Test("앱이 알려준 만큼 날마다 다 써도 목표를 제때 다 모은다", arguments: 1...80)
    func goalIsReached(seed: Int) throws {
        var dice = Dice(state: UInt64(9_000 + seed))
        var today = Day(2026, dice.roll(1...12), dice.roll(1...28))!
        var plan = BudgetPlan()
        let monthly = dice.roll(20_000...200_000)
        plan.setMonthly(monthly, today: today)
        if dice.chance(50) { plan.setFirstMonth(dice.roll(5_000...200_000), today: today) }
        var ledger = Ledger()
        func spend(_ amount: Int) throws {
            guard amount > 0 else { return }
            _ = try ledger.enterPayment(
                amount: amount, method: .cash, purpose: "",
                occurredAt: date(today, minute: dice.roll(0...1439)), timeZone: japan,
                isSeparate: true)
        }
        try spend(dice.roll(0...3_000))
        let goal = Goal(
            name: "여행", amount: dice.roll(1_000...400_000), start: today,
            until: today.adding(months: dice.roll(0...5)))!
        // 다음 달부터의 생활비로 모을 수 없는 목표는 약속할 수 없다.
        guard plan.canSet(goal, in: ledger, today: today),
            plan.progress(of: goal, in: ledger, today: today)!.toSaveThisMonth <= monthly
        else { return }
        plan.setGoal(goal)

        while today < goal.until.nextMonth {
            let progress = plan.goalProgress(in: ledger, today: today)!
            #expect(!progress.exceedsBudget && !progress.isLate)
            let period = plan.period(on: today)!
            let status = ledger.budgetStatus(
                monthlyBudget: period.amount, today: today, since: period.start,
                reserve: progress.toSaveThisMonth)
            try spend(status.leftToday)
            today =
                today == today.lastOfMonth
                ? today.nextMonth : Day(today.year, today.month, today.day + 1)!
        }
        let end = plan.goalProgress(in: ledger, today: today)!
        #expect(end.left == 0 && !end.isLate && end.percent == 100)
        // 필요한 것보다 많이 아끼게 하지도 않는다. 달마다 올림한 만큼만 더 모인다.
        #expect(end.saved - goal.amount <= goal.start.months(until: goal.until) + 1)
    }

    @Test("인터넷 없이 적었다가 나중에 환율을 받아도, 처음부터 받았을 때와 같다", arguments: 1...60)
    func offline(seed: Int) throws {
        var dice = Dice(state: UInt64(13_000 + seed))
        var known = ExchangeRates()
        for currency in [Currency.won, .dollar, .yuan] {
            for day in 1...31 {
                let day = Day(2026, 12, day)!
                let value = Decimal(dice.roll(1...200_000)) / 1_000
                known.add(
                    ExchangeRate(from: currency, to: .yen, value: value, day: day)!, for: day)
            }
        }
        // 가장 최근 것 하나만 받아 둔 통화도 있고, 하나도 없는 통화도 있다.
        var few = ExchangeRates()
        for currency in [Currency.won, .dollar] where dice.chance(70) {
            let day = Day(2026, 12, dice.roll(1...31))!
            few.add(known.rate(from: currency, to: .yen, on: day)!.rate, for: day)
        }
        var online = Ledger()
        var offline = Ledger()
        for _ in 1...30 {
            let payment = Transaction(
                kind: .payment, method: .other, amount: dice.roll(1...90_000),
                currency: Currency.allCases[dice.roll(0...3)], name: "",
                occurredAt: date(Day(2026, 12, dice.roll(1...31))!, minute: dice.roll(0...1439)),
                timeZone: japan)!
            online.record(payment, rates: known)
            offline.record(payment, rates: few)
        }
        #expect(online.ratesNeeded.isEmpty)
        #expect(known.missing(offline.ratesNeeded).isEmpty)
        offline.settle(with: known)
        #expect(offline == online)
        // 한 번 넣은 뒤에는 다른 환율이 와도 그대로다.
        var other = ExchangeRates()
        for request in online.entries.map(\.transaction) where request.currency != .yen {
            other.add(
                ExchangeRate(from: request.currency, to: .yen, value: 7, day: request.day)!,
                for: request.day)
        }
        offline.settle(with: other)
        #expect(offline == online)
    }

    @Test("숫자판을 아무렇게나 눌러도 보이는 숫자와 금액이 맞는다", arguments: 1...100)
    func keypad(seed: Int) {
        var dice = Dice(state: UInt64(17_000 + seed))
        var input = AmountInput(Currency.allCases[dice.roll(0...3)])
        for _ in 1...200 {
            switch dice.roll(1...20) {
            case ...12: input.press(.digit(dice.roll(0...9)))
            case 13: input.press(.doubleZero)
            case 14...15: input.press(.point)
            case 16...19: input.press(.delete)
            default: input.change(to: Currency.allCases[dice.roll(0...3)])
            }
            let decimals = input.currency.decimals
            #expect((0...9_999_999).contains(input.whole))
            #expect((input.fraction ?? "").count <= decimals)
            #expect(decimals > 0 || input.fraction == nil)
            // 눈에 보이는 글자를 그대로 읽은 것과 같은 금액이어야 한다.
            let shown = Decimal(
                string: "\(input.whole).\(input.fraction ?? "")0",
                locale: Locale(identifier: "en_US_POSIX"))!
            let unit = decimals == 0 ? 1 : 100
            #expect(shown * Decimal(unit) == Decimal(input.amount))
            #expect(AmountInput(input.money).amount == input.amount)
        }
    }

    @Test("중복은 SPEC 5번의 표대로만 판단하고, 답하기 전에는 예산에 넣지 않는다", arguments: 1...100)
    func duplicates(seed: Int) throws {
        var dice = Dice(state: UInt64(21_000 + seed))
        let start = date(Day(2026, 12, 13)!, minute: 600)
        var ledger = Ledger()
        for _ in 1...60 {
            let kind = dice.chance(80) ? Transaction.Kind.payment : .transferSent
            let new = Transaction(
                kind: kind, method: .payPay, amount: dice.roll(1...2) * 100,
                name: ["가", "나", ""][dice.roll(0...2)],
                occurredAt: start.addingTimeInterval(Double(dice.roll(0...40) * 60)),
                timeZone: japan, number: dice.chance(50) ? "n\(dice.roll(1...12))" : nil)!
            let before = ledger
            let same = ledger.entries.map(\.transaction).filter { $0.kind == kind }
            let sameNumber = same.filter { $0.number != nil && $0.number == new.number }
            let isNear = same.contains {
                ($0.number == nil || new.number == nil) && $0.name == new.name
                    && $0.amount == new.amount
                    && abs($0.occurredAt.timeIntervalSince(new.occurredAt)) <= 300
            }
            let result = ledger.record(new)
            if sameNumber.contains(where: { $0.amount == new.amount }) {
                guard case .alreadyRecorded = result else {
                    Issue.record("번호와 금액이 같은데 저장했다")
                    continue
                }
                #expect(ledger == before)
            } else if !sameNumber.isEmpty || isNear {
                guard case .saved(.askingDuplicate) = result else {
                    Issue.record("묻지 않고 \(result)")
                    continue
                }
                #expect(ledger.spent(on: new.day) == before.spent(on: new.day))
                if dice.chance(30) { try ledger.confirmSeparate(new.id) }
                if dice.chance(30) { try? ledger.confirmDuplicate(new.id) }
            } else {
                #expect(result == .saved(.recorded))
            }
        }
        let counted = ledger.entries.filter {
            $0.transaction.kind == .payment && $0.state == .recorded
        }
        #expect(
            ledger.spent(on: Day(2026, 12, 13)!)
                == counted.reduce(0) { $0 + $1.transaction.amount })
    }

    @Test("알림이 어디서 잘려도 금액을 잘못 읽지 않는다", arguments: [5, 980, 2_480, 1_234_567])
    func cutNotification(amount: Int) {
        var digits = String(amount)
        var groups: [String] = []
        while !digits.isEmpty {
            groups.insert(String(digits.suffix(3)), at: 0)
            digits = String(digits.dropLast(3))
        }
        // 문장 모양만 실제 알림과 같다.
        let body =
            "取引が完了しました。\n金額：\(groups.joined(separator: ",")) 円\n"
            + "取引番号：01234567890123456789\n店舗名：サンプル商店"
        func check(_ text: String) {
            let reading = PayPayNotification.read(
                text, receivedAt: Date(timeIntervalSince1970: 1_767_193_200), timeZone: japan)
            guard case .transaction(let found) = reading else { return }
            #expect(found.amount == amount, "\(text)")
        }
        for count in 0...body.count {
            check(String(body.prefix(count)))
            check(String(body.suffix(count)))
        }
        let lines = body.split(separator: "\n").map(String.init)
        for skipped in lines.indices {
            check(lines.enumerated().filter { $0.offset != skipped }.map(\.element)
                .joined(separator: "\n"))
        }
    }

    @Test("생활비를 여러 번 바꿔도 달마다 그때 정한 금액이고, 통화를 바꿔도 달마다 그대로 옮긴다", arguments: 1...100)
    func monthlyBudgets(seed: Int) throws {
        var dice = Dice(state: UInt64(25_000 + seed))
        var plan = BudgetPlan()
        var month = Day(2026, dice.roll(1...12), 1)!
        var today = month
        var expected: [(month: Day, amount: Int?)] = []
        for _ in 1...dice.roll(2...20) {
            today = Day(month.year, month.month, dice.roll(1...month.daysInMonth))!
            for _ in 0..<dice.roll(0...2) { plan.setMonthly(dice.roll(1...300_000), today: today) }
            // 이 달에 바꾼 것은 이 달부터만 바뀐다.
            expected.append((month, plan.monthlyAmount(on: month.lastOfMonth)))
            for (month, amount) in expected {
                #expect(plan.monthlyAmount(on: month) == amount)
                #expect(plan.monthlyAmount(on: month.lastOfMonth) == amount)
            }
            month = month.nextMonth
        }
        var rates = ExchangeRates()
        for request in plan.ratesNeeded(toChangeTo: .won, today: today) {
            let value = Decimal(request.day.month)
            rates.add(
                ExchangeRate(from: .yen, to: .won, value: value, day: request.day)!,
                for: request.day)
        }
        try plan.changeCurrency(to: .won, today: today, rates: rates)
        for (month, amount) in expected {
            #expect(plan.monthlyAmount(on: month) == amount.map { $0 * month.month })
        }
    }
}
