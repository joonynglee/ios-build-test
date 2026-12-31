import Observation
import UIKit
import WalletCore

/// 공유한 이미지를 읽고 적는 순서. 규칙은 SPEC.md 2번 "공유해서 적기".
@MainActor @Observable
final class ShareModel {
    enum Step {
        case reading
        /// 확실히 읽지 못한 것이 있다. 아직 저장하지 않았다.
        case checking(PayPayReceipt.Draft)
        /// 저장했다. 무엇을 보여줄지는 `Ledger.sharedStep`이 정한다.
        case saved(UUID)
        case told(Notice)
    }

    enum Notice {
        case notPayment, unreadable, alreadyRecorded, notSetUp, cannotOpen, saveFailed
    }

    private(set) var step = Step.reading
    /// 저장소를 열기 전에는 `nil`.
    private(set) var wallet: WalletModel?
    private let image: NSItemProvider?

    init(image: NSItemProvider?) { self.image = image }

    func start() async {
        guard wallet == nil else { return }
        guard WalletStore.isSetUp else {
            step = .told(.notSetUp)
            return
        }
        let wallet: WalletModel
        do {
            let store = try WalletStore()
            let saved = try store.read()
            wallet = WalletModel(
                ledger: saved.ledger, plan: saved.plan, rates: store.rates(),
                companion: store.companion(), store: store,
                // 공유 화면은 인터넷에 연결하지 않는다. 환율은 앱을 열 때 받는다.
                rateSource: { _ in throw URLError(.notConnectedToInternet) })
        } catch {
            step = .told(.cannotOpen)
            return
        }
        self.wallet = wallet
        // 오늘 나간 정기 결제가 있으면 먼저 적어야 오늘 남은 돈이 앱과 같다.
        wallet.payRecurring()

        guard let image, let picture = await load(image),
            let lines = try? await ReceiptReader.lines(in: picture)
        else {
            step = .told(.unreadable)
            return
        }
        for line in lines { ReceiptReader.note("\(line)") }
        wallet.refreshNow()
        switch PayPayReceipt.read(lines, now: wallet.now, timeZone: wallet.timeZone) {
        case .notPayment: step = .told(.notPayment)
        case .needsCheck(let draft): step = .checking(draft)
        case .payment(let payment):
            do { try record(payment) } catch { step = .told(.saveFailed) }
        }
    }

    /// 사용자가 확인하거나 고친 금액과 시각으로 적는다.
    func record(_ draft: PayPayReceipt.Draft, amount: Int, occurredAt: Date) throws {
        guard let wallet,
            let payment = draft.payment(
                amount: amount, occurredAt: occurredAt, timeZone: wallet.timeZone)
        else { throw Ledger.Failure.notAllowed }
        try record(payment)
    }

    private func record(_ payment: WalletCore.Transaction) throws {
        guard let wallet else { return }
        switch try wallet.record(payment) {
        case .saved: step = .saved(payment.id)
        case .alreadyRecorded: step = .told(.alreadyRecorded)
        }
    }

    private func load(_ provider: NSItemProvider) async -> UIImage? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: UIImage.self) { image, _ in
                continuation.resume(returning: image as? UIImage)
            }
        }
    }
}
