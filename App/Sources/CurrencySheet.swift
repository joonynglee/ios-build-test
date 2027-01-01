import SwiftUI
import WalletCore

/// 가계부 통화를 고르는 시트. 고르기만 해서는 바뀌지 않고, 버튼을 눌러야 바뀐다.
struct CurrencySheet: View {
    let model: WalletModel
    /// 바꾼 뒤에 부른다. 그냥 닫으면 부르지 않는다.
    let changed: () -> Void

    @State private var picked: Currency
    @State private var isChanging = false
    @State private var hasNoRates = false
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss

    init(model: WalletModel, changed: @escaping () -> Void) {
        self.model = model
        self.changed = changed
        _picked = State(initialValue: model.currency)
    }

    private var isSame: Bool { picked == model.currency }

    private var buttonTitle: String {
        if isChanging { return "바꾸는 중이에요" }
        return isSame ? "지금 쓰는 통화예요" : "\(picked.toward) 바꾸기"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("가계부 통화")
                .typeStyle(.sheetTitle)
                .foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
            Text("어떤 돈으로 써도 이 통화로 바꿔서 더해요")
                .typeStyle(.note)
                .foregroundStyle(Palette.secondaryText)
                .padding(.top, Spacing.tight)
            PanelRows {
                ForEach(Currency.allCases, id: \.self) {
                    if $0 != Currency.allCases.first { PanelLine() }
                    row($0)
                }
            }
            .animation(Motion.pick, value: picked)
            .padding(.top, Spacing.blocks)
            .disabled(isChanging)
            Text(
                isSame
                    ? "물건을 살 때마다 다른 통화로도 적을 수 있어요."
                    : "생활비, 목표, 지난 기록이 모두 바뀌어 보여요. 처음에 적은 금액은 지워지지 않아요."
            )
            .typeStyle(.note)
            .foregroundStyle(Palette.secondaryText)
            .padding(.top, Spacing.near)
            SaveButton(
                title: buttonTitle, isReady: !isSame && !isChanging, isWorking: isChanging,
                action: change
            )
            .padding(.top, Spacing.box)
        }
        .interactiveDismissDisabled(isChanging)
        .alert("환율을 받지 못했어요", isPresented: $hasNoRates) {
            Button("확인") {}
        } message: {
            Text("아직 아무것도 바뀌지 않았어요. 인터넷 연결을 확인하고 다시 눌러 주세요.")
        }
        .saveFailedAlert(isPresented: $saveFailed)
        .fittedSheet(isTall: true)
    }

    private func row(_ choice: Currency) -> some View {
        Button {
            picked = choice
        } label: {
            HStack(spacing: Spacing.near) {
                Text(choice.name)
                    .typeStyle(choice == picked ? .rowTitle : .label)
                    .foregroundStyle(Palette.text)
                Text(choice.country)
                    .typeStyle(.caption)
                    .foregroundStyle(Palette.secondaryText)
                Spacer(minLength: 0)
                if choice == picked {
                    Image(systemName: "checkmark")
                        .font(.system(size: Size.checkmark, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: Size.settingRow)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(choice == picked ? .isSelected : [])
    }

    private func change() {
        isChanging = true
        Task {
            defer { isChanging = false }
            do {
                try await model.changeCurrency(to: picked)
                changed()
                dismiss()
            } catch WalletModel.Failure.noRates {
                hasNoRates = true
            } catch {
                saveFailed = true
            }
        }
    }
}
