import SwiftUI
import WalletCore

/// 결제 앱 위에 아래쪽 카드로 뜨는 화면. 모습은 docs/design.md 6장과 docs/screens/next/share.png.
struct ShareView: View {
    private enum Cover: Identifiable {
        /// 저장하기 전에 금액과 시각을 적는다.
        case draft(PayPayReceipt.Draft)
        /// 저장한 기록을 고친다.
        case entry(Ledger.Entry)

        var id: String {
            switch self {
            case .draft: "draft"
            case .entry(let entry): entry.id.uuidString
            }
        }
    }

    let model: ShareModel
    let close: () -> Void

    @State private var cover: Cover?
    @State private var saveFailed = false
    @State private var height: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottom) {
            // 카드 바깥을 누르면 닫는다. 저장한 기록은 그대로 남는다.
            Palette.dim
                .ignoresSafeArea()
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            // 내용만큼만 올라오고, 글자가 커서 넘치면 안에서 민다.
            ScrollView {
                card
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.isOnSheet, true)
                    .glides(Motion.page, value: stage)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { new in
                        // 처음 높이는 바로 맞추고, 다음 카드로 넘어갈 때는 늘어나거나 줄어든다.
                        let moves = height > 0 && !reduceMotion
                        withAnimation(moves ? Motion.page : nil) { height = new }
                    }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: height)
            .background(Palette.sheet)
            .clipShape(RoundedRectangle(cornerRadius: Radius.shareCard, style: .continuous))
            .padding(Spacing.shareCard)
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .preferredColorScheme(.dark)
        .task { await model.start() }
        .fullScreenCover(item: $cover) { cover in
            if let wallet = model.wallet {
                switch cover {
                case .draft(let draft):
                    ShareDraftView(wallet: wallet, draft: draft) {
                        try model.record(draft, amount: $0, occurredAt: $1)
                    }
                case .entry(let entry): AddPaymentView(model: wallet, editing: entry, confirmsDelete: true) {}
                }
            }
        }
        .saveFailedAlert(isPresented: $saveFailed)
    }

    /// 지금 보여주는 카드. 바뀌면 앞의 카드가 사라지면서 다음 카드가 나타난다.
    private var stage: Int {
        switch model.step {
        case .reading: 0
        case .checking: 1
        case .told: 2
        case .saved(let id):
            switch model.wallet?.ledger.sharedStep(for: id) {
            case .asksDuplicate: 3
            case .asksPurpose: 4
            case .recorded: 5
            case .finished, nil: 6
            }
        }
    }

    @ViewBuilder private var card: some View {
        switch model.step {
        case .reading: ReadingCard()
        case .checking(let draft):
            if let wallet = model.wallet {
                CheckCard(
                    wallet: wallet, draft: draft, cancel: close, fix: { cover = .draft(draft) }
                ) { amount, date in
                    attempt { try model.record(draft, amount: amount, occurredAt: date) }
                }
            }
        case .saved(let id):
            if let wallet = model.wallet { savedCard(id, wallet) }
        case .told(let notice): NoticeCard(title: notice.title, detail: notice.detail, close: close)
        }
    }

    @ViewBuilder private func savedCard(_ id: UUID, _ wallet: WalletModel) -> some View {
        if let entry = wallet.ledger.entries.first(where: { $0.id == id }) {
            switch wallet.ledger.sharedStep(for: id) {
            case .recorded(let purpose):
                RecordedCard(
                    wallet: wallet, entry: entry, purpose: purpose, fix: { cover = .entry(entry) },
                    undo: { attempt { try wallet.deletePayment(id) } }, close: close)
            case .asksPurpose:
                AskPurposeCard(
                    wallet: wallet, entry: entry, fix: { cover = .entry(entry) },
                    cancel: {
                        attempt {
                            try wallet.deletePayment(id)
                            close()
                        }
                    }
                ) { purpose in
                    attempt { try wallet.setPurpose(purpose, for: id) }
                }
            case .asksDuplicate(let original):
                DuplicateCard(wallet: wallet, entry: entry, original: original) { isSeparate in
                    attempt {
                        try wallet.answerDuplicate(id, isSeparate: isSeparate)
                        if !isSeparate { close() }
                    }
                }
            case .finished: EmptyView()
            }
        } else {
            NoticeCard(title: "기록을 되돌렸어요", detail: "이 결제는 저장하지 않았어요", close: close)
        }
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch { saveFailed = true }
    }
}

extension ShareModel.Notice {
    var title: String {
        switch self {
        case .notPayment: "결제 완료 화면이 아니에요"
        case .alreadyRecorded: "이미 적은 결제예요"
        case .unreadable: "이미지를 읽지 못했어요"
        case .notSetUp: "앱을 먼저 열어 주세요"
        case .cannotOpen: "기록을 열 수 없어요"
        case .saveFailed: "저장하지 못했어요"
        }
    }

    var detail: String {
        switch self {
        case .notPayment: "저장하지 않았어요. PayPay에서 결제가 끝난 화면을 공유해 주세요"
        case .alreadyRecorded: "한 번만 남겨 뒀어요"
        case .unreadable: "저장하지 않았어요. 다시 공유하거나 지갑 앱에서 직접 입력해 주세요"
        case .notSetUp: "저장하지 않았어요. 지갑 앱에서 캐릭터를 고른 뒤에 다시 공유해 주세요"
        case .cannotOpen: "저장하지 않았어요. 지갑 앱을 열어 확인해 주세요. 저장된 기록은 지우지 않았어요"
        case .saveFailed: "아이폰의 저장 공간이 남아 있는지 확인하고 다시 공유해 주세요"
        }
    }
}
