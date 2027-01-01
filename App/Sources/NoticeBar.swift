import Accessibility
import SwiftUI
import WalletCore

// 화면 아래에 잠깐 떴다가 저절로 사라지는 말. 규칙은 docs/design-v2.md 11장.

extension View {
    /// 기록을 지웠으면 "되돌리기"와 함께, 화면에서 결과가 안 보이는 일을 했으면 말만 띄운다.
    /// 시트 뒤에서는 안 보이므로, 그 위에서 지울 수 있는 시트에도 붙인다.
    func noticeBar(_ model: WalletModel) -> some View { modifier(NoticeBar(model: model)) }
}

private struct NoticeBar: ViewModifier {
    let model: WalletModel

    @State private var undoFailed = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                ZStack {
                    if let notice = model.notice {
                        bar(notice)
                            .id(notice.id)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, Spacing.screen)
                .padding(.bottom, Spacing.near)
                .glides(Motion.page, value: model.notice?.id)
            }
            .task(id: model.notice?.id) {
                guard let notice = model.notice else { return }
                let time = notice.deletion == nil ? Motion.noticeTime : Motion.undoTime
                // 화면 읽기를 쓰면 듣고 찾아서 누를 시간이 더 든다.
                try? await Task.sleep(for: voiceOver ? time * 3 : time)
                if !Task.isCancelled { model.hide(notice) }
            }
            .alert("되돌리지 못했어요", isPresented: $undoFailed) {
                Button("확인") {}
            } message: {
                Text("아이폰의 저장 공간이 남아 있는지 확인하고 다시 눌러 주세요.")
            }
    }

    private func bar(_ notice: Notice) -> some View {
        HStack(spacing: Spacing.near) {
            if notice.deletion == nil {
                Image(systemName: "checkmark")
                    .font(.system(size: Size.checkmark, weight: .bold))
                    .foregroundStyle(Palette.text)
                    .accessibilityHidden(true)
            }
            Text(notice.text)
                .typeStyle(.label)
                .foregroundStyle(notice.deletion == nil ? Palette.text : Palette.value)
            if notice.deletion != nil {
                Spacer(minLength: 0)
                Button {
                    do { try model.undoDelete() } catch { undoFailed = true }
                } label: {
                    HStack(spacing: Spacing.tight) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: Size.chevron, weight: .bold))
                            .accessibilityHidden(true)
                        Text("되돌리기")
                            .typeStyle(.rowTitle)
                            .lineLimit(1)
                    }
                    .foregroundStyle(Palette.text)
                    .padding(.horizontal, Spacing.blocks)
                    .frame(minHeight: Size.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .fixedSize()
            }
        }
        .padding(.leading, Spacing.sections)
        .padding(.trailing, notice.deletion == nil ? Spacing.sections : Spacing.near)
        .frame(minHeight: Size.field)
        .background {
            Capsule().fill(Palette.button)
                .shadow(color: Palette.cardShadow, radius: 14, y: 6)
        }
        .accessibilityElement(children: .contain)
        .onAppear { AccessibilityNotification.Announcement(notice.text).post() }
    }
}
