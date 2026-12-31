import SwiftUI
import WalletCore

/// 화면 위쪽의 도트 장면과 말풍선. 규칙은 docs/design.md 7장과 10장.
struct SceneView: View {
    let player: ScenePlayer
    /// 시트나 다른 화면이 장면을 다 가렸으면 `false`. 움직임도 멈춘다.
    var isShown = true
    var bubbleTop = SceneMetrics.bubbleTop
    /// 자리가 모자란 화면에서 그림을 위로 올리는 만큼.
    var lift: CGFloat = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    private struct Playback: Equatable {
        let isOn: Bool
        let revision: Int
    }

    private var playback: Playback {
        Playback(isOn: isShown && scenePhase == .active, revision: player.revision)
    }

    var body: some View {
        // 가운데를 맞추고 화면 밖으로 나간 양옆은 자른다. 폭에 맞춰 늘리지 않는다.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: SceneMetrics.height)
            .overlay {
                picture
                    .overlay(alignment: .topLeading) {
                        if lift > 0, player.companion == .bulk, player.picture.hasBulkSign {
                            signCover
                        }
                    }
                    .offset(y: -lift)
                    .accessibilityHidden(true)
            }
            .clipped()
            .overlay(alignment: .top) {
                if let line = player.line {
                    SpeechBubble(text: line)
                        .padding(.top, bubbleTop)
                        // 위쪽 버튼과 겹치지 않게, 양옆을 똑같이 비워 가운데를 지킨다.
                        .padding(
                            .horizontal,
                            SceneMetrics.buttonSide + SceneMetrics.buttonCircle + Spacing.tight)
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
                    .receive(on: DispatchQueue.main)
            ) { _ in
                lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
            .onChange(of: [reduceMotion, lowPower], initial: true) {
                player.follow(reduceMotion: reduceMotion, lowPower: lowPower)
            }
            // 화면에서 사라지거나 `playback`이 바뀌면 하던 재생은 저절로 취소된다.
            .task(id: playback) {
                if playback.isOn { await player.run() }
            }
            // 캐릭터를 바꾸면 다른 장면이다. 하던 재생을 버리고 처음부터 시작한다.
            .id(ObjectIdentifier(player))
    }

    private var picture: some View {
        player.image
            .interpolation(.none)
            .resizable()
            .frame(width: SceneMetrics.width, height: SceneMetrics.height)
    }

    /// 그림을 올리면 벌크의 벽 표지판이 버튼과 말풍선에 겹친다. 무늬가 같은 옆 벽으로 덮는다.
    /// 표지판이 떨어지기 시작하면 덮지 않는다. 가려진 곳에서 떨어져 나오는 것처럼 보인다.
    private var signCover: some View {
        let sign = SceneMetrics.bulkSign
        return
            picture
            .offset(x: -SceneMetrics.bulkWallRepeat)
            .mask(alignment: .topLeading) {
                Rectangle()
                    .frame(width: sign.width, height: sign.height)
                    .offset(x: sign.minX, y: sign.minY)
            }
    }
}

extension SceneMotion.Picture {
    /// 벌크의 표지판이 아직 벽에 걸려 있는 그림인지.
    fileprivate var hasBulkSign: Bool {
        switch self {
        case .idle(let shape, _): shape != .skinny
        case .change(let from, let frame): from != .thin || frame < SceneMetrics.bulkSignFallFrame
        }
    }
}

/// 장면 위쪽 모서리의 둥근 버튼. 누르는 자리는 보이는 원보다 넓다.
struct SceneButton: View {
    let title: String
    let systemImage: String
    var top = SceneMetrics.bubbleTop
    let action: () -> Void

    init(
        _ title: String, systemImage: String, top: CGFloat = SceneMetrics.bubbleTop,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.top = top
        self.action = action
    }

    private var margin: CGFloat { (Size.touch - SceneMetrics.buttonCircle) / 2 }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: SceneMetrics.buttonIcon, weight: .semibold))
                .foregroundStyle(Palette.sceneIcon)
                .frame(width: SceneMetrics.buttonCircle, height: SceneMetrics.buttonCircle)
                .background(Palette.scenePaper, in: Circle())
                .frame(width: Size.touch, height: Size.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .padding(.top, top - margin)
        .padding(.horizontal, SceneMetrics.buttonSide - margin)
    }
}

extension View {
    /// 장면 위로 겹쳐 올라오는 시트의 바탕.
    func sceneSheet() -> some View {
        background(
            Palette.background,
            in: UnevenRoundedRectangle(
                topLeadingRadius: Radius.sheet, topTrailingRadius: Radius.sheet,
                style: .circular))
    }
}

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
