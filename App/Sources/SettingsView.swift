import SwiftUI
import UIKit
import WalletCore

/// 설정. 되는 것만 보여준다.
struct SettingsView: View {
    let model: WalletModel
    let opening: Opening
    let pickCompanion: () -> Void
    let editBudget: (BudgetEdit) -> Void

    @State private var picksCurrency = false
    @State private var createsGoal = false
    @State private var showsGoal = false
    @State private var findsMissing: Bool
    /// 방금 비교를 해 봤는지. 처음 해 본 뒤에 알림을 받을지 한 번 묻는다.
    @State private var hasCompared = false
    @State private var asksReminder = false
    @State private var isReminderBlocked = false
    @Environment(Reminder.self) private var reminder
    @Environment(\.openURL) private var openURL
    @State private var picksStartDay: Bool
    @State private var showsRecurring: Bool
    /// 가계부 통화를 막 바꿨는지. 시트가 다 닫힌 뒤에 바뀐 생활비를 알려준다.
    @State private var hasChanged = false
    @State private var showsChange = false

    init(
        model: WalletModel, opening: Opening, pickCompanion: @escaping () -> Void,
        editBudget: @escaping (BudgetEdit) -> Void
    ) {
        self.model = model
        self.opening = opening
        self.pickCompanion = pickCompanion
        self.editBudget = editBudget
        _picksStartDay = State(initialValue: opening.picksStartDay)
        _showsRecurring = State(initialValue: opening.showsRecurring)
        _findsMissing = State(initialValue: opening.findsMissing)
    }

    private var currency: Currency { model.currency }

    /// "한 달 생활비는 737,705원". 이번 기간에 따로 정한 돈이 있으면 그것도.
    private var changedBudget: String? {
        guard let monthly = model.plan.monthlyAmount(on: model.today) else { return nil }
        let text = "한 달 생활비는 \(monthly.text(currency))"
        guard let first = model.plan.firstMonth(on: model.today) else { return text }
        return "\(text), \(model.cycle.endText)까지 쓸 돈은 \(first.amount.text(currency))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.blocks) {
                Text("설정")
                    .typeStyle(.title)
                    .foregroundStyle(Palette.text)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, Spacing.textSide)
                CardStack {
                    Button {
                        editBudget(.monthly)
                    } label: {
                        BudgetCard(
                            amount: model.plan.monthlyAmount(on: model.today)?.text(currency))
                    }
                    .buttonStyle(.plain)
                } back: {
                    Button {
                        picksStartDay = true
                    } label: {
                        BackCardRow(title: "생활비 시작일") {
                            Text("매달 \(monthlyDayText(model.plan.startDay))")
                                .typeStyle(.rowAmount)
                                .amountFits()
                        }
                        .frame(minHeight: Size.backRow)
                        .backCard()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                PanelRows {
                    if let first = model.plan.firstMonth(on: model.today) {
                        SettingRow(
                            title: "\(model.cycle.endText)까지 쓸 돈",
                            value: first.amount.text(currency)
                        ) {
                            editBudget(.firstMonth)
                        }
                        PanelLine()
                    }
                    SettingRow(
                        title: "정기 결제",
                        value: model.plan.recurring.isEmpty
                            ? "없음" : "\(model.plan.recurring.count)개"
                    ) {
                        showsRecurring = true
                    }
                    PanelLine()
                    // 생활비를 정하기 전에는 목표를 계산할 수 없다.
                    if model.status != nil {
                        SettingRow(title: "목표", value: model.plan.goal?.name ?? "없음") {
                            if model.plan.goal == nil {
                                createsGoal = true
                            } else {
                                showsGoal = true
                            }
                        }
                        PanelLine()
                    }
                    SettingRow(title: "캐릭터", value: model.companion.name, action: pickCompanion)
                    PanelLine()
                    SettingRow(title: "가계부 통화", value: currency.name) { picksCurrency = true }
                }
                PanelRows {
                    SettingRow(title: "빠진 결제 찾기", value: "PayPay") {
                        model.refreshNow()
                        findsMissing = true
                    }
                    PanelLine()
                    reminderRow
                }
            }
            .padding(.top, Spacing.near)
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.listEnd)
        }
        .fadesUnderTabBar()
        .background { PageBackground() }
        .statusBar(isOnBrightScene: false)
        .goalScreens(model: model, isCreating: $createsGoal, isShown: $showsGoal)
        .navigationDestination(isPresented: $showsRecurring) { RecurringView(model: model) }
        .fullScreenCover(isPresented: $findsMissing) {
            asksReminder = hasCompared && !reminder.wasAsked
            hasCompared = false
        } content: {
            MissingView(model: model, paid: opening.amount) { hasCompared = true }
        }
        .alert("일주일에 한 번 알려드릴까요?", isPresented: $asksReminder) {
            Button("알려주세요") { turnOnReminder() }
            Button("괜찮아요", role: .cancel) { reminder.markAsked() }
        } message: {
            Text("일요일 저녁 8시에 빠진 결제를 찾아보라고 알려요. 설정에서 언제든 끌 수 있어요.")
        }
        .alert("아이폰에서 알림이 꺼져 있어요", isPresented: $isReminderBlocked) {
            Button("설정 열기") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    openURL(url)
                }
            }
            Button("닫기", role: .cancel) {}
        } message: {
            Text("설정에서 알림을 허용한 뒤에 다시 켜 주세요.")
        }
        .sheet(isPresented: $picksStartDay) { StartDaySheet(model: model) }
        .sheet(isPresented: $picksCurrency) {
            showsChange = hasChanged && changedBudget != nil
            hasChanged = false
        } content: {
            CurrencySheet(model: model) { hasChanged = true }
        }
        .alert(
            "가계부를 \(currency.toward) 바꿨어요", isPresented: $showsChange, presenting: changedBudget
        ) { _ in
            Button("그대로 쓰기", role: .cancel) {}
            Button("생활비 고치기") {
                editBudget(
                    model.plan.firstMonth(on: model.today) == nil ? .monthly : .firstMonth)
            }
        } message: {
            Text("\($0)\(currency.particle("이", "가")) 됐어요.")
        }
    }

    private var reminderRow: some View {
        Toggle(
            isOn: Binding(
                get: { reminder.isOn },
                set: { if $0 { turnOnReminder() } else { reminder.turnOff() } })
        ) {
            VStack(alignment: .leading, spacing: Spacing.lines) {
                Text("빠진 결제 확인 알림")
                    .typeStyle(.label)
                    .foregroundStyle(Palette.text)
                Text("매주 일요일 저녁 8시")
                    .typeStyle(.caption)
                    .foregroundStyle(Palette.secondaryText)
            }
        }
        .tint(Palette.accent)
        .padding(.vertical, Spacing.near)
        .frame(minHeight: Size.settingRow)
    }

    private func turnOnReminder() {
        Task { isReminderBlocked = await !reminder.turnOn() }
    }
}

/// 한 달 생활비가 든 물결 카드.
private struct BudgetCard: View {
    /// 아직 정하지 않았으면 `nil`.
    let amount: String?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Spacing.blocks) {
            VStack(alignment: .leading, spacing: Spacing.lines) {
                Text("한 달 생활비")
                    .typeStyle(.label)
                    .foregroundStyle(Palette.cardText)
                if let amount {
                    Amount(amount, style: .amount)
                } else {
                    Text("아직 안 정했어요")
                        .typeStyle(.sheetTitle)
                        .foregroundStyle(Palette.text)
                }
            }
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize {
                IconView(icon: .coins, size: Size.cardIcon, isOnCard: true)
            }
        }
        .waveCard()
        .contentShape(Rectangle())
    }
}

/// 줄 여러 개가 든 상자.
struct PanelRows<Rows: View>: View {
    @ViewBuilder let rows: Rows

    var body: some View {
        VStack(spacing: 0) { rows }
            .padding(.vertical, Spacing.tight)
            .padding(.horizontal, Spacing.panelSide)
            .panelBackground()
    }
}

/// 이름과 값 한 줄. 누를 수 없는 줄이면 `action`이 `nil`이다.
struct SettingRow: View {
    let title: String
    let value: String
    let action: (() -> Void)?

    var body: some View {
        if let action {
            Button(action: action) { row }
                .buttonStyle(.plain)
        } else {
            row.accessibilityElement(children: .combine)
        }
    }

    private var row: some View {
        HStack(spacing: Spacing.near) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.near) {
                    titleText
                    Spacer(minLength: 0)
                    valueText
                }
                VStack(alignment: .leading, spacing: 0) {
                    titleText
                    valueText
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if action != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: Size.chevron, weight: .semibold))
                    .foregroundStyle(Palette.chevron)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Spacing.near)
        .frame(minHeight: Size.settingRow)
        .contentShape(Rectangle())
    }

    private var titleText: some View {
        Text(title)
            .typeStyle(.label)
            .foregroundStyle(Palette.text)
    }

    private var valueText: some View {
        Text(value)
            .typeStyle(.label)
            .amountFits()
            .foregroundStyle(Palette.value)
    }
}
