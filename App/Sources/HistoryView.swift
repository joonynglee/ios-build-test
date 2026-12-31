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
                if let budgetText {
                    Text.sentence(budgetText)
                        .typeStyle(.note)
                        .foregroundStyle(Palette.secondaryText)
                        .padding(.top, Spacing.tight)
                }
                MonthBars(
                    history: history, lastDay: min(cycle.end, model.today),
                    strongDay: openedDay?.day ?? (isNow ? model.today : nil),
                    currency: model.currency
                )
                .padding(.top, Spacing.aboveButtons)
                modeSwitch
                    .padding(.top, Spacing.aboveButtons)
                switch mode {
                case .calendar:
                    MonthCalendar(
                        history: history, today: model.today, currency: model.currency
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
        if days.isEmpty {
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

private struct MonthBars: View {
    let history: MonthHistory
    /// 이날까지만 막대가 있다.
    let lastDay: Day
    let strongDay: Day?
    let currency: Currency

    private var most: Int { history.daily.max() ?? 0 }

    /// 그릴 때만 쓰는 비율이고 금액 계산에는 쓰지 않는다.
    private func height(_ day: Day) -> CGFloat {
        let amount = history.spent(on: day)
        guard day <= lastDay else { return 0 }
        guard amount > 0 else { return Size.emptyBar }
        return max(Size.lowBar, CGFloat(amount) / CGFloat(most) * Size.bars)
    }

    private var summary: String {
        guard most > 0, let index = history.daily.firstIndex(of: most) else {
            return "아직 쓴 돈이 없어요"
        }
        return "가장 많이 쓴 날은 \(history.days[index].day)일 \(most.text(currency))"
    }

    var body: some View {
        VStack(spacing: Spacing.near) {
            HStack(alignment: .bottom, spacing: Spacing.bars) {
                ForEach(history.days, id: \.self) { day in
                    RoundedRectangle(cornerRadius: Radius.bar, style: .circular)
                        .fill(day == strongDay ? Palette.text : Palette.bar)
                        .frame(maxWidth: .infinity)
                        .frame(height: height(day))
                }
            }
            .frame(height: Size.bars, alignment: .bottom)
            HStack {
                Text("\(history.start.day)일")
                Spacer()
                Text("\(history.start.adding(days: history.daily.count - 1).day)일")
            }
            .typeStyle(.axis)
            .foregroundStyle(Palette.caption)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("하루하루 쓴 돈. \(summary)")
    }
}

// MARK: 달력

private struct MonthCalendar: View {
    let history: MonthHistory
    let today: Day
    let currency: Currency
    let open: (Day) -> Void

    var body: some View {
        let heavyDays = history.heavyDays(through: today)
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
                    cell(day, isHeavy: heavyDays.contains(day))
                } else {
                    Color.clear.accessibilityHidden(true)
                }
            }
        }
        // 일곱 칸이 한 줄에 들어가야 하므로 아주 큰 글자는 쓰지 않는다. 큰 글자는 목록에서 볼 수 있다.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// - Parameter isHeavy: 많이 쓴 날이면 금액을 굵고 진하게 한다.
    private func cell(_ day: Day, isHeavy: Bool) -> some View {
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
                    .typeStyle(isHeavy ? .calendarHeavyAmount : .calendarAmount)
                    .amountFits()
                    .foregroundStyle(isHeavy ? Palette.text : Palette.secondaryText)
            }
            .padding(.top, Spacing.tight)
            .frame(maxWidth: .infinity, minHeight: Size.calendarCell, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(OwnColorButtonStyle())
        .disabled(isFuture)
        .accessibilityLabel(
            "\(day.month)월 \(day.day)일 \(amount == 0 ? "쓴 돈 없음" : amount.text(currency))"
                + (isHeavy ? ", 많이 쓴 날" : ""))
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

/// 연한 면의 보조 버튼 모양.
struct SecondaryLabel: View {
    let title: String
    /// `false`면 글자 폭에 맞춘다.
    var isWide = true

    var body: some View {
        Text(title)
            .typeStyle(.button)
            .amountFits()
            .foregroundStyle(Palette.text)
            .padding(.horizontal, isWide ? 0 : Spacing.sheetInside)
            .frame(maxWidth: isWide ? .infinity : nil, minHeight: Size.homeButton)
            .background(
                Palette.softSurface,
                in: RoundedRectangle(cornerRadius: Radius.box, style: .circular))
            .contentShape(Rectangle())
    }
}

/// 막힌 버튼의 색을 직접 정할 때 쓴다. `.plain`은 막힌 버튼을 한 번 더 흐리게 해서 거의 안 보인다.
struct OwnColorButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.5 : 1)
    }
}
