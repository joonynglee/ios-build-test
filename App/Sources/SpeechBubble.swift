import SwiftUI

/// 캐릭터의 말풍선. 규칙은 docs/design.md 7장.
struct SpeechBubble: View {
    let text: String

    var body: some View {
        Text(text)
            // 도트 글꼴은 12의 배수에서만 선명하므로 글자 크기 설정을 따라 커지지 않는다.
            .font(.custom(SceneMetrics.bubbleFont, fixedSize: SceneMetrics.bubbleFontSize))
            .lineSpacing(SceneMetrics.bubbleLineSpacing)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .foregroundStyle(Palette.sceneInk)
            .padding(.horizontal, SceneMetrics.bubblePaddingX)
            .padding(.vertical, SceneMetrics.bubblePaddingY)
            .background {
                ZStack {
                    PixelFrame().fill(Palette.sceneInk)
                    Rectangle().fill(Palette.scenePaper).padding(SceneMetrics.dot)
                }
            }
    }
}

/// 네 모서리에서 도트 한 점씩 빠진 네모.
private struct PixelFrame: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect.insetBy(dx: SceneMetrics.dot, dy: 0))
        path.addRect(rect.insetBy(dx: 0, dy: SceneMetrics.dot))
        return path
    }
}
