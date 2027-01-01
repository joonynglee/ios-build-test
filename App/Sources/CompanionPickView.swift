import SwiftUI
import WalletCore

/// 캐릭터 고르기. 앱을 처음 켰을 때와, 홈이나 설정에서 바꿀 때 쓴다.
///
/// 위의 장면은 고른 캐릭터의 1단계다. 기록, 생활비, 단계는 바꾸지 않는다.
struct CompanionPickView: View {
    let model: WalletModel
    /// 저장한 뒤에 부른다. 여기서 보여주던 장면을 넘겨서, 그림을 다시 불러오지 않게 한다.
    let changed: (ScenePlayer) -> Void

    @State private var picked: Companion
    /// 한 번이라도 고른 캐릭터의 장면. 그림이 많아서 고를 때 만든다.
    @State private var players: [Companion: ScenePlayer]
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameters:
    ///   - player: 홈의 장면. 같은 캐릭터의 그림을 함께 쓴다.
    ///   - draft: 처음에 골라 둘 캐릭터. 없으면 지금 캐릭터.
    init(
        model: WalletModel, player: ScenePlayer, draft: Companion? = nil,
        changed: @escaping (ScenePlayer) -> Void
    ) {
        self.model = model
        self.changed = changed
        let first = draft ?? model.companion
        var players = [player.companion: Self.greeting(sharing: player)]
        if players[first] == nil { players[first] = Self.greeting(first) }
        _picked = State(initialValue: first)
        _players = State(initialValue: players)
    }

    private static func greeting(_ companion: Companion) -> ScenePlayer {
        ScenePlayer(companion: companion, shape: .plump, line: companion.greeting)
    }

    private static func greeting(sharing player: ScenePlayer) -> ScenePlayer {
        ScenePlayer(sharing: player, shape: .plump, line: player.companion.greeting)
    }

    private var isFirst: Bool { model.pickedCompanion == nil }
    private var isSame: Bool { model.pickedCompanion == picked }

    private var buttonTitle: String {
        if isSame { return "지금 고른 캐릭터예요" }
        return "\(picked.name)로 \(isFirst ? "시작하기" : "바꾸기")"
    }

    var body: some View {
        GeometryReader { proxy in
            let safeArea = proxy.safeAreaInsets
            let bubbleTop = SceneMetrics.bubbleTop(
                SceneMetrics.bubbleTop, safeAreaTop: safeArea.top)
            let isTight =
                typeSize.isAccessibilitySize
                || proxy.size.height + safeArea.top + safeArea.bottom < SceneMetrics.keypadScreen
            let shift = SceneMetrics.sheetShift
            let lift = isTight ? SceneMetrics.maxLift(bubbleTop: bubbleTop, shift: shift) : 0

            ZStack(alignment: .top) {
                if let player = players[picked] {
                    SceneView(
                        player: player, height: SceneMetrics.height - shift - lift,
                        bubbleTop: bubbleTop, lift: shift + lift, hidesSign: true
                    )
                    .overlay(alignment: .topLeading) {
                        if !isFirst {
                            SceneButton("닫기", systemImage: "xmark", top: bubbleTop) {
                                dismiss()
                            }
                        }
                    }
                }
                sheet
                    .padding(.top, SceneMetrics.sheetStart - lift)
            }
            .ignoresSafeArea()
        }
        .background { PageBackground(isUnderScene: true) }
        .statusBar(isOnBrightScene: true)
        .saveFailedAlert(isPresented: $saveFailed)
    }

    private var sheet: some View {
        VStack(spacing: Spacing.box) {
            // 글자가 커서 넘치면 위아래로 밀고, 버튼은 늘 보인다.
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("누구랑 지낼까요?")
                        .typeStyle(.title)
                        .foregroundStyle(Palette.text)
                        .accessibilityAddTraits(.isHeader)
                    HStack(alignment: .top, spacing: Spacing.blocks) {
                        ForEach(Companion.allCases, id: \.self) { face($0) }
                    }
                    .padding(.top, Spacing.sections)
                    VStack(alignment: .leading, spacing: Spacing.tight) {
                        Text(picked.introduction)
                            .typeStyle(.section)
                            .foregroundStyle(Palette.text)
                        Text(picked.explanation)
                            .typeStyle(.note)
                            .lineSpacing(Spacing.tight)
                            .foregroundStyle(Palette.secondaryText)
                    }
                    .panel()
                    .padding(.top, Spacing.sections)
                    .accessibilityElement(children: .combine)
                }
                .padding(.horizontal, Spacing.screen)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicatorsFlash(onAppear: true)
            SaveButton(title: buttonTitle, isReady: !isSame, action: save)
                .padding(.horizontal, Spacing.screen)
        }
        .padding(.top, Spacing.sheetInside)
        .padding(.bottom, Spacing.pickBottom)
        .sceneSheet()
    }

    private func face(_ companion: Companion) -> some View {
        let isOn = companion == picked
        return Button {
            if players[companion] == nil { players[companion] = Self.greeting(companion) }
            picked = companion
        } label: {
            VStack(spacing: Spacing.underFace) {
                Image(decorative: companion.faceName)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: Size.faceWidth, height: Size.faceHeight)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.face, style: .continuous))
                    .overlay {
                        if isOn {
                            RoundedRectangle(
                                cornerRadius: Radius.face + Size.faceRing * 2, style: .continuous
                            )
                            .strokeBorder(.white, lineWidth: Size.faceRing)
                            .padding(-Size.faceRing * 2)
                        }
                    }
                Text(companion.name)
                    .typeStyle(isOn ? .rowTitle : .label)
                    .amountFits()
                    .foregroundStyle(isOn ? Palette.text : Palette.secondaryText)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func save() {
        guard let player = players[picked] else { return }
        do {
            let isFirst = isFirst
            try model.pick(picked)
            changed(player)
            if !isFirst { dismiss() }
        } catch {
            saveFailed = true
        }
    }
}
