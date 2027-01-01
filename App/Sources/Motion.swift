import SwiftUI

// 움직임. 규칙은 docs/design-v2.md 10장. 화면 코드에는 시간을 직접 쓰지 않고 여기 것을 쓴다.
// 도트 장면은 여기 것을 쓰지 않는다. 몇 장면으로 끊기게 움직이는 것이 맞다.

enum Motion {
    /// 카드 색. 금액을 따라 천천히 옮겨 간다. 도중에 금액이 또 바뀌면 그 자리에서 새 색으로 이어 간다.
    static let tone = Animation.smooth(duration: 0.8)
    /// 누르는 대로 바뀌는 금액. 숫자를 빨리 눌러도 밀리지 않을 만큼 짧다.
    static let number = Animation.snappy(duration: 0.28)
    /// 고른 칸의 바탕과 테두리, 버튼이 켜지고 꺼지는 것.
    static let pick = Animation.smooth(duration: 0.24)
    /// 달을 옮기거나 달력, 목록, 분석을 바꿀 때. 고른 탭의 흰 알약도 함께 미끄러진다.
    static let page = Animation.smooth(duration: 0.34)
    /// 버튼을 누를 때와 뗄 때. 누르면 바로 답하고, 떼면 천천히 돌아온다.
    static let press = Animation.easeOut(duration: 0.1)
    static let release = Animation.smooth(duration: 0.34)
    static let pressScale: CGFloat = 0.97
    static let pressOpacity = 0.75

    /// 홈의 금액이 굴러가는 시간과, 덮고 있던 화면이 내려가기를 기다리는 시간(초).
    static let homeWait = 0.3
    static let homeRoll = Animation.snappy(duration: 0.6).delay(homeWait)
}

extension Motion {
    /// 화면 아래의 말이 떠 있는 시간. 덮고 있던 화면이 내려가는 1초쯤이 들어 있다.
    static let noticeTime = Duration.seconds(3.5)
    static let undoTime = Duration.seconds(6)
    /// 더 길게 넣을 수 없다는 말이 떠 있는 시간.
    static let refusalTime = Duration.seconds(1.8)
}

extension View {
    /// `value`가 바뀔 때 부드럽게 움직인다. 아이폰의 "동작 줄이기"를 켰으면 바로 바뀐다.
    func glides(_ animation: Animation, value: some Equatable) -> some View {
        modifier(Glide(animation: animation, value: value))
    }
}

private struct Glide<Value: Equatable>: ViewModifier {
    let animation: Animation
    let value: Value

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

extension AnyTransition {
    /// 같은 자리의 내용을 통째로 바꿀 때. 앞의 것이 먼저 빠르게 사라져서 글자가 겹쳐 보이지 않는다.
    static var swap: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.24).delay(0.08)),
            removal: .opacity.animation(.easeOut(duration: 0.1)))
    }
}

/// 누르면 살짝 작아지고, 떼면 부드럽게 돌아오는 버튼. 막힌 버튼의 색은 바꾸지 않는다.
/// 목록의 줄처럼 화면 폭을 다 쓰는 것에는 `.plain`을 쓴다.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Pressed(label: configuration.label, isPressed: configuration.isPressed)
    }

    private struct Pressed: View {
        let label: ButtonStyleConfiguration.Label
        let isPressed: Bool

        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            label
                .scaleEffect(isPressed && !reduceMotion ? Motion.pressScale : 1)
                .opacity(isPressed ? Motion.pressOpacity : 1)
                .animation(isPressed ? Motion.press : Motion.release, value: isPressed)
        }
    }
}

extension ButtonStyle where Self == PressStyle {
    static var press: PressStyle { PressStyle() }
}
