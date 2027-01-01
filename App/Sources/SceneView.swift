import SwiftUI
import WalletCore

/// 화면 위쪽의 도트 장면과 말풍선. 규칙은 docs/design.md 7장과 10장.
struct SceneView: View {
    let player: ScenePlayer
    /// 시트나 다른 화면이 장면을 다 가렸으면 `false`. 움직임도 멈춘다.
    var isShown = true
    /// 장면에서 보이는 높이. 그 아래는 카드나 시트에 가려진다.
    var height = SceneMetrics.height
    var bubbleTop = SceneMetrics.bubbleTop
    /// 그림을 위로 올리는 만큼.
    var lift: CGFloat = 0
    /// 왼쪽 위에 닫기 버튼이 있으면 벌크의 벽 표지판을 벽으로 덮는다.
    var hidesSign = false
    /// 말풍선 양옆에 비워 두는 자리. 보통은 위쪽 버튼만큼이다.
    var bubbleSide = SceneMetrics.buttonSide + SceneMetrics.buttonCircle + Spacing.tight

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

    /// 그림을 올려서 벌크의 표지판이 말풍선 옆에 오면, 말풍선이 오른쪽으로 비켜 간다.
    private var showsSign: Bool {
        player.companion == .bulk && lift > 0 && !hidesSign && player.picture.hasBulkSign
    }

    var body: some View {
        // 가운데를 맞추고 화면 밖으로 나간 양옆은 자른다. 폭에 맞춰 늘리지 않는다.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay(alignment: .top) {
                picture
                    .overlay(alignment: .topLeading) {
                        if hidesSign, player.companion == .bulk, player.picture.hasBulkSign {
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
                        // 위쪽 버튼과 겹치지 않게 양옆을 비운다.
                        .padding(.leading, showsSign ? SceneMetrics.bulkSignEnd : bubbleSide)
                        .padding(.trailing, bubbleSide)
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
                .foregroundStyle(Palette.scenePaper)
                .frame(width: SceneMetrics.buttonCircle, height: SceneMetrics.buttonCircle)
                .background(Palette.sceneButton, in: Circle())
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
        background {
            let shape = UnevenRoundedRectangle(
                topLeadingRadius: Radius.sheet, topTrailingRadius: Radius.sheet,
                style: .continuous)
            shape
                .fill(
                    LinearGradient(
                        colors: [Palette.sheetTop, Palette.pageBottom], startPoint: .top,
                        endPoint: .bottom)
                )
                .overlay { shape.strokeBorder(Fill.panelEdge, lineWidth: Size.hairline) }
        }
    }
}
