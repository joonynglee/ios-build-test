import SwiftUI

/// 용도를 적는 칸과, 눌러서 고르는 전에 쓴 용도. 용도 시트와 공유 화면이 같이 쓴다.
struct PurposePicker: View {
    @Binding var purpose: String
    let suggestions: [String]
    let isTyping: FocusState<Bool>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.blocks) {
            TextField(
                "용도", text: $purpose,
                prompt: Text("카페, 점심, 마트").foregroundStyle(Palette.secondaryText)
            )
                .typeStyle(.rowTitle)
                .foregroundStyle(Palette.text)
                .submitLabel(.done)
                .focused(isTyping)
                .accessibilityLabel("용도")
                .padding(.horizontal, Spacing.panelSide)
                .entryBox()
            if !suggestions.isEmpty {
                FlowLayout(spacing: Spacing.near) { ForEach(suggestions, id: \.self, content: chip) }
            }
        }
    }

    private func chip(_ suggestion: String) -> some View {
        let isOn = suggestion == purpose
        return Button {
            purpose = suggestion
        } label: {
            HStack(spacing: Spacing.near) {
                IconView(icon: PurposeIcon(suggestion), size: Size.chipIcon)
                Text(suggestion)
                    .typeStyle(.label)
                    .lineLimit(1)
                    .foregroundStyle(Palette.text)
            }
            .padding(.leading, Spacing.blocks)
            .padding(.trailing, Spacing.box)
            .frame(minHeight: Size.touch)
            .background { PanelBackground(shape: Capsule(), look: isOn ? .picked : .box) }
            .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension String {
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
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
