import SwiftUI

// 상자, 알약, 막대, 화면의 바탕.

/// 화면 전체의 바탕. 위쪽이나, 장면이 있는 화면은 아래쪽이 은은하게 밝다.
struct PageBackground: View {
    /// 장면이 있는 화면인지.
    var isUnderScene = false

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Palette.pageTop, location: 0),
                .init(color: Palette.pageBottom, location: 0.72),
            ], startPoint: .top, endPoint: .bottom
        )
        .overlay {
            GeometryReader { area in
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Palette.pageGlow, .clear], center: .center, startRadius: 0,
                            endRadius: 100)
                    )
                    .frame(width: 200, height: 200)
                    .scaleEffect(x: 2.9, y: isUnderScene ? 1.9 : 2.3)
                    .position(
                        x: area.size.width / 2, y: isUnderScene ? area.size.height * 0.78 : 0)
            }
        }
        .clipped()
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// 상자나 알약의 바탕.
struct PanelBackground<S: InsettableShape>: View {
    let shape: S
    /// 고른 칸이면 밝고 흰 테두리가 있다.
    var isPicked = false

    var body: some View {
        shape
            .fill(isPicked ? Fill.picked : Fill.panel)
            .overlay {
                if isPicked {
                    shape.strokeBorder(.white, lineWidth: Size.pickedRing)
                } else {
                    shape.strokeBorder(Fill.panelEdge, lineWidth: Size.hairline)
                }
            }
    }
}

extension View {
    /// 안쪽 여백이 있는 상자.
    func panel() -> some View {
        padding(.top, Spacing.panelTop)
            .padding(.bottom, Spacing.panelBottom)
            .padding(.horizontal, Spacing.panelSide)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panelBackground()
    }

    func panelBackground(_ radius: CGFloat = Radius.panel, isPicked: Bool = false) -> some View {
        background {
            PanelBackground(
                shape: RoundedRectangle(cornerRadius: radius, style: .continuous),
                isPicked: isPicked)
        }
    }

    /// 상태 표시줄의 글자를 밝은 장면 위에서는 어둡게, 나머지에서는 희게 한다.
    /// 앱의 색은 모두 정해져 있어서 아이폰이 그리는 것만 바뀐다.
    func statusBar(isOnBrightScene: Bool) -> some View {
        preferredColorScheme(isOnBrightScene ? .light : .dark)
    }

    /// 떠 있는 하단 메뉴 뒤로 내려가는 내용을 서서히 어둡게 해서 메뉴의 글자와 겹쳐 보이지 않게 한다.
    func fadesUnderTabBar() -> some View {
        overlay {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                BottomFade().frame(height: Size.bottomFade)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// 화면 아래에 늘 보이는 버튼. 그 밑으로 지나가는 내용은 흐려진다.
    func bottomButton<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            label()
                .padding(.horizontal, Spacing.screen)
                .padding(.top, Spacing.sections)
                .padding(.bottom, Spacing.near)
                .background { BottomFade().ignoresSafeArea() }
        }
    }

    /// 입력 칸 하나의 바탕.
    func entryBox() -> some View {
        frame(maxWidth: .infinity, minHeight: Size.field, alignment: .leading)
            .panelBackground(Radius.tile)
    }

    /// 한 줄에 여러 개 두는 알약.
    func chip() -> some View {
        frame(minHeight: Size.chip)
            .background { PanelBackground(shape: Capsule()) }
            .contentShape(Capsule())
    }
}

/// 상자 안에서 줄 사이의 가는 선.
struct PanelLine: View {
    var body: some View {
        Palette.line.frame(height: Size.hairline).accessibilityHidden(true)
    }
}

/// 얼마나 찼는지 보여주는 막대. `ratio`는 그릴 때만 쓰는 비율이다.
struct RatioBar: View {
    let ratio: CGFloat
    var height = Size.bar
    var fill = Fill.bar
    var track = Palette.cardTrack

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
            .frame(height: height)
            .accessibilityHidden(true)
    }
}

/// 달력, 목록, 분석처럼 몇 개 중 하나를 고르는 긴 알약.
struct SegmentBar<Choice: Hashable>: View {
    /// 화면 읽기 기능이 읽을 이름.
    let name: String
    @Binding var picked: Choice
    let choices: [Choice]
    let title: (Choice) -> String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(choices, id: \.self) { choice in
                let isOn = choice == picked
                Button {
                    picked = choice
                } label: {
                    Text(title(choice))
                        .typeStyle(isOn ? .smallStrong : .small)
                        .amountFits()
                        .foregroundStyle(isOn ? Palette.onLight : Palette.value)
                        .padding(.horizontal, Spacing.tight)
                        .frame(maxWidth: .infinity, minHeight: Size.segment)
                        .background { if isOn { Capsule().fill(Fill.light) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(Spacing.tight)
        .background { PanelBackground(shape: Capsule()) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }
}

/// 화면 맨 아래로 갈수록 바탕과 같아지는 색.
private struct BottomFade: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Palette.pageBottom.opacity(0), location: 0),
                .init(color: Palette.pageBottom.opacity(0.9), location: 0.4),
                .init(color: Palette.pageBottom, location: 1),
            ], startPoint: .top, endPoint: .bottom)
    }
}
