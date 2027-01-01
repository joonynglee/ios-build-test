import SwiftUI
import WalletCore

/// 생활비가 매달 며칠에 새로 시작하는지 고르는 시트. 고르기만 해서는 바뀌지 않고, 버튼을 눌러야 바뀐다.
struct StartDaySheet: View {
    let model: WalletModel

    @State private var picked: Int
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss

    init(model: WalletModel) {
        self.model = model
        _picked = State(initialValue: model.plan.startDay)
    }

    private var isSame: Bool { picked == model.plan.startDay }

    /// 고른 날로 바꾸면 이번 기간이 어떻게 되는지.
    private var result: String {
        if isSame { return "지난 내역과 분석도 이 날을 기준으로 나눠서 보여줘요." }
        guard model.status != nil else { return "한 달 생활비를 정하면 이 날부터 나눠 써요." }
        let (cycle, isUndone) = model.previewStartDay(picked)
        if isUndone { return "바꾸기 전으로 돌아가요. 이번 생활비도 처음 금액으로 돌아가요." }
        let next = cycle.end.adding(days: 1)
        return "이번 생활비는 \(cycle.endText)까지 쓰고, \(next.month)월 \(next.day)일에 새로 시작해요. "
            + "오늘 쓸 수 있는 돈과 지난 결과는 그대로예요."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("생활비 시작일")
                .typeStyle(.sheetTitle)
                .foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
            Text("월급날에 맞추면 다음 월급날 전까지 나눠 써요")
                .typeStyle(.note)
                .foregroundStyle(Palette.secondaryText)
                .padding(.top, Spacing.tight)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0
            ) {
                ForEach(CycleStart.choices.filter { $0 != CycleStart.lastDay }, id: \.self) {
                    cell($0)
                }
            }
            .padding(.top, Spacing.blocks)
            cell(CycleStart.lastDay)
            Text(result)
                .typeStyle(.note)
                .foregroundStyle(Palette.secondaryText)
                .padding(.top, Spacing.blocks)
            SaveButton(
                title: isSame ? "지금 쓰는 시작일이에요" : "\(monthlyDayText(picked))로 바꾸기",
                isReady: !isSame, action: save
            )
            .padding(.top, Spacing.box)
        }
        .saveFailedAlert(isPresented: $saveFailed)
        .fittedSheet(isTall: true)
    }

    private func cell(_ day: Int) -> some View {
        let isOn = day == picked
        return Button {
            picked = day
        } label: {
            Text(day == CycleStart.lastDay ? "매달 말일" : "\(day)")
                .typeStyle(isOn ? .rowTitle : .label)
                .amountFits()
                .foregroundStyle(isOn ? Palette.onLight : Palette.text)
                .frame(maxWidth: .infinity, minHeight: Size.touch)
                .background {
                    RoundedRectangle(cornerRadius: Radius.day, style: .continuous)
                        .fill(Palette.light)
                        .opacity(isOn ? 1 : 0)
                }
                .contentShape(Rectangle())
                .animation(Motion.pick, value: isOn)
        }
        .buttonStyle(.press)
        .accessibilityLabel(monthlyDayText(day))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func save() {
        do {
            try model.setStartDay(picked)
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}
