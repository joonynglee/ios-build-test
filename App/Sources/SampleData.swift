#if DEBUG
    import Foundation
    import WalletCore

    /// 지어낸 예시. docs/screens의 그림과 같은 숫자다. 화면을 찍고 테스트할 때만 쓴다.
    ///
    /// 앱을 켤 때 `-sample dust`처럼 넘겨야만 나온다. 저장소를 열지 않으므로 진짜 기록과 섞이지 않는다.
    /// 배포용(Release) 빌드에는 이 파일이 들어가지 않는다.
    @MainActor
    enum SampleData {
        private static let timeZone = TimeZone(secondsFromGMT: 9 * 3600)!

        /// `-sample`이 없으면 `nil`. 캐릭터는 그 단계의 첫 번째 대사를 말하며 시작한다.
        static func launch() -> (WalletModel, ScenePlayer, Opening)? {
            guard let name = UserDefaults.standard.string(forKey: "sample") else { return nil }
            let model = Self.model(name)
            let opening = Self.opening(currency: model.currency)
            let price = opening.cover == .beforeBuy ? opening.amount?.money : nil
            let shown = UserDefaults.standard.integer(forKey: "shown")
            let shape =
                price.map { model.shapeAfterBuying(price: $0) }
                ?? WalletShape.allCases.first { $0.stage == shown } ?? model.shape
            let line = model.companion.lines(shape).first ?? ""
            let player = ScenePlayer(companion: model.companion, shape: shape, line: line)
            return (model, player, opening)
        }

        /// `-open buy|add|history|settings|budget|goal|newgoal|startday|recurring|pick`로 화면을 열고, `-amount 1600`으로 금액을 미리 넣는다.
        /// `-currency KRW`면 그 금액의 통화를 바꾼다. 달러와 위안은 `-amount 12.50`도 된다.
        /// `-bottom YES`면 홈을 끝까지 내리고, `-list YES`나 `-report YES`면 내역을 목록이나 분석으로 연다.
        /// `-pick god`이면 캐릭터 고르기에서 질러를 골라 둔다.
        /// `-ago 1`이면 내역에서 지난달을 연다.
        /// `-shown 1`이면 앱을 끄기 전에 홈에서 1단계를 본 것처럼 시작한다.
        private static func opening(currency: Currency) -> Opening {
            let options = UserDefaults.standard
            var opening = Opening()
            switch options.string(forKey: "open") {
            case "buy": opening.cover = .beforeBuy
            case "add": opening.cover = .addPayment
            case "history": opening.screen = .history
            case "settings": opening.screen = .settings
            case "goal": opening.showsGoal = true
            case "newgoal": opening.createsGoal = true
            case "pick": opening.picksCompanion = true
            case "startday":
                opening.screen = .settings
                opening.picksStartDay = true
            case "recurring":
                opening.screen = .settings
                opening.showsRecurring = true
            case "missing":
                opening.screen = .settings
                opening.findsMissing = true
            case "budget":
                opening.screen = .settings
                opening.budgetEdit = .monthly
            default: break
            }
            let picked = options.string(forKey: "currency").flatMap(Currency.init(rawValue:))
            let keys = options.string(forKey: "amount")
            if picked != nil || keys != nil {
                var amount = AmountInput(picked ?? currency)
                for key in keys ?? "" {
                    if let digit = key.wholeNumberValue { amount.press(.digit(digit)) }
                    if key == "." { amount.press(.point) }
                }
                opening.amount = amount
            }
            opening.companion = options.string(forKey: "pick").flatMap(Companion.init(rawValue:))
            opening.isAtBottom = options.bool(forKey: "bottom")
            if options.bool(forKey: "list") { opening.history = .list }
            if options.bool(forKey: "report") { opening.history = .report }
            opening.monthsAgo = options.integer(forKey: "ago")
            return opening
        }

        private static func model(_ name: String) -> WalletModel {
            switch name {
            case "dust": model(.dust, paymentsToday: 3)
            case "history": model(.dust, paymentsToday: 2, hasNovember: true)
            case "report": model(.bulk, paymentsToday: 2, hasNovember: true, hasOctober: true)
            case "godreport": model(.god, paymentsToday: 2, hasNovember: true, hasOctober: true)
            case "first": model(nil, monthlyBudget: nil, paymentsToday: 0, isEmpty: true)
            case "empty": model(.bulk, paymentsToday: 0, isEmpty: true)
            case "currency": model(.dust, paymentsToday: 0, hasNovember: true, hasWonBook: true)
            case "won":
                model(
                    .dust, paymentsToday: 0, hasNovember: true, hasWonBook: true, base: .won)
            case "goal": model(.bulk, paymentsToday: 2, hasNovember: true, goal: (60_000, 2027, 3))
            case "goallate":
                model(.dust, paymentsToday: 1, hasNovember: true, goal: (60_000, 2026, 11))
            case "goaldone":
                model(.god, paymentsToday: 1, hasNovember: true, goal: (20_000, 2027, 3))
            case "payday": model(.dust, paymentsToday: 1, hasNovember: true, startDay: 25, hasRecurring: true)
            case "over": model(.god, paymentsToday: 4)
            case "buy": model(.bulk, paymentsToday: 1)
            case "secondday": model(.bulk, paymentsToday: 2, today: 2, isEmpty: true)
            case "lastweek": model(.dust, paymentsToday: 2, today: 25)
            case "lastday": model(.bulk, paymentsToday: 1, today: 31)
            case "nobudget": model(.bulk, monthlyBudget: nil, paymentsToday: 0)
            case "bulkstart": model(.bulk, paymentsToday: 0)
            case "godstart": model(.god, paymentsToday: 0)
            default: model(.bulk, paymentsToday: 2)
            }
        }

        private typealias Payment = (
            amount: Int, name: String, purpose: String?, hour: Int, minute: Int
        )

        private static let today: [Payment] = [
            (900, "역 앞 편의점", "간식", 8, 12),
            (680, "골목 커피", "카페", 10, 40),
            (980, "라멘집", nil, 12, 35),  // 어제 답한 것을 기억해 "점심 식사"가 된다.
            (620, "서점", nil, 17, 20),
        ]

        private static func model(
            _ companion: Companion?, monthlyBudget: Int? = 90_000, paymentsToday: Int,
            today date: Int = 13, hasNovember: Bool = false,
            hasOctober: Bool = false, isEmpty: Bool = false, hasWonBook: Bool = false,
            base: Currency = .yen, goal: (amount: Int, year: Int, month: Int)? = nil,
            startDay: Int = 1, hasRecurring: Bool = false
        ) -> WalletModel {
            let now = time(day: date, hour: 14, minute: 20)
            let today = Day(now, in: timeZone)
            var ledger = Ledger()
            // docs/screens/next의 목표 그림. 10월에 11,200엔, 11월에 12,200엔을 남겼다.
            let firstMonth = goal != nil || hasOctober ? 10 : hasNovember ? 11 : 12
            if hasNovember {
                payMonths(from: firstMonth, in: &ledger)
            } else if !isEmpty {
                // 1일부터 11일까지. 12일의 2,460엔과 합쳐 33,000엔이다.
                let earlier = [
                    2_860, 1_300, 2_360, 790, 8_060, 2_910, 3_700, 500, 4_200, 1_460, 2_400,
                ]
                for (index, amount) in earlier.enumerated() {
                    pay((amount, "동네 마트", "장보기", 18, 30), on: index + 1, in: &ledger)
                }
                pay((980, "라멘집", "점심", 12, 20), on: 12, in: &ledger)
                pay((1_480, "드러그스토어", "생필품", 19, 5), on: 12, in: &ledger)
            }

            // 말일에도 오늘 몫이 3,000엔이 되게 한다.
            if date == 31 { pay((54_000, "가전 매장", "세탁기", 15, 0), on: 20, in: &ledger) }

            for payment in Self.today.prefix(paymentsToday) { pay(payment, on: date, in: &ledger) }

            // docs/screens/next의 통화 그림. 15,000원은 1,830엔이다.
            var rates = ExchangeRates()
            if UserDefaults.standard.string(forKey: "rates") != "none" {
                add(
                    Set(Currency.allCases.map { RateRequest(from: $0, to: .yen, day: today) }),
                    to: &rates)
            }
            if hasWonBook {
                pay(Self.today[1], on: date, in: &ledger)
                let book = Transaction(
                    kind: .payment, method: .other, amount: 15_000, currency: .won,
                    name: "한국 온라인 서점", occurredAt: time(day: date, hour: 13, minute: 5),
                    timeZone: timeZone)!
                ledger.record(book, rates: rates)
                try! ledger.setPurpose("책", for: book.id)
            }

            var plan = BudgetPlan()
            if let monthlyBudget {
                let start = Day(2026, firstMonth, 1)!
                plan.setStartDay(startDay, in: Ledger(), today: start)
                plan.setMonthly(monthlyBudget, today: start)
                plan.setGoal(
                    goal.flatMap {
                        Goal(
                            name: "오사카 여행", amount: $0.amount, start: start,
                            until: Day($0.year, $0.month, 1)!)
                    })
            }
            if hasRecurring {
                let start = Day(2026, 12, 1)!
                for (name, amount, day, isInBudget) in [
                    ("영상 구독", 1_490, 5, true), ("음악", 1_080, 20, true), ("휴대폰 요금", 2_980, 10, false),
                ] {
                    plan.setRecurring(
                        RecurringPayment(
                            name: name, money: Money(amount, .yen), day: day,
                            isInBudget: isInBudget, today: start)!)
                }
                plan.payRecurring(into: &ledger, today: today, timeZone: timeZone)
            }
            if base != .yen {
                add(
                    ledger.ratesNeeded(toChangeTo: base)
                        .union(plan.ratesNeeded(toChangeTo: base, today: today)), to: &rates)
                ledger.changeCurrency(to: base, rates: rates)
                try! plan.changeCurrency(to: base, today: today, rates: rates)
            }
            return WalletModel(
                ledger: ledger, plan: plan, rates: rates, companion: companion, store: nil,
                rateSource: rateSource ?? sampleRates,
                clock: { (now, timeZone) })
        }

        // MARK: 환율

        /// `-rates sample`이면 지어낸 환율을, `-rates none`이면 인터넷이 끊긴 것처럼 실패를 준다.
        /// 넘기지 않으면 `nil`이고, 예시가 아닌 앱은 진짜로 받아온다.
        static var rateSource: RateService.Source? {
            switch UserDefaults.standard.string(forKey: "rates") {
            case "sample": sampleRates
            case "none": noInternet
            default: nil
            }
        }

        private static let noInternet: RateService.Source = { _ in
            throw URLError(.notConnectedToInternet)
        }

        /// 진짜 답과 같은 모양이고 숫자만 지어낸 것이다. 날마다 같다.
        private static let sampleRates: RateService.Source = { query in
            let value = yen(query.from) / yen(query.to)
            let rows = query.days.map {
                String(format: "%04d-%02d-%02d", $0.year, $0.month, $0.day)
                    + ",\(query.from.rawValue),\(query.to.rawValue),\(value)"
            }
            return (["date,base,quote,rate"] + rows).joined(separator: "\n")
        }

        /// 하나가 몇 엔인지. docs/design.md 13장의 예시.
        nonisolated private static func yen(_ currency: Currency) -> Decimal {
            switch currency {
            case .yen: 1
            case .won: Decimal(string: "0.122")!
            case .dollar: Decimal(string: "162.7")!
            case .yuan: Decimal(string: "24.4")!
            }
        }

        private static func add(_ requests: Set<RateRequest>, to rates: inout ExchangeRates) {
            for request in requests {
                let value = yen(request.from) / yen(request.to)
                if let rate = ExchangeRate(
                    from: request.from, to: request.to, value: value, day: request.day)
                {
                    rates.add(rate, for: request.day)
                }
            }
        }

        // MARK: 기록

        private static func time(month: Int = 12, day: Int, hour: Int, minute: Int) -> Date {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            return calendar.date(
                from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
        }

        /// `SampleMonths`의 결제를 `first`월부터 모두 적는다.
        private static func payMonths(from first: Int, in ledger: inout Ledger) {
            let line = /(\d+)-(\d+) (\d+):(\d+) (\d+) (.+) \| (.+)/
            for text in SampleMonths.text.split(separator: "\n") {
                let row = try! line.wholeMatch(in: text)!.output
                guard let month = Int(row.1), month >= first else { continue }
                pay(
                    (Int(row.5)!, String(row.7), String(row.6), Int(row.3)!, Int(row.4)!),
                    on: Int(row.2)!, month: month, in: &ledger)
            }
        }

        /// `-savepicture 경로`면 "금액 빼고 공유"가 내보내는 그림을 그대로 저장한다. 시뮬레이터에서만 쓴다.
        static func save(_ picture: SharedPicture) {
            guard let path = UserDefaults.standard.string(forKey: "savepicture") else { return }
            try! picture.png().write(to: URL(filePath: path))
        }

        private static func pay(
            _ payment: Payment, on day: Int, month: Int = 12, in ledger: inout Ledger
        ) {
            let transaction = Transaction(
                kind: .payment, method: .payPay, amount: payment.amount, name: payment.name,
                occurredAt: time(month: month, day: day, hour: payment.hour, minute: payment.minute),
                timeZone: timeZone)!
            ledger.record(transaction)
            if let purpose = payment.purpose { try! ledger.setPurpose(purpose, for: transaction.id) }
        }
    }
#endif
