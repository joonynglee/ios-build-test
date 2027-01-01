import SwiftUI
import WalletCore

/// 내역에서 그래프 아래에 보여줄 것.
enum HistoryMode: String, CaseIterable { case calendar = "달력", list = "목록", report = "분석" }

/// 내역. 생활비 기간(처음에는 한 달)을 옮기며 합계, 하루하루 막대그래프를 보고, 그 아래에서 달력, 목록, 분석을 바꿔 본다.
struct HistoryView: View {
    let model: WalletModel
    let player: ScenePlayer
    private let isAtBottom: Bool

    /// 옮겨 간 기간의 하루. 이번 기간이면 `nil`이라, 기간이 바뀌어도 이번 기간을 보여준다.
    @State private var picked: Day?
    @State private var mode: HistoryMode
    @State private var openedDay: OpenedDay?
    @State private var record: Ledger.Entry?
    @State private var isAdding = false
    /// 아래로 내려서 위의 카드가 한 줄로 줄었는지.
    @State private var isSmall = false
    @State private var smallCardHeight = Size.smallCard

    init(model: WalletModel, player: ScenePlayer, opening: Opening) {
        self.model = model
        self.player = player
        isAtBottom = opening.isAtBottom
        _mode = State(initialValue: opening.history)
        if opening.monthsAgo > 0 {
            _picked = State(
                initialValue: (0..<opening.monthsAgo).reduce(model.today) { day, _ in
                    model.plan.cycle(on: day).start.yesterday
                })
        }
    }

    private var cycle: Cycle {
        model.plan.cycle(on: min(max(picked ?? model.today, model.firstCycle.start), model.today))
    }

    private var isNow: Bool { cycle.contains(model.today) }

    /// 이번 카드 뒤에 겹쳐 보여줄 지난 기간. 오래된 것이 먼저다.
    private var earlier: [Cycle] {
        var found: [Cycle] = []
        var next = cycle
        while found.count < 2, next.start > model.firstCycle.start {
            next = model.plan.cycle(on: next.start.yesterday)
            found.insert(next, at: 0)
        }
        return found
    }

    var body: some View {
        let history = model.ledger.history(of: cycle)
        let pace = model.pace(of: cycle)
        VStack(spacing: 0) {
            MonthSwitcher(
                title: cycle.isCalendarMonth ? cycle.start.yearMonthText : cycleText,
                previous: cycle.start > model.firstCycle.start
                    ? { picked = cycle.start.yesterday } : nil,
                next: isNow ? nil : { picked = cycle.end.adding(days: 1) })
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.blocks) {
                    cards(history, pace)
                    modeSwitch
                        .onGeometryChange(for: Bool.self) { [smallCardHeight] in
                            // 올라온 버튼이 줄어든 카드 바로 밑에 닿는 순간 바꿔 끼운다.
                            $0.frame(in: .scrollView).minY < smallCardHeight + Spacing.blocks
                        } action: {
                            isSmall = $0
                        }
                        .accessibilityHidden(isSmall)
                    switch mode {
                    case .calendar:
                        MonthCalendar(
                            history: history, overDays: pace.overDays, today: model.today,
                            currency: model.currency
                        ) {
                            openedDay = OpenedDay(day: $0)
                        }
                        .id(cycle.start)
                        .transition(.swap)
                        .padding(.vertical, Spacing.blocks)
                        .padding(.horizontal, Spacing.near)
                        .panelBackground()
                        .transition(.swap)
                    case .list:
                        list(history)
                            .id(cycle.start)
                            .transition(.swap)
                    case .report:
                        ReportView(
                            model: model, player: player, cycle: cycle, addPayment: addPayment
                        )
                        .transition(.swap)
                    }
                }
                .padding(.top, Spacing.near)
                .padding(.horizontal, Spacing.screen)
                .padding(.bottom, Spacing.listEnd)
                // 달을 옮기면 금액이 굴러가고 막대가 새 높이로 자란다. 보는 방법을 바꾸면 내용이 겹치며 바뀐다.
                .glides(Motion.page, value: cycle.start)
                .glides(Motion.page, value: mode)
            }
            .defaultScrollAnchor(isAtBottom ? .bottom : .top)
            .scrollEdgeEffectHidden(true, for: .top)
            .mask { contentMask }
            .overlay(alignment: .top) {
                // 줄었을 때만 만든다. 늘 깔아 두면 같은 버튼이 두 개가 되어 화면 읽기가 둘 다 읽는다.
                ZStack {
                    if isSmall { pinned(history.total) }
                }
                .glides(Motion.pick, value: isSmall)
            }
        }
        .fadesUnderTabBar()
        .background { PageBackground() }
        .statusBar(isOnBrightScene: false)
        .sheet(item: $openedDay) { DaySheet(model: model, day: $0.day) }
        .sheet(item: $record) { PurposeSheet(model: model, entry: $0) }
        .fullScreenCover(isPresented: $isAdding) {
            AddPaymentView(model: model) { day in
                // 보고 있는 달이 아니면 적은 것이 화면에 안 보인다.
                if !cycle.contains(day) { model.tellSaved(on: day) }
            }
        }
    }

    // MARK: 카드

    /// 지난 두 기간의 카드가 뒤에 겹치고, 맨 앞에 보고 있는 기간이 있다.
    private func cards(_ history: MonthHistory, _ pace: MonthPace) -> some View {
        let earlier = self.earlier
        return VStack(spacing: 0) {
            // 달을 옮겨도 카드는 제자리에 있고 안의 말만 바뀐다.
            ForEach(Array(earlier.enumerated()), id: \.offset) { index, old in
                PeekCard(
                    title: old.text(today: model.today),
                    amount: model.ledger.history(of: old).total.text(model.currency),
                    isFar: index < earlier.count - 1
                ) {
                    picked = old.start
                }
                .zIndex(Double(index))
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Spacing.near) {
                    Text(spentTitle)
                        .typeStyle(.label)
                        .amountFits()
                        .foregroundStyle(Palette.cardText)
                    Spacer(minLength: 0)
                    if let short = pace.kept?.shortText ?? budget?.short {
                        Text(short)
                            .typeStyle(.cardDetail)
                            .amountFits()
                            .foregroundStyle(Palette.cardDetail)
                            .accessibilityLabel(pace.kept?.text ?? budget?.text ?? short)
                    }
                }
                Amount(history.total.text(model.currency), style: .amount)
                    .contentTransition(.numericText(value: Double(history.total)))
                if history.dayUnknown > 0 {
                    Text.sentence("날짜를 모르는 돈 \(history.dayUnknown.text(model.currency)) 포함")
                        .typeStyle(.caption)
                        .foregroundStyle(Palette.cardDetail)
                }
                MonthBars(
                    history: history, pace: pace, today: model.today, openedDay: openedDay?.day,
                    currency: model.currency
                )
                .padding(.top, Spacing.aboveBar)
            }
            .waveCard()
            .zIndex(2)
        }
    }

    /// 아래로 내리면 위에 남는 한 줄짜리 카드와 달력, 목록, 분석 버튼. 서서히 나타난다.
    private func pinned(_ total: Int) -> some View {
        VStack(spacing: Spacing.blocks) {
            HStack(spacing: Spacing.near) {
                Text(spentTitle)
                    .typeStyle(.label)
                    .amountFits()
                    .foregroundStyle(Palette.cardText)
                Spacer(minLength: 0)
                Amount(total.text(model.currency), style: .smallAmount)
            }
            .padding(.horizontal, Spacing.cardSide)
            .frame(minHeight: Size.smallCard)
            .background { CardSurface() }
            .accessibilityHidden(true)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height
            } action: {
                smallCardHeight = $0
            }
            modeSwitch
        }
        .padding(.horizontal, Spacing.screen)
    }

    /// 줄어든 카드와 버튼 밑으로 들어가는 내용을 서서히 지운다. 덮지 않아서 바탕의 색이 그대로 보인다.
    private var contentMask: some View {
        VStack(spacing: 0) {
            Color.black.opacity(isSmall ? 0 : 1)
                .frame(height: smallCardHeight + Spacing.blocks + Size.segment)
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                .overlay { Color.black.opacity(isSmall ? 0 : 1) }
                .frame(height: Spacing.sections)
            Color.black
        }
        .ignoresSafeArea()
        .glides(Motion.pick, value: isSmall)
    }

    private func addPayment() {
        model.refreshNow()
        isAdding = true
    }

    /// "12월", "12월 25일~1월 24일"
    private var cycleText: String { cycle.text(today: model.today) }

    private var spentTitle: String { cycle.isCalendarMonth ? "\(cycleText)에 쓴 돈" : "쓴 돈" }

    /// 생활비가 얼마나 남았는지. 카드에는 짧게 보여주고, 화면 읽기에는 문장으로 넘긴다.
    /// 생활비를 정하기 전의 기간이면 `nil`.
    private var budget: (short: String, text: String)? {
        guard let (start, status) = model.budget(of: cycle) else { return nil }
        let currency = model.currency
        // 중간에 시작한 기간은 시작한 날부터 쓴 돈만 뺀다.
        let name = start == cycle.start ? "생활비" : "\(start.day)일부터 쓸 돈"
        let budget = "\(name) \(status.monthlyBudget.text(currency))"
        let left = status.leftThisMonth
        if left < 0 {
            let over = (-left).text(currency)
            return ("\(over) 초과", "\(budget)\(currency.particle("을", "를")) \(over) 넘었어요")
        }
        if isNow, left == status.monthlyBudget {
            return (
                "\(left.text(currency)) 남음", "\(budget)\(currency.particle("이", "가")) 그대로 있어요"
            )
        }
        return (
            "\(left.text(currency)) \(isNow ? "남음" : "남김")",
            "\(budget)에서 \(left.text(currency)) \(isNow ? "남았어요" : "남겼어요")"
        )
    }

    private var modeSwitch: some View {
        SegmentBar(
            name: "보는 방법", picked: $mode, choices: HistoryMode.allCases, title: \.rawValue)
    }

    @ViewBuilder private func list(_ history: MonthHistory) -> some View {
        let days = history.days.reversed()
            .map { (day: $0, payments: model.payments(on: $0)) }
            .filter { !$0.payments.isEmpty }
        let dayUnknown = model.dayUnknownPayments(in: cycle)
        if days.isEmpty, dayUnknown.isEmpty {
            EmptyMonth(
                title: isNow ? "\(cycleText) 기록이 아직 없어요" : "\(cycleText) 기록이 없어요",
                detail: nil, add: isNow ? { addPayment() } : nil)
        }
        LazyVStack(spacing: Spacing.cards) {
            if !dayUnknown.isEmpty {
                DaySection(
                    title: "날짜를 모르는 돈",
                    total: dayUnknown.reduce(0) { $0 + ($1.booked ?? 0) }, payments: dayUnknown,
                    currency: model.currency
                ) {
                    record = $0
                }
            }
            ForEach(days, id: \.day) { item in
                DaySection(
                    title: title(of: item.day), total: history.spent(on: item.day),
                    payments: item.payments, currency: model.currency
                ) {
                    record = $0
                }
            }
        }
    }

    private func title(of day: Day) -> String {
        if day == model.today { return "오늘" }
        if day == model.today.yesterday { return "어제" }
        let date = cycle.isCalendarMonth ? "\(day.day)일" : "\(day.month)월 \(day.day)일"
        return "\(date) \(day.weekdayText)"
    }
}

private struct OpenedDay: Identifiable {
    let day: Day
    var id: Day { day }
}

// MARK: 달 이동

private struct MonthSwitcher: View {
    let title: String
    /// 더 갈 달이 없으면 `nil`.
    let previous: (() -> Void)?
    let next: (() -> Void)?

    var body: some View {
        HStack(spacing: 0) {
            ArrowButton(icon: "chevron.left", name: "이전 달", action: previous)
            Text(title)
                .typeStyle(.bar)
                .amountFits()
                .foregroundStyle(Palette.text)
                .contentTransition(.opacity)
                .glides(Motion.page, value: title)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            ArrowButton(icon: "chevron.right", name: "다음 달", action: next)
        }
        .padding(.horizontal, Spacing.tight)
    }
}

/// 뒤에 겹친 지난 기간의 카드. 위쪽 한 줄만 보이고, 누르면 그 기간으로 간다.
private struct PeekCard: View {
    let title: String
    let amount: String
    let isFar: Bool
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: Spacing.near) {
                Text(title)
                    .typeStyle(.cardDetail)
                    .amountFits()
                    .foregroundStyle(Palette.backCardText)
                    .contentTransition(.opacity)
                Spacer(minLength: 0)
                Amount(amount, style: .rowAmount)
                    .contentTransition(.opacity)
            }
            .padding(.horizontal, Spacing.cardSide)
            .frame(minHeight: Size.peek)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background {
            CardSurface(layer: isFar ? .far : .back).padding(.bottom, -Size.overlap)
        }
    }
}

/// 기록이 없는 기간.
struct EmptyMonth: View {
    let title: String
    let detail: String?
    /// 있으면 "직접 입력"을 둔다.
    let add: (() -> Void)?

    var body: some View {
        VStack(spacing: Spacing.tight) {
            IconView(icon: .coins, size: Size.cardIcon)
                .padding(.bottom, Spacing.near)
            Text(title)
                .typeStyle(.section)
                .foregroundStyle(Palette.text)
            if let detail {
                Text(detail)
                    .typeStyle(.note)
                    .foregroundStyle(Palette.secondaryText)
            }
            if let add {
                Button(action: add) { SecondaryLabel(title: "직접 입력", isWide: false) }
                    .buttonStyle(.press)
                    .padding(.top, Spacing.box)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.empty)
        .padding(.horizontal, Spacing.panelSide)
        .panelBackground()
    }
}

// MARK: 막대그래프

/// 하루하루 쓴 돈. 하루 몫을 넘긴 날이 진하고, 이번 기간의 남은 날에는 앞으로 하루에 쓸 수 있는 돈이 점선으로 있다.
private struct MonthBars: View {
    let history: MonthHistory
    let pace: MonthPace
    let today: Day
    /// 달력에서 고른 날. 있으면 그날의 막대만 진하다.
    let openedDay: Day?
    let currency: Currency

    private var most: Int { history.daily.max() ?? 0 }
    /// 그래프 꼭대기의 금액. 가장 높은 막대와 점선 중 큰 쪽이다.
    private var top: Int { max(most, pace.tomorrowShare ?? 0) }
    private var count: Int { history.daily.count }

    /// 오늘이 몇 번째 막대인지. 끝난 기간이면 `nil`.
    private var todayIndex: Int? {
        let index = history.start.days(until: today)
        return history.daily.indices.contains(index) ? index : nil
    }

    // 비율은 그릴 때만 쓰고 금액 계산에는 쓰지 않는다.

    private func height(_ day: Day) -> CGFloat {
        let amount = history.spent(on: day)
        guard day <= today else { return 0 }
        guard amount > 0 else { return Size.emptyBar }
        return max(Size.lowBar, CGFloat(amount) / CGFloat(top) * Size.dayBars)
    }

    private func isStrong(_ day: Day) -> Bool {
        openedDay.map { $0 == day } ?? pace.overDays.contains(day)
    }

    /// 막대 하나와 그 옆 빈칸의 폭.
    private func step(in width: CGFloat) -> CGFloat { (width + Spacing.dayGap) / CGFloat(count) }

    private var summary: String {
        var sentences: [String] = []
        if most > 0, let index = history.daily.firstIndex(of: most) {
            sentences.append("가장 많이 쓴 날은 \(history.days[index].day)일 \(most.text(currency))")
        } else {
            sentences.append("아직 쓴 돈이 없어요")
        }
        if !pace.overDays.isEmpty {
            sentences.append("하루 몫을 넘긴 날은 모두 \(pace.overDays.count)일")
        }
        if let share = pace.tomorrowShare {
            sentences.append("내일부터 하루에 \(share.text(currency))씩 쓸 수 있어요")
        }
        return sentences.joined(separator: ". ")
    }

    var body: some View {
        VStack(spacing: Spacing.near) {
            HStack(alignment: .bottom, spacing: Spacing.dayGap) {
                // 달을 옮기면 같은 자리의 막대가 새 높이로 자란다.
                ForEach(Array(history.days.enumerated()), id: \.offset) { _, day in
                    Capsule()
                        .fill(Fill.quietDay)
                        .overlay {
                            Capsule()
                                .fill(Fill.strongDay)
                                .shadow(color: Palette.barGlow, radius: Spacing.tight)
                                .opacity(isStrong(day) ? 1 : 0)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: height(day))
                }
            }
            .frame(height: Size.dayBars, alignment: .bottom)
            .glides(Motion.pick, value: openedDay)
            .overlay {
                if let todayIndex, let share = pace.tomorrowShare {
                    GeometryReader { area in
                        daysAhead(
                            share, from: step(in: area.size.width) * CGFloat(todayIndex + 1),
                            width: area.size.width)
                    }
                }
            }
            axis
        }
        // 그래프의 폭은 정해져 있으므로 아주 큰 글자는 쓰지 않는다. 화면 읽기에는 모두 넘긴다.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("하루하루 쓴 돈. \(summary)")
    }

    /// 남은 날의 점선과 "내일부터 하루에 3,078엔씩".
    @ViewBuilder private func daysAhead(_ share: Int, from start: CGFloat, width: CGFloat)
        -> some View
    {
        let y = Size.dayBars * (1 - CGFloat(share) / CGFloat(top))
        Path {
            // 마지막 점이 오른쪽 끝에 오도록 오른쪽에서 왼쪽으로 긋는다.
            $0.move(to: CGPoint(x: width - Size.paceDot / 2, y: y))
            $0.addLine(to: CGPoint(x: start + Size.paceDot / 2, y: y))
        }
        .stroke(
            Palette.cardText,
            style: StrokeStyle(
                lineWidth: Size.paceDot, lineCap: .round, dash: [0, Size.paceGap]))
        if today.days(until: history.start.adding(days: count - 1)) >= Size.paceTextDays {
            let isAbove = y >= Size.paceText
            VStack(alignment: .trailing, spacing: 0) {
                Text("내일부터 하루에")
                    .typeStyle(.caption)
                    .foregroundStyle(Palette.cardDetail)
                Text("\(share.text(currency))씩")
                    .typeStyle(.rowAmount)
                    .foregroundStyle(Palette.text)
            }
            .amountFits()
            .frame(
                width: width - start,
                height: isAbove ? y - Spacing.near : Size.dayBars - y - Spacing.near,
                alignment: isAbove ? .bottomTrailing : .topTrailing
            )
            .offset(x: start, y: isAbove ? 0 : y + Spacing.near)
        }
    }

    /// "1일", "오늘", "31일". 겹치면 "오늘"만 남긴다.
    private var axis: some View {
        HStack {
            Text("\(history.start.day)일")
                .opacity(todayIndex.map { $0 < 3 } ?? false ? 0 : 1)
            Spacer()
            Text("\(history.start.adding(days: count - 1).day)일")
                .opacity(todayIndex.map { $0 >= count - 3 } ?? false ? 0 : 1)
        }
        .typeStyle(.axis)
        .foregroundStyle(Palette.cardDetail)
        .overlay {
            if let todayIndex {
                GeometryReader { area in
                    let width = area.size.width
                    // 오늘 막대의 가운데.
                    let center = step(in: width) * (CGFloat(todayIndex) + 0.5) - Spacing.dayGap / 2
                    Text("오늘")
                        .typeStyle(.axisStrong)
                        .foregroundStyle(Palette.text)
                        .fixedSize()
                        // 그래프 양옆 밖으로 나가지 않게 한다.
                        .alignmentGuide(.leading) {
                            -min(max(0, center - $0.width / 2), width - $0.width)
                        }
                        .frame(width: width, alignment: .leading)
                }
            }
        }
    }
}

// MARK: 달력

private struct MonthCalendar: View {
    let history: MonthHistory
    let overDays: Set<Day>
    let today: Day
    let currency: Currency
    let open: (Day) -> Void

    var body: some View {
        // 첫날의 요일만큼 앞을 비운다.
        let cells: [Day?] =
            Array(repeating: nil, count: history.start.weekday) + history.days.map { $0 }
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0
        ) {
            ForEach(Day.weekdays, id: \.self) { name in
                Text(name)
                    .typeStyle(.axis)
                    .foregroundStyle(Palette.secondaryText)
                    .padding(.bottom, Spacing.tight)
                    .accessibilityHidden(true)
            }
            ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                if let day {
                    cell(day, isOver: overDays.contains(day))
                } else {
                    Color.clear.accessibilityHidden(true)
                }
            }
        }
        // 일곱 칸이 한 줄에 들어가야 하므로 아주 큰 글자는 쓰지 않는다. 큰 글자는 목록에서 볼 수 있다.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// - Parameter isOver: 하루 몫을 넘긴 날이면 금액을 굵고 진하게 한다.
    private func cell(_ day: Day, isOver: Bool) -> some View {
        let isToday = day == today
        let isFuture = day > today
        let amount = history.spent(on: day)
        return Button {
            open(day)
        } label: {
            VStack(spacing: 0) {
                // 기간 안에서 달이 바뀌면 "1/1"로 알려준다.
                Text(day.day == 1 && day != history.start ? "\(day.month)/1" : "\(day.day)")
                    .typeStyle(.calendarDay)
                    .lineLimit(1)
                    .foregroundStyle(
                        isToday ? Palette.onLight : isFuture ? Palette.disabled : Palette.text)
                    .frame(minWidth: Size.calendarToday)
                    .background(isToday ? Color.white : .clear, in: Capsule())
                Text(amount == 0 ? " " : amount.shortText(currency))
                    .typeStyle(isOver ? .calendarOverAmount : .calendarAmount)
                    .amountFits()
                    .foregroundStyle(isOver ? Palette.text : Palette.secondaryText)
            }
            .frame(maxWidth: .infinity, minHeight: Size.calendarCell, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(isFuture)
        .accessibilityLabel(
            "\(day.month)월 \(day.day)일 \(amount == 0 ? "쓴 돈 없음" : amount.text(currency))"
                + (isOver ? ", 하루 몫을 넘긴 날" : ""))
    }
}

// MARK: 하루

/// 달력에서 날짜를 누르면 올라오는 그날 내역.
private struct DaySheet: View {
    let model: WalletModel
    let day: Day

    @State private var record: Ledger.Entry?
    @State private var isAdding = false

    var body: some View {
        let total = model.ledger.spent(on: day)
        let payments = model.payments(on: day)
        VStack(alignment: .leading, spacing: 0) {
            Text("\(day.month)월 \(day.day)일 \(day.weekdayText)")
                .typeStyle(.small)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityAddTraits(.isHeader)
            if payments.isEmpty && total == 0 {
                Text("쓴 돈이 없어요")
                    .typeStyle(.title)
                    .foregroundStyle(Palette.text)
            } else {
                Amount(total.text(model.currency), style: .amount)
            }
            if !payments.isEmpty {
                PaymentRows(payments: payments, currency: model.currency) { record = $0 }
                    .padding(.vertical, Spacing.near)
                    .padding(.horizontal, Spacing.panelSide)
                    .panelBackground()
                    .padding(.top, Spacing.blocks)
            }
            Button {
                model.refreshNow()
                isAdding = true
            } label: {
                SecondaryLabel(title: "이날 지출 직접 입력")
            }
            .buttonStyle(.press)
            .padding(.top, Spacing.blocks)
        }
        .sheet(item: $record) { PurposeSheet(model: model, entry: $0) }
        .fullScreenCover(isPresented: $isAdding) {
            AddPaymentView(model: model, day: day) { saved in
                if saved != day { model.tellSaved(on: saved) }
            }
        }
        .fittedSheet()
        .noticeBar(model)
    }
}
