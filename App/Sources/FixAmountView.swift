import SwiftUI
import WalletCore

/// 다른 통화로 적은 결제에서 실제로 빠져나간 돈을 적는다. 가계부 통화의 금액이다.
struct FixAmountView: View {
    let model: WalletModel
    let entry: Ledger.Entry

    @State private var input: AmountInput
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss

    init(model: WalletModel, entry: Ledger.Entry) {
        self.model = model
        self.entry = entry
        _input = State(initialValue: AmountInput(model.currency))
    }

    var body: some View {
        AmountScreen(
            title: "금액 고치기", label: "실제로 빠져나간 돈", saveTitle: "금액 저장",
            icon: PurposeIcon(entry.purposeLabel), input: $input, save: save,
            detailsHeight: Size.notes
        ) {
            Text("카드사 환율과 수수료 때문에 조금 다를 수 있어요.\n카드 명세서에 나온 금액을 적어주세요.")
                .typeStyle(.note)
                .foregroundStyle(Palette.value)
                .padding(.horizontal, Spacing.textSide)
        }
        .saveFailedAlert(isPresented: $saveFailed)
    }

    private func save() {
        do {
            try model.setActualAmount(input.amount, for: entry.id)
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}
