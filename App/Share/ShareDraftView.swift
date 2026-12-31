import SwiftUI
import WalletCore

/// 저장하기 전에 금액과 결제 시각을 적는다. 읽은 것은 채워 둔다.
struct ShareDraftView: View {
    let wallet: WalletModel
    let save: (Int, Date) throws -> Void

    @State private var input: AmountInput
    @State private var date: Date
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss

    init(
        wallet: WalletModel, draft: PayPayReceipt.Draft,
        save: @escaping (Int, Date) throws -> Void
    ) {
        self.wallet = wallet
        self.save = save
        // PayPay는 늘 엔이다.
        _input = State(
            initialValue: draft.amount.map { AmountInput(Money($0, .yen)) } ?? AmountInput(.yen))
        _date = State(initialValue: draft.occurredAt ?? wallet.now)
    }

    private var dayText: String { Day(date, in: wallet.timeZone).text(today: wallet.today) }

    var body: some View {
        AmountScreen(
            title: "결제 고치기", label: "\(dayText)\(dayText == "오늘" ? "" : "에") 쓴 돈",
            saveTitle: "지출 저장", companion: wallet.companion, input: $input,
            save: {
                do {
                    try save(input.amount, date)
                    dismiss()
                } catch {
                    saveFailed = true
                }
            }
        ) {
            DateBox(
                date: Binding(get: { date }, set: { date = min($0, wallet.now) }),
                dayText: dayText, latest: wallet.now, timeZone: wallet.timeZone,
                companion: wallet.companion, willOpen: {})
        }
        .saveFailedAlert(isPresented: $saveFailed)
    }
}
