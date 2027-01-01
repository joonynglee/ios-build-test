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
            EmptyMonth(
                title: hasPayments
                    ? "예산에 넣은 기록이 아직 없어요"
                    : isNow ? "\(cycleText) 기록이 아직 없어요" : "\(cycleText) 기록이 없어요",
                detail: isNow && !hasPayments ? "돈을 쓰면 어디에 썼는지 정리해 드려요" : nil,
                add: isNow && !hasPayments ? { addPayment() } : nil)
        } else {
            VStack(alignment: .leading, spacing: Spacing.blocks) {
                if let comparison = analysis.comparison { compare(comparison) }
                VStack(alignment: .leading, spacing: Spacing.rows) {
                    header("어디에 썼나")
                    UseBars(uses: analysis.uses, rest: analysis.rest, currency: model.currency)
                }
                .panel()
                if analysis.growth != nil || analysis.shop != nil {
                    VStack(alignment: .leading, spacing: Spacing.rows) {
                        header("눈에 띄는 점")
                        if let growth = analysis.growth, let comparison = analysis.comparison {
                            Note(
                                icon: PurposeIcon(growth.use.name ?? ""),
                                title: title(of: growth, since: comparison),
                                detail: "\(name) \(growth.use.count)번, "
                                    + growth.use.amount.text(model.currency))
                        }
                        if let shop = analysis.shop {
                            Note(
                                icon: .store, title: "\(shop.name)에 \(shop.count)번 갔어요",
                                detail: "모두 \(shop.amount.text(model.currency))")
                        }
                    }
                    .panel()
                }
                if let kept = analysis.kept {
                    KeptCard(kept: kept, monthText: cycleText, player: player)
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

    /// 지난번과 비교한 한 문장과 막대 두 개.
    private func compare(_ comparison: MonthAnalysis.Comparison) -> some View {
        let most = CGFloat(max(comparison.spent, comparison.previousSpent, 1))
        return VStack(alignment: .leading, spacing: Spacing.near) {
            Text.sentence(title(of: comparison))
                .typeStyle(.section)
                .foregroundStyle(Palette.text)
            VStack(spacing: Spacing.tight) {
                ComparisonBar(
                    name: span(comparison.day), amount: comparison.spent.text(model.currency),
                    ratio: CGFloat(comparison.spent) / most, fill: Fill.quietBar)
                ComparisonBar(
                    name: span(comparison.previousDay),
                    amount: comparison.previousSpent.text(model.currency),
                    ratio: CGFloat(comparison.previousSpent) / most, fill: Fill.pastBar)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(detail(of: comparison))
        }
        .panel()
    }

    /// "12월 1~13일". 한 달 전체면 "11월".
    private func span(_ day: Day) -> String {
        let cycle = model.plan.cycle(on: day)
        if !isNow, cycle.isCalendarMonth { return day.monthText(today: model.today) }
        return cycle.isCalendarMonth
            ? "\(day.month)월 1~\(day.day)일" : "\(day.month)월 \(day.day)일까지"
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
}

/// 비교하는 막대 한 줄.
private struct ComparisonBar: View {
    let name: String
    let amount: String
    let ratio: CGFloat
    let fill: LinearGradient

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.tight) {
                title
                value
                bar
            }
        } else {
            HStack(spacing: Spacing.cards) {
                title.frame(width: Size.comparisonName, alignment: .leading)
                bar
                value.frame(width: Size.comparisonAmount, alignment: .trailing)
            }
        }
    }

    private var title: some View {
        Text(name)
            .typeStyle(.caption)
            .amountFits()
            .foregroundStyle(Palette.secondaryText)
    }

    private var value: some View { Amount(amount, style: .rowAmount) }

    private var bar: some View {
        RatioBar(ratio: max(Size.lowRatio, ratio), fill: fill, track: Palette.track)
    }
}

/// 그림, 한 문장, 그 아래의 작은 설명.
private struct Note: View {
    var icon: PurposeIcon?
    let title: String
    let detail: String

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Spacing.rows) {
            if let icon, !typeSize.isAccessibilitySize {
                IconView(icon: icon, size: Size.rowIcon)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text.sentence(title)
                    .typeStyle(icon == nil ? .section : .rowTitle)
                    .foregroundStyle(Palette.text)
                Text.sentence(detail)
                    .typeStyle(.caption)
                    .foregroundStyle(Palette.secondaryText)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: 어디에 썼나

private struct UseBars: View {
    let uses: [MonthAnalysis.Use]
    let rest: MonthAnalysis.Rest?
    let currency: Currency

    @Environment(\.dynamicTypeSize) private var typeSize

    private var most: Int { max(uses.first?.amount ?? 0, rest?.amount ?? 0) }

    var body: some View {
        VStack(spacing: Spacing.sections) {
            ForEach(Array(uses.enumerated()), id: \.offset) { _, use in
                row(
                    use.name ?? "미정", icon: PurposeIcon(use.name ?? ""), count: use.count,
                    amount: use.amount)
            }
            if let rest {
                row("나머지 \(rest.kinds)가지", icon: .coins, count: nil, amount: rest.amount)
            }
        }
    }

    private func row(_ name: String, icon: PurposeIcon, count: Int?, amount: Int) -> some View {
        HStack(spacing: Spacing.rows) {
            if !typeSize.isAccessibilitySize { IconView(icon: icon, size: Size.rowIcon) }
            VStack(spacing: Spacing.near) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.near) {
                    Text(name)
                        .typeStyle(.rowTitle)
                        .foregroundStyle(Palette.text)
                    if let count {
                        Text("\(count)번")
                            .typeStyle(.caption)
                            .foregroundStyle(Palette.secondaryText)
                            .fixedSize()
                    }
                    Spacer(minLength: 0)
                    Amount(amount.text(currency), style: .rowAmount)
                        .layoutPriority(1)
                }
                // 그릴 때만 쓰는 비율이고 금액 계산에는 쓰지 않는다. 아주 적어도 조금은 보이게 한다.
                RatioBar(
                    ratio: max(Size.lowRatio, CGFloat(amount) / CGFloat(max(most, 1))),
                    fill: Fill.quietBar, track: Palette.track)
            }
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
                title: kept.text,
                detail: "\(monthText)의 \(player.companion.name)는 이런 모습이에요")
            SceneView(
                player: player, isShown: isVisible,
                bubbleTop: SceneMetrics.cardTop + SceneMetrics.cardBubbleTop,
                bubbleSide: Spacing.near
            )
            .croppedToCard()
            .clipShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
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
        .panel()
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
