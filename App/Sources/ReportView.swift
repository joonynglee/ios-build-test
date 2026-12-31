import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers
import WalletCore

/// 내역의 "분석". 숫자는 모두 WalletCore의 `MonthAnalysis`가 계산하고, 여기서는 말로 옮긴다.
struct ReportView: View {
    let model: WalletModel
    let player: ScenePlayer
    /// 보고 있는 기간.
    let cycle: Cycle
    let addPayment: () -> Void

    private var isNow: Bool { cycle.contains(model.today) }
    private var cycleText: String { cycle.text(today: model.today) }

    /// "이번 달", "11월", "이번 기간", "12월 25일~1월 24일"
    private var name: String {
        isNow ? cycle.nowText : cycleText
    }

    var body: some View {
        let analysis = model.analysis(of: cycle)
        if analysis.uses.isEmpty {
            empty
        } else {
            VStack(alignment: .leading, spacing: 0) {
                if let comparison = analysis.comparison {
                    Note(
                        title: title(of: comparison), detail: detail(of: comparison),
                        style: .section
                    )
                    .padding(.top, Spacing.underTitleBar)
                }
                header("어디에 썼나")
                    .padding(.top, Spacing.reportSections)
                UseBars(uses: analysis.uses, rest: analysis.rest, currency: model.currency)
                    .padding(.top, Spacing.blocks)
                if analysis.growth != nil || analysis.shop != nil {
                    header("눈에 띄는 점")
                        .padding(.top, Spacing.reportSections)
                    VStack(alignment: .leading, spacing: Spacing.aboveResults) {
                        if let growth = analysis.growth, let comparison = analysis.comparison {
                            Note(
                                title: title(of: growth, since: comparison),
                                detail: "\(name) \(growth.use.count)번, "
                                    + growth.use.amount.text(model.currency))
                        }
                        if let shop = analysis.shop {
                            Note(
                                title: "\(shop.name)에 \(shop.count)번 갔어요",
                                detail: "모두 \(shop.amount.text(model.currency))")
                        }
                    }
                    .padding(.top, Spacing.blocks)
                }
                if let kept = analysis.kept {
                    KeptCard(kept: kept, monthText: cycleText, player: player)
                        .padding(.top, Spacing.reportSections)
                        // 기간을 옮기거나 지난 기록을 고치면 그에 맞는 모습으로 새로 시작한다.
                        .id([cycle.start.year, cycle.start.month, cycle.start.day, kept.days, kept.total])
                        .id(ObjectIdentifier(player))
                }
            }
        }
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .typeStyle(.section)
            .foregroundStyle(Palette.text)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: 문장

    /// "11월 이맘때" 또는 끝난 달이면 "10월". 달력의 한 달이 아니면 "지난 기간".
    private func when(_ comparison: MonthAnalysis.Comparison) -> String {
        let previous = model.plan.cycle(on: comparison.previousDay)
        let name =
            previous.isCalendarMonth ? previous.start.monthText(today: model.today) : "지난 기간"
        return name + (isNow ? " 이맘때" : "")
    }

    private func title(of comparison: MonthAnalysis.Comparison) -> String {
        let difference = comparison.difference
        if difference == 0 { return "\(when(comparison))보다 더도 덜도 안 썼어요" }
        let amount = abs(difference).text(model.currency)
        return "\(when(comparison))보다 \(amount) \(difference < 0 ? "덜" : "더") 썼어요"
    }

    private func detail(of comparison: MonthAnalysis.Comparison) -> String {
        func part(_ day: Day, _ amount: Int) -> String {
            let isWholeMonth = !isNow && model.plan.cycle(on: day).isCalendarMonth
            return day.monthText(today: model.today) + (isWholeMonth ? " " : " \(day.day)일까지 ")
                + amount.text(model.currency)
        }
        return part(comparison.day, comparison.spent) + ", "
            + part(comparison.previousDay, comparison.previousSpent)
    }

    private func title(
        of growth: MonthAnalysis.Growth, since comparison: MonthAnalysis.Comparison
    ) -> String {
        "\((growth.use.name ?? "미정").withSubjectParticle) \(when(comparison))보다 "
            + "\(growth.increase.text(model.currency)) 늘었어요"
    }

    // MARK: 기록 없음

    /// 기록은 있는데 예산에 들어간 것이 없을 수도 있다(환율을 기다리거나 전부 환불받은 결제).
    private var hasPayments: Bool {
        model.ledger.entries.contains {
            $0.transaction.kind == .payment && cycle.contains($0.transaction.day)
        }
    }

    private var empty: some View {
        VStack(spacing: Spacing.tight) {
            Text(
                hasPayments
                    ? "예산에 넣은 기록이 아직 없어요"
                    : isNow ? "\(cycleText) 기록이 아직 없어요" : "\(cycleText) 기록이 없어요"
            )
            .typeStyle(.section)
            .foregroundStyle(Palette.text)
            if isNow, !hasPayments {
                Text("돈을 쓰면 어디에 썼는지 정리해 드려요")
                    .typeStyle(.note)
                    .foregroundStyle(Palette.secondaryText)
                Button(action: addPayment) { SecondaryLabel(title: "직접 입력", isWide: false) }
                    .buttonStyle(.plain)
                    .padding(.top, Spacing.box)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.emptyReport)
    }
}

/// 한 문장과 그 아래의 작은 설명.
private struct Note: View {
    let title: String
    let detail: String
    var style = TypeStyle.rowTitle

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lines) {
            Text.sentence(title)
                .typeStyle(style)
                .foregroundStyle(Palette.text)
            Text.sentence(detail)
                .typeStyle(.caption)
                .foregroundStyle(Palette.caption)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: 어디에 썼나

private struct UseBars: View {
    let uses: [MonthAnalysis.Use]
    let rest: MonthAnalysis.Rest?
    let currency: Currency

    private var most: Int { max(uses.first?.amount ?? 0, rest?.amount ?? 0) }

    var body: some View {
        VStack(spacing: Spacing.box) {
            ForEach(Array(uses.enumerated()), id: \.offset) { index, use in
                row(use.name ?? "미정", count: use.count, amount: use.amount, isFirst: index == 0)
            }
            if let rest {
                row("나머지 \(rest.kinds)가지", count: nil, amount: rest.amount, isFirst: false)
            }
        }
    }

    private func row(_ name: String, count: Int?, amount: Int, isFirst: Bool) -> some View {
        VStack(spacing: Spacing.aboveCaption) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.near) {
                Text(name)
                    .typeStyle(.rowTitle)
                    .foregroundStyle(Palette.text)
                if let count {
                    Text("\(count)번")
                        .typeStyle(.caption)
                        .foregroundStyle(Palette.caption)
                        .fixedSize()
                }
                Spacer(minLength: Spacing.near)
                Text(amount.text(currency))
                    .typeStyle(.rowAmount)
                    .monospacedDigit()
                    .amountFits()
                    .foregroundStyle(Palette.text)
                    .layoutPriority(1)
            }
            // 그릴 때만 쓰는 비율이고 금액 계산에는 쓰지 않는다. 아주 적어도 조금은 보이게 한다.
            RatioBar(
                ratio: max(Size.lowRatio, CGFloat(amount) / CGFloat(most)),
                fill: isFirst ? Palette.text : Palette.bar, track: .clear)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: 하루 몫을 지킨 날

private struct KeptCard: View {
    let kept: MonthAnalysis.Kept
    let monthText: String

    @State private var player: ScenePlayer
    @State private var isVisible = false

    init(kept: MonthAnalysis.Kept, monthText: String, player: ScenePlayer) {
        self.kept = kept
        self.monthText = monthText
        _player = State(
            initialValue: ScenePlayer(
                sharing: player, shape: kept.shape, line: Self.success(kept)))
    }

    /// 말풍선. 금액은 넣지 않는다.
    private static func success(_ kept: MonthAnalysis.Kept) -> String {
        "\(kept.total)일 중 \(kept.days)일 성공"
    }

    private var shared: SharedPicture {
        SharedPicture(
            companion: player.companion, shape: kept.shape, text: Self.success(kept))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.blocks) {
            Note(
                title: "\(kept.total)일 중 \(kept.days)일은 하루 몫을 지켰어요",
                detail: "\(monthText)의 \(player.companion.name)는 이런 모습이에요", style: .section)
            SceneView(
                player: player, isShown: isVisible,
                bubbleTop: SceneMetrics.cardTop + SceneMetrics.cardBubbleTop
            )
            .croppedToCard()
            .padding(.horizontal, -Spacing.screen)
            .onScrollVisibilityChange(threshold: 0.05) { isVisible = $0 }
            ShareLink(
                item: shared,
                preview: SharePreview(
                    "\(monthText)의 \(player.companion.name)",
                    image: Image(player.companion.imageName(kept.shape)))
            ) {
                SecondaryLabel(title: "금액 빼고 공유")
            }
            .buttonStyle(.plain)
        }
        #if DEBUG
            .task { SampleData.save(shared) }
        #endif
    }
}

extension View {
    /// 장면에서 캐릭터가 있는 가운데만 남긴다.
    fileprivate func croppedToCard(width: CGFloat? = nil) -> some View {
        offset(y: -SceneMetrics.cardTop)
            .frame(width: width, height: SceneMetrics.cardHeight, alignment: .top)
            .clipped()
    }
}

/// 공유하는 그림. 캐릭터와 지킨 날 수만 있고 금액, 가게, 용도는 없다.
struct SharedPicture: Transferable {
    let companion: Companion
    let shape: WalletShape
    let text: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { (shared: SharedPicture) in
            try await shared.png()
        }
        .suggestedFileName("지갑.png")
    }

    enum Failure: Error { case notDrawn }

    @MainActor func png() throws -> Data {
        let renderer = ImageRenderer(content: picture)
        renderer.scale = SceneMetrics.shareScale
        renderer.isOpaque = true
        guard let data = renderer.uiImage?.pngData() else { throw Failure.notDrawn }
        return data
    }

    @MainActor private var picture: some View {
        Image(decorative: companion.imageName(shape))
            .interpolation(.none)
            .resizable()
            .frame(width: SceneMetrics.width, height: SceneMetrics.height)
            .overlay(alignment: .top) {
                SpeechBubble(text: text)
                    .padding(.top, SceneMetrics.cardTop + SceneMetrics.cardBubbleTop)
            }
            .croppedToCard(width: SceneMetrics.shareWidth)
    }
}
