import SwiftUI
import WalletCore

/// 설정. 되는 것만 보여준다. 빠진 결제 알림은 만든 뒤에 줄을 더한다.
struct SettingsView: View {
    let model: WalletModel
    let opening: Opening
    let pickCompanion: () -> Void
    let editBudget: (BudgetEdit) -> Void

    @State private var picksCurrency = false
    @State private var createsGoal = false
    @State private var showsGoal = false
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
            VStack(alignment: .leading, spacing: 0) {
                Text("설정")
                    .typeStyle(.title)
                    .foregroundStyle(Palette.text)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, Spacing.aboveButtons)
                SettingRow(
                    title: "한 달 생활비",
                    value: model.plan.monthlyAmount(on: model.today)?.text(currency)
                        ?? "아직 안 정했어요"
                ) {
                    editBudget(.monthly)
                }
                if let first = model.plan.firstMonth(on: model.today) {
                    SettingRow(
                        title: "\(model.cycle.endText)까지 쓸 돈",
                        value: first.amount.text(currency)
                    ) {
                        editBudget(.firstMonth)
                    }
                }
                SettingRow(title: "생활비 시작일", value: "매달 \(monthlyDayText(model.plan.startDay))") {
                    picksStartDay = true
                }
                SettingRow(
                    title: "정기 결제",
                    value: model.plan.recurring.isEmpty ? "없음" : "\(model.plan.recurring.count)개"
                ) {
                    showsRecurring = true
                }
                SettingRow(title: "가계부 통화", value: currency.name) { picksCurrency = true }
                // 생활비를 정하기 전에는 목표를 계산할 수 없다.
                if model.status != nil {
                    SettingRow(title: "목표", value: model.plan.goal?.name ?? "없음") {
                        if model.plan.goal == nil { createsGoal = true } else { showsGoal = true }
                    }
                }
                SettingRow(title: "캐릭터", value: model.companion.name, action: pickCompanion)
            }
            .padding(.top, Spacing.aboveTitle)
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.listEnd)
        }
        .background(Palette.background)
        .goalScreens(model: model, isCreating: $createsGoal, isShown: $showsGoal)
        .navigationDestination(isPresented: $showsRecurring) { RecurringView(model: model) }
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
}

private struct SettingRow: View {
    let title: String
    let value: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.rowPadding) {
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
                Image(systemName: "chevron.right")
                    .font(.system(size: Size.chevron, weight: .semibold))
                    .foregroundStyle(Palette.chevron)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Spacing.near)
            .frame(minHeight: Size.settingRow)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var titleText: some View {
        Text(title)
            .typeStyle(.rowTitle)
            .foregroundStyle(Palette.text)
    }

    private var valueText: some View {
        Text(value)
            .typeStyle(.rowLabel)
            .amountFits()
            .foregroundStyle(Palette.secondaryText)
    }
}
