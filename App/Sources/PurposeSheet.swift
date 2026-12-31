import SwiftUI
import WalletCore

/// 기록을 누르면 올라오는 시트. 용도를 적거나 고치고, 금액과 날짜를 고치는 화면으로 간다.
struct PurposeSheet: View {
    let model: WalletModel
    /// 누른 기록. 고친 뒤에도 맞게 `current`를 보여준다.
    let entry: Ledger.Entry

    @State private var purpose: String
    @State private var isEditing = false
    @State private var isFixing = false
    /// 고치는 화면에서 저장했거나 지웠는지. 그러면 이 시트도 닫는다.
    @State private var isDone = false
    @State private var saveFailed = false
    @FocusState private var isTyping: Bool
    @Environment(\.dismiss) private var dismiss

    init(model: WalletModel, entry: Ledger.Entry) {
        self.model = model
        self.entry = entry
        _purpose = State(initialValue: entry.purposeLabel ?? "")
    }

    private var current: Ledger.Entry {
        model.ledger.entries.first { $0.id == entry.id } ?? entry
    }

    private var transaction: WalletCore.Transaction { current.transaction }

    /// 다른 통화로 적은 금액이 예산에 얼마로 들어갔는지.
    private var bookedText: String {
        guard let booked = current.booked else { return "환율을 받으면 예산에 넣어요" }
        let currency = model.currency
        let amount = booked.text(currency) + currency.particle("으로", "로")
        if current.isOutsideBudget { return "\(amount) 바꿔 적었어요" }
        if current.actual != nil { return "\(amount) 고쳤어요" }
        if case .converted(_, _, false) = current.booking {
            return "\(amount) 먼저 반영했어요"
        }
        return "\(amount) 반영했어요"
    }

    private var isAsking: Bool {
        if case .askingDuplicate = entry.state { true } else { false }
    }

    private var dayText: String { transaction.day.text(today: model.today) }

    /// 가게 이름을 모르면 날짜로 어느 기록인지 알려준다.
    private var subject: String { transaction.name.isEmpty ? dayText : transaction.name }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text.sentence("\(subject), \(transaction.money.text)")
                .typeStyle(.note)
                .foregroundStyle(Palette.secondaryText)
            Text(entry.purposeLabel == nil ? "어디에 쓰셨어요?" : "용도 고치기")
                .typeStyle(.sheetTitle)
                .foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Spacing.lines)
            if case .askingDuplicate(let original) = current.state { duplicateQuestion(original) }
            TextField("카페, 점심, 마트", text: $purpose)
                .typeStyle(.rowTitle)
                .foregroundStyle(Palette.text)
                .submitLabel(.done)
                .focused($isTyping)
                .accessibilityLabel("용도")
                .padding(.horizontal, Spacing.box)
                .frame(minHeight: Size.entryBox)
                .background(
                    Palette.softSurface,
                    in: RoundedRectangle(cornerRadius: Radius.box, style: .circular))
                .padding(.top, Spacing.aboveButtons)
            chips
            VStack(spacing: 0) {
                if model.ledger.canSetActualAmount(for: current) {
                    line(bookedText, button: "금액 고치기") { isFixing = true }
                }
                line(
                    transaction.origin == .recurring
                        ? "\(dayText), 정기 결제\(current.isOutsideBudget ? ", 생활비와 따로" : "")"
                        : "\(dayText) \(transaction.timeText), \(transaction.method.title)",
                    button: "기록 고치기"
                ) { isEditing = true }
            }
            .padding(.top, Spacing.box)
            SaveButton(
                title: "용도 저장", companion: model.companion,
                isReady: !purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                action: save
            )
            .padding(.top, Spacing.blocks)
        }
        .fullScreenCover(isPresented: $isEditing) {
            if isDone { dismiss() }
        } content: {
            AddPaymentView(model: model, editing: current) { isDone = true }
        }
        .fullScreenCover(isPresented: $isFixing) { FixAmountView(model: model, entry: current) }
        .saveFailedAlert(isPresented: $saveFailed)
        .fittedSheet(isTall: model.ledger.canSetActualAmount(for: entry) || isAsking)
    }

    /// 앱이 스스로 적은 기록이 이미 있는 기록과 같아 보일 때. 답하기 전에는 예산에 넣지 않는다.
    private func duplicateQuestion(_ original: UUID) -> some View {
        let other = model.ledger.entries.first { $0.id == original }
        return VStack(alignment: .leading, spacing: Spacing.near) {
            Text.sentence(
                "\(other?.purposeLabel ?? "미정") \(transaction.money.text), 같은 날 이미 적었어요. 중복인가요?"
            )
                .typeStyle(.rowTitle)
                .foregroundStyle(Palette.text)
            HStack(spacing: Spacing.near) {
                Button { answer(isSeparate: false) } label: { SecondaryLabel(title: "중복이에요") }
                Button { answer(isSeparate: true) } label: { SecondaryLabel(title: "따로 산 거예요") }
            }
            .buttonStyle(.plain)
        }
        .padding(.top, Spacing.box)
    }

    private func answer(isSeparate: Bool) {
        do {
            try model.answerDuplicate(entry.id, isSeparate: isSeparate)
            dismiss()
        } catch {
            saveFailed = true
        }
    }

    private func line(_ text: String, button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: Spacing.box) {
            Text.sentence(text)
                .typeStyle(.note)
                .foregroundStyle(Palette.secondaryText)
            Spacer(minLength: 0)
            Button {
                isTyping = false
                action()
            } label: {
                Text(button)
                    .typeStyle(.smallStrong)
                    .foregroundStyle(Palette.text)
                    .frame(minHeight: Size.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private var chips: some View {
        let suggestions = model.ledger.purposeSuggestions(for: entry.id)
        if !suggestions.isEmpty {
            FlowLayout(spacing: Spacing.near) {
                ForEach(suggestions, id: \.self) { suggestion in
                    let isOn = suggestion == purpose
                    Button {
                        purpose = suggestion
                    } label: {
                        Text(suggestion)
                            .typeStyle(.body)
                            .lineLimit(1)
                            .foregroundStyle(isOn ? Palette.background : Palette.text)
                            .padding(.horizontal, Spacing.box)
                            .frame(minHeight: Size.touch)
                            .background(isOn ? Palette.text : Palette.softSurface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.top, Spacing.blocks)
        }
    }

    private func save() {
        do {
            try model.setPurpose(purpose, for: entry.id)
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}

/// 왼쪽부터 놓고, 자리가 모자라면 아랫줄로 넘긴다.
private struct FlowLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(
            width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        for (subview, frame) in zip(subviews, arrange(subviews, width: bounds.width)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let ideal = subview.sizeThatFits(.unspecified)
            // 한 줄보다 긴 말은 줄여서 보여준다.
            let size = CGSize(width: min(ideal.width, width), height: ideal.height)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return frames
    }
}
