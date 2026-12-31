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

    var body: some View {
        let history = model.ledger.history(of: cycle)
        let pace = model.pace(of: cycle)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                MonthSwitcher(
                    title: cycle.isCalendarMonth ? "\(cycleText)에 쓴 돈" : cycleText,
                    previous: cycle.start > model.firstCycle.start
                        ? { picked = cycle.start.yesterday } : nil,
                    next: isNow ? nil : { picked = cycle.end.adding(days: 1) }
                )
                .padding(.leading, Spacing.monthSide)
                Text(history.total.text(model.currency))
                    .typeStyle(.amount)
                    .amountFits()
                    .foregroundStyle(Palette.text)
                if history.dayUnknown > 0 {
                    Text.sentence("날짜를 모르는 돈 \(history.dayUnknown.text(model.currency)) 포함")
                        .typeStyle(.note)
                        .foregroundStyle(Palette.secondaryText)
                        .padding(.top, Spacing.tight)
                }
                if let budgetText = pace.kept?.text ?? budgetText {
                    Text.sentence(budgetText)
                        .typeStyle(.note)
                        .foregroundStyle(Palette.secondaryText)
                        .padding(.top, Spacing.tight)
                }
                MonthBars(
                    history: history, pace: pace, today: model.today, openedDay: openedDay?.day,
                    currency: model.currency
                )
                .padding(.top, Spacing.aboveBars)
                modeSwitch
                    .padding(.top, Spacing.aboveButtons)
                switch mode {
                case .calendar:
                    MonthCalendar(
                        history: history, overDays: pace.overDays, today: model.today,
                        currency: model.currency
                    ) {
                        openedDay = OpenedDay(day: $0)
                    }
                    .padding(.top, Spacing.blocks)
                    .padding(.horizontal, Spacing.calendarSide)
                case .list:
                    list(history)
                case .report:
                    ReportView(
                        model: model, player: player, cycle: cycle, addPayment: addPayment)
                }
            }
            .padding(.top, Spacing.monthTop)
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.listEnd)
        }
        .defaultScrollAnchor(isAtBottom ? .bottom : .top)
        .background(Palette.background)
        .sheet(item: $openedDay) { DaySheet(model: model, day: $0.day) }
        .sheet(item: $record) { PurposeSheet(model: model, entry: $0) }
        .fullScreenCover(isPresented: $isAdding) { AddPaymentView(model: model) }
    }

    private func addPayment() {
        model.refreshNow()
        isAdding = true
    }

    /// "12월", "12월 25일~1월 24일"
    private var cycleText: String { cycle.text(today: model.today) }

    /// 생활비가 얼마나 남았는지. 생활비를 정하기 전의 기간이면 `nil`.
    private var budgetText: String? {
        guard let (start, status) = model.budget(of: cycle) else { return nil }
        let currency = model.currency
        // 중간에 시작한 기간은 시작한 날부터 쓴 돈만 뺀다.
        let name = start == cycle.start ? "생활비" : "\(start.day)일부터 쓸 돈"
        let budget = "\(name) \(status.monthlyBudget.text(currency))"
        let left = status.leftThisMonth
        if left < 0 { return "\(budget)\(currency.particle("을", "를")) \((-left).text(currency)) 넘었어요" }
        if isNow, left == status.monthlyBudget {
            return "\(budget)\(currency.particle("이", "가")) 그대로 있어요"
        }
        return "\(budget)에서 \(left.text(currency)) \(isNow ? "남았어요" : "남겼어요")"
    }

    private var modeSwitch: some View {
        HStack(spacing: Spacing.tight) {
            ForEach(HistoryMode.allCases, id: \.self) { choice in
                let isOn = choice == mode
                Button {
                    mode = choice
                } label: {
                    Text(choice.rawValue)
                        .typeStyle(isOn ? .smallStrong : .small)
                        .amountFits()
                        .foregroundStyle(isOn ? Palette.text : Palette.secondaryText)
                        .frame(maxWidth: .infinity, minHeight: Size.view)
                        .background {
                            if isOn {
                                RoundedRectangle(cornerRadius: Radius.view, style: .circular)
                                    .fill(Palette.segment)
                                    .shadow(
                                        color: Palette.softShadow, radius: Spacing.lines,
                                        y: Spacing.lines)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(Spacing.tight)
        .background(
            Palette.softSurface, in: RoundedRectangle(cornerRadius: Radius.views, style: .circular))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("보는 방법")
    }

    @ViewBuilder private func list(_ history: MonthHistory) -> some View {
        let days = history.days.reversed()
            .map { (day: $0, payments: model.payments(on: $0)) }
            .filter { !$0.payments.isEmpty }
        let dayUnknown = model.dayUnknownPayments(in: cycle)
        if days.isEmpty && dayUnknown.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.blocks) {
                Text(isNow ? "\(cycleText) 기록이 아직 없어요" : "\(cycleText) 기록이 없어요")
                    .typeStyle(.body)
                    .foregroundStyle(Palette.caption)
                if isNow {
                    SecondaryButton(title: "직접 입력", action: addPayment)
                }
            }
            .padding(.top, Spacing.sections)
        }
        LazyVStack(spacing: 0) {
            DaySection(
                title: "날짜를 모르는 돈",
                total: dayUnknown.reduce(0) { $0 + ($1.booked ?? 0) }, payments: dayUnknown,
                currency: model.currency, companion: model.companion
            ) {
                record = $0
            }
            .padding(.top, dayUnknown.isEmpty ? 0 : Spacing.sections)
            ForEach(days, id: \.day) { item in
                DaySection(
                    title: title(of: item.day), total: history.spent(on: item.day),
                    payments: item.payments, currency: model.currency, companion: model.companion
                ) {
                    record = $0
                }
                .padding(.top, Spacing.sections)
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
                .typeStyle(.section)
                .amountFits()
                .foregroundStyle(Palette.text)
                .frame(minWidth: Size.monthName)
                .accessibilityAddTraits(.isHeader)
            ArrowButton(icon: "chevron.right", name: "다음 달", action: next)
        }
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
        return max(Size.lowBar, CGFloat(amount) / CGFloat(top) * Size.bars)
    }

    private func isStrong(_ day: Day) -> Bool {
        openedDay.map { $0 == day } ?? pace.overDays.contains(day)
    }

    /// 막대 하나와 그 옆 빈칸의 폭.
    private func step(in width: CGFloat) -> CGFloat { (width + Spacing.bars) / CGFloat(count) }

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
            HStack(alignment: .bottom, spacing: Spacing.bars) {
                ForEach(history.days, id: \.self) { day in
                    RoundedRectangle(cornerRadius: Radius.bar, style: .circular)
                        .fill(isStrong(day) ? Palette.text : Palette.bar)
                        .frame(maxWidth: .infinity)
                        .frame(height: height(day))
                }
            }
            .frame(height: Size.bars, alignment: .bottom)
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
        let y = Size.bars * (1 - CGFloat(share) / CGFloat(top))
        Path {
            // 마지막 점이 오른쪽 끝에 오도록 오른쪽에서 왼쪽으로 긋는다.
            $0.move(to: CGPoint(x: width - Size.paceDot / 2, y: y))
            $0.addLine(to: CGPoint(x: start + Size.paceDot / 2, y: y))
        }
        .stroke(
            Palette.text,
            style: StrokeStyle(
                lineWidth: Size.paceDot, lineCap: .round, dash: [0, Size.paceGap]))
        if today.days(until: history.start.adding(days: count - 1)) >= Size.paceTextDays {
            let isAbove = y >= Size.paceText
            VStack(alignment: .trailing, spacing: 0) {
                Text("내일부터 하루에")
                    .typeStyle(.caption)
                    .foregroundStyle(Palette.secondaryText)
                Text("\(share.text(currency))씩")
                    .typeStyle(.rowAmount)
                    .foregroundStyle(Palette.text)
            }
            .amountFits()
            .frame(
                width: width - start,
                height: isAbove ? y - Spacing.near : Size.bars - y - Spacing.near,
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
        .foregroundStyle(Palette.caption)
        .overlay {
            if let todayIndex {
                GeometryReader { area in
                    let width = area.size.width
                    // 오늘 막대의 가운데.
                    let center = step(in: width) * (CGFloat(todayIndex) + 0.5) - Spacing.bars / 2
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
                    .foregroundStyle(Palette.caption)
                    .padding(.vertical, Spacing.bars)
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
            VStack(spacing: Spacing.lines) {
                // 기간 안에서 달이 바뀌면 "1/1"로 알려준다.
                Text(day.day == 1 && day != history.start ? "\(day.month)/1" : "\(day.day)")
                    .typeStyle(.calendarDay)
                    .lineLimit(1)
                    .foregroundStyle(
                        isToday ? Palette.background : isFuture ? Palette.disabled : Palette.text)
                    .frame(minWidth: Size.calendarToday)
                    .background(isToday ? Palette.text : .clear, in: Capsule())
                Text(amount == 0 ? " " : amount.shortText(currency))
                    .typeStyle(isOver ? .calendarOverAmount : .calendarAmount)
                    .amountFits()
                    .foregroundStyle(isOver ? Palette.text : Palette.secondaryText)
            }
            .padding(.top, Spacing.tight)
            .frame(maxWidth: .infinity, minHeight: Size.calendarCell, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(OwnColorButtonStyle())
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
            Text(payments.isEmpty && total == 0 ? "쓴 돈이 없어요" : total.text(model.currency))
                .typeStyle(.title)
                .amountFits()
                .foregroundStyle(Palette.text)
                .padding(.top, Spacing.lines)
            if !payments.isEmpty {
                VStack(spacing: 0) {
                    PaymentRows(
                        payments: payments, currency: model.currency, companion: model.companion
                    ) {
                        record = $0
                    }
                }
                .padding(.top, Spacing.blocks)
            }
            SecondaryButton(title: "이날 지출 직접 입력") {
                model.refreshNow()
                isAdding = true
            }
            .padding(.top, Spacing.box)
        }
        .sheet(item: $record) { PurposeSheet(model: model, entry: $0) }
        .fullScreenCover(isPresented: $isAdding) { AddPaymentView(model: model, day: day) }
        .fittedSheet()
    }
}

private struct SecondaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { SecondaryLabel(title: title) }
            .buttonStyle(.plain)
    }
}
