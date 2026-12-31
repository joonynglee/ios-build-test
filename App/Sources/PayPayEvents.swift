import Foundation
import WalletCore

/// 단축어가 넘겨준 PayPay 알림과, PayPay를 닫은 일을 처리한다(SPEC.md 2번). 앱 화면을 열지 않는다.
@MainActor
enum PayPayEvents {
    private static let entryKey = "entry"
    private static let closedKey = "closedAt"
    private static let zoneKey = "timeZone"
    /// 답하지 않은 "방금 결제했어요?"는 마지막 하나만 남긴다.
    private static let closedID = "paypay-closed"

    /// 저장된 기록을 연다. 앱이 켜져 있어도 늘 최신 기록 위에 더한다(`WalletStore.update`).
    private static func open() throws -> WalletModel {
        let store = try WalletStore()
        let saved = try store.read()
        let wallet = WalletModel(
            ledger: saved.ledger, plan: saved.plan, rates: store.rates(),
            companion: store.companion(), store: store,
            // 뒤에서 잠깐 도는 동안에는 인터넷에 연결하지 않는다. 환율은 앱을 열 때 받는다.
            rateSource: { _ in throw URLError(.notConnectedToInternet) })
        wallet.payRecurring()
        return wallet
    }

    // MARK: PayPay 알림이 왔을 때

    static func received(_ body: String, at date: Date) async {
        let reading = PayPayNotification.read(
            body, receivedAt: date, timeZone: .autoupdatingCurrent)
        guard reading != .ignored else { return }
        guard case .transaction(let payment) = reading else {
            await Notices.post(
                UUID().uuidString, title: "PayPay 알림을 읽지 못했어요", body: "앱을 열어 직접 입력해 주세요")
            return
        }
        await record(payment, purpose: nil)
    }

    // MARK: PayPay를 닫았을 때

    static func closed(at date: Date) async {
        guard WalletStore.isSetUp, let wallet = try? open(),
            wallet.ledger.shouldAskAfterClosingPayPay(at: date)
        else { return }
        await askAmount("방금 결제했어요?", closedAt: date, timeZone: .autoupdatingCurrent)
    }

    private static func askAmount(_ title: String, closedAt: Date, timeZone: TimeZone) async {
        await Notices.post(
            closedID, title: title, body: "968 점심처럼 답해 주세요", reply: .payment,
            info: [
                closedKey: String(closedAt.timeIntervalSince1970), zoneKey: timeZone.identifier,
            ])
    }

    // MARK: 답장

    static func replied(_ text: String, to kind: Notices.Reply, info: [String: String]) async {
        switch kind {
        case .purpose:
            guard !text.isBlank, let id = info[entryKey].flatMap(UUID.init(uuidString:))
            else { return }
            do { try open().setPurpose(text, for: id) } catch { await tellFailure() }
        case .payment:
            guard let seconds = info[closedKey].flatMap(TimeInterval.init),
                let timeZone = info[zoneKey].flatMap(TimeZone.init(identifier:))
            else { return }
            let closedAt = Date(timeIntervalSince1970: seconds)
            switch PayPayReply.read(text, closedAt: closedAt, timeZone: timeZone) {
            case .askAmount:
                await askAmount("금액을 알 수 없어요", closedAt: closedAt, timeZone: timeZone)
            case .payment(let payment, let purpose):
                await record(payment, purpose: purpose)
            }
        }
    }

    // MARK: 적기

    /// - Parameter purpose: 답장에 적은 용도. 적지 않았으면 `nil`.
    private static func record(_ payment: WalletCore.Transaction, purpose: String?) async {
        guard WalletStore.isSetUp else {
            await Notices.post(
                UUID().uuidString, title: "결제를 적지 못했어요", body: "앱을 열어 캐릭터를 먼저 골라 주세요")
            return
        }
        let wallet: WalletModel
        let state: Ledger.State
        do {
            wallet = try open()
            // 이미 적은 결제면 조용히 넘어간다.
            guard case .saved(let saved) = try wallet.record(payment) else { return }
            state = saved
            if let purpose { try wallet.setPurpose(purpose, for: payment.id) }
        } catch {
            await tellFailure()
            return
        }
        if case .askingDuplicate = state {
            await Notices.post(
                payment.id.uuidString, title: "중복인가요?", body: "아직 예산에 넣지 않았어요. 앱에서 답해 주세요")
            return
        }
        let info = [entryKey: payment.id.uuidString]
        let label = wallet.ledger.entries.first { $0.id == payment.id }?.purposeLabel
        if let label {
            await Notices.post(
                payment.id.uuidString, title: "\(label.withDirectionParticle) 기록했어요",
                body: "다르면 답장해서 고쳐 주세요", reply: .purpose, info: info)
        } else {
            await Notices.post(
                payment.id.uuidString, title: wallet.companion.question(wallet.shape),
                body: "답장하면 용도를 적어요", reply: .purpose, info: info)
        }
    }

    private static func tellFailure() async {
        await Notices.post(
            UUID().uuidString, title: "저장하지 못했어요", body: "앱을 열어 직접 입력해 주세요")
    }
}
