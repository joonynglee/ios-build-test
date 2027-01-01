import SwiftUI

/// 글자를 적는 칸 하나. 목표와 정기 결제의 이름이 같이 쓴다.
struct TextBox: View {
    let label: String
    let placeholder: String
    var labelWidth = Size.fieldLabel
    @Binding var text: String
    let isTyping: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: Spacing.blocks) {
            Text(label)
                .typeStyle(.label)
                .foregroundStyle(Palette.secondaryText)
                .frame(minWidth: labelWidth, alignment: .leading)
                .accessibilityHidden(true)
            TextField(
                label, text: $text,
                prompt: Text(placeholder).foregroundStyle(Palette.disabled)
            )
                .typeStyle(.rowTitle)
                .foregroundStyle(Palette.text)
                .submitLabel(.done)
                .focused(isTyping)
                .accessibilityLabel(label)
        }
        .padding(.horizontal, Spacing.panelSide)
        .entryBox()
        .onTapGesture { isTyping.wrappedValue = true }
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
                .animation(Motion.pick, value: action == nil)
        }
        .buttonStyle(.press)
        .disabled(action == nil)
        .accessibilityLabel(name)
    }
}
