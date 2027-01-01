import SwiftUI
import WalletCore

/// 직접 입력. 금액, 날짜와 시각, 용도, 결제 방법을 적는다. 적은 기록을 고칠 때도 같은 화면을 쓴다.
struct AddPaymentView: View {
    let model: WalletModel
    /// 고치는 기록. 새로 적을 때는 `nil`.
    let entry: Ledger.Entry?
    /// 저장했거나 지웠을 때 부른다. 그냥 닫으면 부르지 않는다.
    let done: () -> Void
    /// 새로 적었을 때 어느 날에 적었는지 알려준다.
    let saved: (Day) -> Void
    /// 지우기 전에 한 번 묻는지. 앱에서는 묻지 않고 지운 뒤에 되돌릴 수 있게 한다.
    let confirmsDelete: Bool

    @State private var input: AmountInput
    /// 고르지 않았으면 `nil`.
    @State private var pickedDate: Date?
    @State private var purpose: String
    @State private var method: WalletCore.Transaction.Method
    @State private var original: Ledger.Entry?
    @State private var saveFailed = false
    @State private var asksDelete = false
    @State private var showsPurposes = false
    @Environment(\.dismiss) private var dismiss

    /// 새로 적는다. `day`를 넘기면 그날로 시작한다.
    init(
        model: WalletModel, input: AmountInput? = nil, day: Day? = nil,
        saved: @escaping (Day) -> Void = { _ in }
    ) {
        self.model = model
        entry = nil
        done = {}
        self.saved = saved
        confirmsDelete = false
        // 적는 통화의 처음은 언제나 가계부 통화다. 지난번에 고른 통화를 기억하지 않는다.
        let input = input ?? AmountInput(model.currency)
        _input = State(initialValue: input)
        _pickedDate = State(initialValue: day.flatMap { model.date(on: $0) })
        _purpose = State(initialValue: "")
        _method = State(initialValue: input.currency == .yen ? .payPay : .other)
    }

    init(
        model: WalletModel, editing entry: Ledger.Entry, confirmsDelete: Bool = false,
        done: @escaping () -> Void
    ) {
        self.model = model
        self.entry = entry
        self.done = done
        saved = { _ in }
        self.confirmsDelete = confirmsDelete
        _input = State(initialValue: AmountInput(entry.transaction.money))
        _purpose = State(initialValue: entry.purposeLabel ?? "")
        _method = State(initialValue: entry.transaction.method)
    }

    private var date: Date {
        pickedDate ?? entry.map { model.date(of: $0.transaction) } ?? model.now
    }
    private var day: Day { Day(date, in: model.timeZone) }

    private var dayText: String { day.text(today: model.today) }

    /// 생활비를 정하기 전에 쓴 돈은 예산에서 빠지지 않는다.
    private var isBeforeStart: Bool {
        model.plan.firstMonth(on: day).map { day < $0.start } ?? false
    }

    private var conversion: Conversion? {
        // 금액과 날짜를 고치지 않으면 이미 반영한 금액도 그대로다.
        if let entry, input.currency != model.currency, let booked = entry.booked,
            input.money == entry.transaction.money, day == entry.transaction.day
        {
            let particle = model.currency.particle("으로", "로")
            return Conversion(title: "\(booked.text(model.currency))\(particle) 반영했어요")
        }
        return model.conversion(
            of: input, on: day, verb: "기록해요", withoutRate: "저장해 두면 받은 뒤에 예산에 넣어요")
    }

    /// 시각. 끼니를 정할 때 쓴다.
    private var hour: Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = model.timeZone
        return calendar.component(.hour, from: date)
    }

    var body: some View {
        AmountScreen(
            title: entry == nil ? "직접 입력" : "기록 고치기",
            label: day == model.today ? "오늘 쓴 돈" : "\(dayText)에 쓴 돈",
            saveTitle: entry == nil ? "지출 저장" : "기록 저장", icon: PurposeIcon(purpose),
            input: $input, save: { save(isSeparate: false) },
            delete: entry == nil
                ? nil
                : { if confirmsDelete { asksDelete = true } else { delete() } }, conversion: conversion,
            detailsHeight: Size.addDetails
        ) {
            VStack(alignment: .leading, spacing: Spacing.blocks) {
                PurposeTiles(
                    purpose: $purpose,
                    choices: model.quickPurposes(hour: hour, picked: purpose)
                ) {
                    showsPurposes = true
                }
                chips
                if isBeforeStart {
                    Text("생활비를 정하기 전에 쓴 돈이라 예산에서는 빼지 않아요")
                        .typeStyle(.caption)
                        .foregroundStyle(Palette.secondaryText)
                }
            }
        }
        .fullScreenCover(isPresented: $showsPurposes) { PurposeGrid(purpose: $purpose) }
        .task(id: model.rateRequest(for: input, on: day)) {
            if let request = model.rateRequest(for: input, on: day) {
                await model.receiveRate(request)
            }
        }
        .alert(
            "중복인가요?",
            isPresented: Binding(get: { original != nil }, set: { if !$0 { original = nil } }),
            presenting: original
        ) { _ in
            Button("따로 산 거예요") { save(isSeparate: true) }
            Button("중복이에요") { dismiss() }
        } message: {
            let money = $0.transaction.money
            let when =
                $0.transaction.origin == .recurring
                ? "정기 결제로" : "\($0.transaction.timeText)에 쓴"
            Text(
                "\(when) \(money.text)\(money.currency.particle("을", "를")) 이미 적었어요."
            )
        }
        .alert("이 기록을 삭제할까요?", isPresented: $asksDelete) {
            Button("삭제", role: .destructive, action: delete)
            Button("취소", role: .cancel) {}
        } message: {
            if let entry {
                Text(
                    "\(entry.purposeLabel ?? "미정") \(entry.transaction.money.text). 삭제하면 되돌릴 수 없어요."
                )
            }
        }
        .saveFailedAlert(isPresented: $saveFailed)
    }

    /// 날짜와 시각, 결제 방법, 통화. 글자가 커서 한 줄에 안 들어가면 위아래로 놓는다.
    private var chips: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.near) {
                dateChip
                methodAndCurrency
            }
            VStack(alignment: .leading, spacing: Spacing.near) {
                dateChip
                HStack(spacing: Spacing.near) { methodAndCurrency }
            }
        }
    }

    private var dateChip: some View {
        DateBox(
            date: Binding(get: { date }, set: { pickedDate = min($0, model.now) }),
            dayText: dayText, latest: model.now, timeZone: model.timeZone)
    }

    @ViewBuilder private var methodAndCurrency: some View {
        MethodMenu(
            picked: $method, choices: WalletCore.Transaction.Method.choices(for: input.currency))
        CurrencyMenu(currency: input.currency, pick: pick)
    }

    private func pick(_ currency: Currency) {
        input.change(to: currency)
        if !WalletCore.Transaction.Method.choices(for: currency).contains(method) {
            method = .other
        }
    }

    private func save(isSeparate: Bool) {
        do {
            if let entry {
                try model.editPayment(
                    entry.id, input.money, method: method, purpose: purpose,
                    at: pickedDate)
                finish()
                return
            }
            let result = try model.enterPayment(
                input.money, method: method, purpose: purpose, at: date,
                isSeparate: isSeparate)
            switch result {
            case .saved:
                saved(day)
                finish()
            case .looksDuplicate(let entry): original = entry
            }
        } catch {
            saveFailed = true
        }
    }

    private func delete() {
        guard let entry else { return }
        do {
            try model.deletePayment(entry.id)
            finish()
        } catch {
            saveFailed = true
        }
    }

    private func finish() {
        done()
        dismiss()
    }
}

// MARK: 결제 방법

private struct MethodMenu: View {
    @Binding var picked: WalletCore.Transaction.Method
    let choices: [WalletCore.Transaction.Method]

    var body: some View {
        Menu {
            Picker("결제 방법", selection: $picked) {
                ForEach(choices, id: \.self) { Text($0.title).tag($0) }
            }
        } label: {
            MenuLabel(title: picked.title).chip()
        }
        .menuOrder(.fixed)
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel("결제 방법, 지금은 \(picked.title)")
    }
}

// MARK: 날짜와 시각

/// 날짜와 시각이 든 알약. 각각 누르면 고른다.
struct DateBox: View {
    private enum Part { case day, time }

    @Binding var date: Date
    let dayText: String
    /// 이보다 나중은 고를 수 없다.
    let latest: Date
    let timeZone: TimeZone

    @State private var opened: Part?

    /// 아이폰이 일본 연호나 다른 언어로 되어 있어도 앱의 다른 글자와 맞춘다.
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = timeZone
        return calendar
    }

    private var locale: Locale {
        var parts = Locale.Components(identifier: "ko_KR")
        parts.hourCycle = .zeroToTwentyThree
        return Locale(components: parts)
    }

    private var timeText: String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    var body: some View {
        HStack(spacing: 0) {
            part(.day, text: dayText, name: "날짜")
            part(.time, text: timeText, name: "시각")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.near)
        .frame(maxWidth: .infinity)
        .chip()
    }

    private func part(_ part: Part, text: String, name: String) -> some View {
        Button {
            opened = part
        } label: {
            Text(text)
                .typeStyle(.rowTitle)
                .lineLimit(1)
                .foregroundStyle(opened == part ? Palette.secondaryText : Palette.text)
                .padding(.horizontal, Spacing.near)
                .frame(minWidth: Size.touch, minHeight: Size.chip)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name) \(text)")
        .popover(
            isPresented: Binding(
                get: { opened == part }, set: { if !$0, opened == part { opened = nil } }),
            arrowEdge: .top
        ) {
            picker(part)
                .labelsHidden()
                .tint(Palette.accent)
                .environment(\.calendar, calendar)
                .environment(\.locale, locale)
                .environment(\.timeZone, timeZone)
                .presentationCompactAdaptation(.popover)
        }
    }

    @ViewBuilder private func picker(_ part: Part) -> some View {
        switch part {
        case .day:
            DatePicker(
                "날짜",
                selection: Binding(
                    get: { date },
                    set: {
                        date = $0
                        opened = nil
                    }), in: ...latest, displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .frame(width: Size.calendar)
            .padding(Spacing.near)
        case .time:
            DatePicker(
                "시각", selection: $date, in: ...latest, displayedComponents: .hourAndMinute
            )
            .datePickerStyle(.wheel)
            .padding(.horizontal, Spacing.box)
        }
    }
}
