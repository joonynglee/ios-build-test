import SwiftUI

/// 글자를 적는 칸 하나. 직접 입력의 용도와 목표의 이름이 같이 쓴다.
struct TextBox: View {
    let label: String
    let placeholder: String
    var labelWidth = Size.purposeLabel
    @Binding var text: String
    let isTyping: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: Spacing.blocks) {
            Text(label)
                .typeStyle(.body)
                .foregroundStyle(Palette.secondaryText)
                .frame(minWidth: labelWidth, alignment: .leading)
                .accessibilityHidden(true)
            TextField(placeholder, text: $text)
                .typeStyle(.body)
                .foregroundStyle(Palette.text)
                .submitLabel(.done)
                .focused(isTyping)
                .accessibilityLabel(label)
        }
        .padding(.horizontal, Spacing.box)
        .entryBox()
        .onTapGesture { isTyping.wrappedValue = true }
    }
}

/// 몇 개 중 하나를 고르는 칸. 결제 방법과 정기 결제가 같이 쓴다.
struct ChoiceBox<Choice: Hashable>: View {
    /// 화면 읽기 기능이 읽을 이름.
    let name: String
    @Binding var picked: Choice
    let choices: [Choice]
    let title: (Choice) -> String

    var body: some View {
        HStack(spacing: Spacing.tight) {
            ForEach(choices, id: \.self) { choice in
                let isOn = choice == picked
                Button {
                    picked = choice
                } label: {
                    Text(title(choice))
                        .typeStyle(isOn ? .button : .body)
                        .amountFits()
                        .foregroundStyle(isOn ? Palette.text : Palette.secondaryText)
                        .frame(maxWidth: .infinity, minHeight: Size.segment)
                        .background {
                            if isOn {
                                RoundedRectangle(cornerRadius: Radius.segment, style: .circular)
                                    .fill(Palette.segment)
                                    .shadow(
                                        color: Palette.softShadow, radius: Spacing.lines,
                                        y: Spacing.lines)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(Spacing.tight)
        .entryBox()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }
}

/// 달을 옮기는 화살표. 더 갈 달이 없으면 `action`이 `nil`이고 흐리게 보인다.
struct ArrowButton: View {
    let icon: String
    let name: String
    let action: (() -> Void)?

    var body: some View {
        Button {
            action?()
        } label: {
            Image(systemName: icon)
                .font(.system(size: Size.monthChevron, weight: .semibold))
                .foregroundStyle(action == nil ? Palette.disabled : Palette.text)
                .frame(width: Size.touch, height: Size.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(OwnColorButtonStyle())
        .disabled(action == nil)
        .accessibilityLabel(name)
    }
}

/// 얼마나 찼는지 보여주는 막대. `ratio`는 그릴 때만 쓰는 비율이다.
struct RatioBar: View {
    let ratio: CGFloat
    var fill = Palette.text
    var track = Palette.track

    var body: some View {
        Capsule()
            .fill(track)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(fill)
                        .frame(width: max(0, min(1, ratio)) * proxy.size.width)
                }
            }
            .frame(height: Size.budgetBar)
            .accessibilityHidden(true)
    }
}

extension View {
    /// 입력 칸 하나의 바탕.
    func entryBox() -> some View {
        frame(maxWidth: .infinity, minHeight: Size.entryBox, alignment: .leading)
            .background(
                Palette.softSurface,
                in: RoundedRectangle(cornerRadius: Radius.box, style: .circular))
    }
}
