import CoreText
import SwiftUI
import UIKit
import WalletCore

// docs/design-v2.md의 값. 화면 코드에는 색이나 숫자를 직접 쓰지 않고 여기 것을 쓴다.
// 첫 버전은 어두운 화면만 있다. 아이폰이 밝은 모드여도 색이 바뀌지 않는다.

// MARK: 색

enum Palette {
    /// 카드와 그림 말고는 모두 번지지 않는 회색과 흰색이다.
    static let page = Color(hex: 0x17181b)
    /// 아래에서 올라오는 시트와 공유 화면의 카드.
    static let sheet = Color(hex: 0x1f2024)
    /// 상자. 시트는 바탕이 더 밝아서 상자도 한 단계 밝다.
    static let box = Color(hex: 0x232428)
    static let boxOnSheet = Color(hex: 0x2a2b30)
    /// 고른 칸.
    static let picked = Color(hex: 0x3a3c43)
    /// 보조 버튼과 입력 칸의 테두리. 어느 화면에서나 같은 색이다.
    static let button = Color(hex: 0x3f4148)
    /// 아직 누를 수 없는 버튼.
    static let buttonOff = Color(hex: 0x27282d)
    /// 주 버튼과 고른 탭.
    static let light = Color.white

    static let text = Color(hex: 0xf5f6f8)
    static let secondaryText = Color(hex: 0xa7aab2)
    /// 상자 안에서 이름 옆에 오는 값.
    static let value = Color(hex: 0xb9bcc4)
    /// 아직 넣지 않은 금액 "0엔".
    static let placeholder = Color.white.opacity(0.45)
    /// 달력의 앞으로 올 날, 더 갈 수 없는 달 화살표, 누를 수 없는 버튼의 글자.
    static let disabled = Color(hex: 0x7f828b)
    static let chevron = Color(hex: 0x8a8d96)

    /// 파란 카드 위의 글자.
    static let cardText = Color(hex: 0xf1f4ff)
    static let cardDetail = Color(hex: 0xe4eaff)
    /// 뒤에 겹친 카드의 이름.
    static let backCardText = Color(hex: 0xdce4ff)

    /// 흰 버튼 안의 글자.
    static let onLight = Color(hex: 0x17181b)
    /// 켜진 스위치와 날짜 고르기. 회색이면 꺼진 것과 헷갈려서 이것만 파랗다.
    static let accent = Color(hex: 0x4c76ff)
    /// 되돌릴 수 없는 "삭제". 늘 글자와 함께 쓴다.
    static let delete = Color(hex: 0xff8f88)
    /// 흰 알약 안의 "초과". 금액은 흰색으로 둔다.
    static let over = Color(hex: 0xc8281e)

    static let line = Color.white.opacity(0.09)
    static let cardLine = Color.white.opacity(0.2)
    static let track = Color.white.opacity(0.11)
    static let cardTrack = Color(hex: 0x081046).opacity(0.38)
    static let backTrack = Color(hex: 0xc8d6ff).opacity(0.18)
    /// 파란 카드 안의 통화 버튼과 개수.
    static let cardPill = Color(hex: 0x081046).opacity(0.34)
    static let pressedKey = Color.white.opacity(0.1)
    static let barGlow = Color(hex: 0xdde6ff).opacity(0.6)
    static let cardShadow = Color.black.opacity(0.4)

    /// 공유 화면의 카드 뒤를 어둡게 한다.
    static let dim = Color.black.opacity(0.5)

    /// 도트 장면 위의 것.
    static let sceneInk = Color(hex: 0x1a1230)
    static let scenePaper = Color.white
    static let sceneButton = Color(hex: 0x17181b).opacity(0.72)
}

/// 카드 안에서 번지는 색과 막대의 색.
enum Fill {
    /// 뒤에 겹친 카드의 밝은 선. 아래로 갈수록 사라진다.
    static let backEdge = LinearGradient(
        stops: [
            .init(color: Color(hex: 0xcdd9ff).opacity(0.26), location: 0),
            .init(color: Color(hex: 0xa5baff).opacity(0.12), location: 0.25),
            .init(color: Color(hex: 0xa5baff).opacity(0.09), location: 1),
        ], startPoint: .top, endPoint: .bottom)
    static let cardEdge = LinearGradient(
        stops: [
            .init(color: .white.opacity(0.4), location: 0),
            .init(color: .white.opacity(0.15), location: 0.25),
            .init(color: .white.opacity(0.14), location: 1),
        ], startPoint: .top, endPoint: .bottom)
    static let bar = LinearGradient(
        colors: [Color(hex: 0xc9d6ff), .white], startPoint: .leading, endPoint: .trailing)
    static let quietBar = LinearGradient(
        colors: [Color(hex: 0xf5f6f8)], startPoint: .leading, endPoint: .trailing)
    static let pastBar = LinearGradient(
        colors: [Color(hex: 0x6f727b)], startPoint: .leading, endPoint: .trailing)
    /// 하루하루의 막대. 하루 몫을 넘긴 날과 나머지.
    static let strongDay = LinearGradient(
        colors: [.white, Color(hex: 0x9db5ff)], startPoint: .top, endPoint: .bottom)
    static let quietDay = LinearGradient(
        colors: [.white.opacity(0.46), .white.opacity(0.16)], startPoint: .top, endPoint: .bottom)
}

/// 겹친 카드 두 장의 색. 오늘 남은 돈을 보여준다. 카드 말고는 어디에도 쓰지 않는다.
///
/// 색 세 개 중 하나를 고르는 것이 아니라, 남은 돈에 따라 코발트, 보라, 와인 사이를 이어서 옮겨 간다.
struct CardTone: Equatable {
    /// 0은 코발트, 1은 보라, 2는 와인. 그 사이는 섞은 색이다.
    let level: Double

    static let cobalt = CardTone(level: 0)

    init(level: Double) { self.level = level }

    /// 오늘 몫에서 남은 비율로 정한 색. 비율은 그릴 때만 쓰고 금액 계산에는 쓰지 않는다.
    /// 생활비를 정하기 전이면 코발트.
    init(_ status: BudgetStatus?) {
        guard let status else {
            self = .cobalt
            return
        }
        guard status.todayShare > 0, status.leftToday > 0 else {
            level = 2
            return
        }
        let left = Double(status.leftToday) / Double(status.todayShare)
        if left > Self.violet {
            // 처음에는 거의 그대로이다가, 보라에 가까워질수록 빨리 바뀐다.
            let spent = max(0, Self.start - left) / (Self.start - Self.violet)
            level = spent * spent
        } else {
            // 0엔에 가까워지면 와인 쪽으로 반까지만 간다. 완전한 와인은 다 썼을 때만 나온다.
            let spent = (Self.violet - left) / Self.violet
            level = 1 + 0.5 * spent * spent
        }
    }

    /// 색이 바뀌기 시작하는 비율과, 완전한 보라가 되는 비율(4단계의 시작).
    private static let start = 0.7
    private static let violet = 0.25

    var front: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: mix(0x3b66f2, 0x6a50f0, 0xc4365f), location: 0),
                .init(color: mix(0x2546d8, 0x5234d0, 0x9a2150), location: 0.48),
                .init(color: mix(0x1c31a8, 0x3b2199, 0x661238), location: 1),
            ], startPoint: UnitPoint(x: 0.04, y: -0.12), endPoint: UnitPoint(x: 0.96, y: 1.12))
    }

    var back: LinearGradient {
        LinearGradient(
            colors: [mix(0x1e34a2, 0x3a249a, 0x6b1740), mix(0x182a80, 0x2c1c78, 0x501030)],
            startPoint: .top, endPoint: .bottom)
    }

    /// 내역에서 두 달 전의 카드.
    static let far = LinearGradient(
        colors: [Color(hex: 0x17276f), Color(hex: 0x121e58)], startPoint: .top, endPoint: .bottom)

    /// 앞 카드 오른쪽 아래의 은은한 빛.
    var glow: Color {
        mix(0x68a0ff, 0xc47cff, 0xff7a70).opacity(between(0.55, 0.5, 0.42))
    }

    private func mix(_ cobalt: UInt32, _ violet: UInt32, _ wine: UInt32) -> Color {
        func part(_ shift: UInt32) -> Double {
            between(
                Double(cobalt >> shift & 0xff), Double(violet >> shift & 0xff),
                Double(wine >> shift & 0xff)) / 255
        }
        return Color(red: part(16), green: part(8), blue: part(0))
    }

    private func between(_ cobalt: Double, _ violet: Double, _ wine: Double) -> Double {
        let level = min(max(level, 0), 2)
        return level <= 1
            ? cobalt + (violet - cobalt) * level : violet + (wine - violet) * (level - 1)
    }
}

extension Color {
    fileprivate init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255,
            blue: Double(hex & 0xff) / 255)
    }
}

// MARK: 글자

/// 숫자와 영어는 Manrope, 한글은 SUIT. 둘 다 없는 글자(일본어)는 아이폰의 글꼴로 나온다.
enum AppFont {
    enum Weight {
        case medium, semibold, bold

        /// "볼드체 텍스트"를 켰을 때.
        var heavier: Weight { self == .medium ? .semibold : .bold }

        fileprivate var name: String {
            switch self {
            case .medium: "Medium"
            case .semibold: "SemiBold"
            case .bold: "Bold"
            }
        }
    }

    /// 글꼴에 적힌 줄 높이. 글자 크기에 대한 비율이다.
    static let lineRatio: CGFloat = 1.366

    /// 작은 글자에서는 숫자의 폭이 모두 같다. 큰 금액은 빈틈이 생겨서 그대로 둔다.
    static func font(_ size: CGFloat, _ weight: Weight) -> Font {
        let hangul = UIFontDescriptor(name: "SUIT-\(weight.name)", size: size)
        var attributes: [UIFontDescriptor.AttributeName: Any] = [.cascadeList: [hangul]]
        if size < 30 {
            attributes[.featureSettings] = [
                [
                    UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
                    UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector,
                ]
            ]
        }
        let latin = UIFontDescriptor(name: "Manrope-\(weight.name)", size: size)
            .addingAttributes(attributes)
        return Font(UIFont(descriptor: latin, size: size) as CTFont)
    }
}

/// 크기와 줄 높이는 아이폰의 글자 크기 설정을 따라 커진다.
struct TypeStyle {
    let size: CGFloat
    let line: CGFloat
    let weight: AppFont.Weight
    let relativeTo: Font.TextStyle
    /// 글자 사이. 글자 크기에 대한 비율이다.
    var tracking: CGFloat = 0

    /// 카드의 가장 큰 금액.
    static let hero = TypeStyle(
        size: 50, line: 58, weight: .semibold, relativeTo: .largeTitle, tracking: -0.045)
    /// 내역의 합계, 설정의 생활비.
    static let amount = TypeStyle(
        size: 44, line: 52, weight: .semibold, relativeTo: .largeTitle, tracking: -0.045)
    /// 한 줄로 줄어든 카드의 금액.
    static let smallAmount = TypeStyle(
        size: 24, line: 28, weight: .bold, relativeTo: .title2, tracking: -0.03)
    /// 아래에서 올라오는 시트의 제목.
    static let sheetTitle = TypeStyle(size: 24, line: 32, weight: .bold, relativeTo: .title2)
    /// 화면 제목.
    static let title = TypeStyle(size: 26, line: 34, weight: .bold, relativeTo: .title)
    /// 가운데 있는 제목줄.
    static let bar = TypeStyle(size: 17, line: 24, weight: .bold, relativeTo: .body)
    /// 숫자판.
    static let key = TypeStyle(size: 29, line: 36, weight: .medium, relativeTo: .title)
    static let keyIcon = TypeStyle(size: 22, line: 36, weight: .medium, relativeTo: .title)
    /// 상자 안의 제목.
    static let section = TypeStyle(size: 18, line: 26, weight: .bold, relativeTo: .headline)
    /// 큰 금액 위의 말, 상자 안의 이름.
    static let label = TypeStyle(size: 16, line: 22, weight: .semibold, relativeTo: .callout)
    /// 거래의 용도, 날짜 제목, 버튼.
    static let rowTitle = TypeStyle(size: 16, line: 22, weight: .bold, relativeTo: .callout)
    /// 거래 금액, 가장 큰 버튼.
    static let rowAmount = TypeStyle(
        size: 17, line: 24, weight: .bold, relativeTo: .body, tracking: -0.02)
    /// 사기 전에 확인의 결과, 홈의 작은 카드.
    static let result = TypeStyle(
        size: 19, line: 24, weight: .bold, relativeTo: .title3, tracking: -0.025)
    /// 카드 안의 작은 말.
    static let cardDetail = TypeStyle(
        size: 15, line: 20, weight: .semibold, relativeTo: .subheadline)
    /// 안내하는 말.
    static let note = TypeStyle(size: 15, line: 22, weight: .medium, relativeTo: .subheadline)
    /// 가게 이름과 시각, 작은 설명.
    static let caption = TypeStyle(size: 13.5, line: 19, weight: .medium, relativeTo: .footnote)
    static let small = TypeStyle(size: 15, line: 22, weight: .semibold, relativeTo: .subheadline)
    static let smallStrong = TypeStyle(size: 15, line: 22, weight: .bold, relativeTo: .subheadline)
    /// 그림 아래의 용도.
    static let tile = TypeStyle(size: 14, line: 19, weight: .semibold, relativeTo: .footnote)
    /// 막대그래프의 "1일", 요일.
    static let axis = TypeStyle(size: 12.5, line: 18, weight: .semibold, relativeTo: .caption)
    static let axisStrong = TypeStyle(size: 12.5, line: 18, weight: .bold, relativeTo: .caption)
    /// 달력의 날짜와 그날 쓴 돈. 하루 몫을 넘긴 날은 굵게.
    static let calendarDay = TypeStyle(size: 15.5, line: 22, weight: .semibold, relativeTo: .callout)
    static let calendarAmount = TypeStyle(
        size: 12, line: 15, weight: .medium, relativeTo: .caption2, tracking: -0.03)
    static let calendarOverAmount = TypeStyle(
        size: 12, line: 15, weight: .bold, relativeTo: .caption2, tracking: -0.03)
    /// 흰 알약 안의 "초과".
    static let over = TypeStyle(size: 15, line: 28, weight: .bold, relativeTo: .subheadline)
    static let smallOver = TypeStyle(size: 13, line: 22, weight: .bold, relativeTo: .footnote)
}

private struct TypeStyleModifier: ViewModifier {
    @ScaledMetric private var size: CGFloat
    @ScaledMetric private var line: CGFloat
    @Environment(\.legibilityWeight) private var legibilityWeight
    private let style: TypeStyle

    init(_ style: TypeStyle) {
        self.style = style
        _size = ScaledMetric(wrappedValue: style.size, relativeTo: style.relativeTo)
        _line = ScaledMetric(wrappedValue: style.line, relativeTo: style.relativeTo)
    }

    func body(content: Content) -> some View {
        content
            .font(
                AppFont.font(size, legibilityWeight == .bold ? style.weight.heavier : style.weight)
            )
            .tracking(size * style.tracking)
            .frame(minHeight: line)
    }
}

extension View {
    func typeStyle(_ style: TypeStyle) -> some View { modifier(TypeStyleModifier(style)) }

    /// 긴 금액은 줄을 바꾸지 않고 크기를 줄인다.
    func amountFits() -> some View { lineLimit(1).minimumScaleFactor(0.5) }
}

extension Text {
    /// 금액이 들어간 문장. 줄 끝에서 "5,000"과 "엔"이 나뉘지 않는다. 화면 읽기에는 원래 문장을 넘긴다.
    static func sentence(_ text: String) -> Text {
        Text(verbatim: text.keepingAmountsWhole).accessibilityLabel(Text(verbatim: text))
    }
}

// MARK: 여백과 모양

enum Spacing {
    static let screen: CGFloat = 16
    /// 카드와 상자의 안쪽.
    static let cardSide: CGFloat = 22
    static let cardTop: CGFloat = 20
    static let cardBottom: CGFloat = 20
    static let panelSide: CGFloat = 18
    static let panelTop: CGFloat = 15
    static let panelBottom: CGFloat = 17
    /// 상자 밖에 두는 글.
    static let textSide: CGFloat = 8
    /// 카드, 버튼, 상자 사이.
    static let blocks: CGFloat = 12
    static let cards: CGFloat = 10
    static let near: CGFloat = 8
    static let tight: CGFloat = 4
    static let lines: CGFloat = 2
    static let rows: CGFloat = 14
    static let box: CGFloat = 16
    static let sections: CGFloat = 20
    /// 뒤 카드에서 보이는 줄의 위와 아래.
    static let backTop: CGFloat = 10
    static let backBottom: CGFloat = 14
    /// 카드 안에서 금액과 막대, 막대와 설명 사이.
    static let aboveBar: CGFloat = 16
    static let underBar: CGFloat = 10
    /// 버튼과 알약의 안쪽.
    static let button: CGFloat = 18
    static let chip: CGFloat = 14
    /// 막대 사이.
    static let dayGap: CGFloat = 4
    /// 아래에서 올라오는 시트의 위.
    static let sheetInside: CGFloat = 28
    static let aboveSave: CGFloat = 20
    /// 떠 있는 하단 메뉴에 마지막 줄이 가려지지 않게 두는 자리.
    static let listEnd: CGFloat = 32
    static let keypadSide: CGFloat = 12
    static let keypadBottom: CGFloat = 40
    /// 캐릭터 고르기의 버튼 아래, 얼굴과 이름 사이.
    static let pickBottom: CGFloat = 40
    static let underFace: CGFloat = 10
    /// 기록이 없을 때의 위.
    static let empty: CGFloat = 40
    /// 공유 화면의 카드와 화면 끝 사이.
    static let shareCard: CGFloat = 8

    /// 화면 맨 위에서 제목줄까지. 홈 버튼이 있는 아이폰은 상태 표시줄 바로 밑이다.
    static func aboveTitleBar(safeAreaTop: CGFloat) -> CGFloat {
        safeAreaTop < 40 ? safeAreaTop : safeAreaTop - 6
    }
}

enum Radius {
    static let card: CGFloat = 26
    static let panel: CGFloat = 24
    static let tile: CGFloat = 22
    static let sheet: CGFloat = 30
    static let key: CGFloat = 20
    static let day: CGFloat = 14
    /// 공유 화면의 카드.
    static let shareCard: CGFloat = 36
    /// 캐릭터 얼굴.
    static let face: CGFloat = 22
}

enum Size {
    static let button: CGFloat = 52
    static let bigButton: CGFloat = 58
    static let touch: CGFloat = 44
    static let chip: CGFloat = 50
    static let field: CGFloat = 56
    static let hairline: CGFloat = 1
    static let bar: CGFloat = 7
    static let thinBar: CGFloat = 4
    /// 뒤 카드가 앞 카드 밑으로 들어가는 만큼.
    static let overlap: CGFloat = 60
    /// 숫자판 한 칸의 높이. 화면이 크면 커진다.
    static let keyRange: ClosedRange<CGFloat> = 46...92
    static let smallKey: CGFloat = 46
    /// 숫자판 위에 두는 카드의 높이. 숫자판 한 칸의 높이를 정할 때 쓴다.
    static let beforeBuyCards: CGFloat = 229
    static let noBudgetCards: CGFloat = 268
    static let headlineCard: CGFloat = 122
    static let conversion: CGFloat = 26
    /// 금액 카드와 숫자판 사이에 들어가는 것의 높이. 직접 입력, 안내하는 글, 목표, 정기 결제, 빠진 결제, 긴 안내.
    static let addDetails: CGFloat = 154
    static let notes: CGFloat = 84
    static let goalDetails: CGFloat = 196
    static let recurringDetails: CGFloat = 212
    static let reportDetails: CGFloat = 156
    static let longNotes: CGFloat = 120
    /// 뒤 카드의 한 줄.
    static let backRow: CGFloat = 36
    /// 아이콘. docs/design-v2.md 5장.
    static let homeIcon: CGFloat = 55
    static let rowIcon: CGFloat = 40
    static let pickIcon: CGFloat = 42
    static let gridIcon: CGFloat = 52
    static let cardIcon: CGFloat = 74
    static let chipIcon: CGFloat = 24
    static let emptyIcon: CGFloat = 46
    /// 공유 화면에서 기록이 끝났을 때.
    static let recordedIcon: CGFloat = 84
    /// 홈의 작은 카드, 직접 입력과 전체 용도의 칸.
    static let recordTile: CGFloat = 126
    static let recordTileWidth: CGFloat = 151
    static let pickTile: CGFloat = 92
    static let morePicks: CGFloat = 44
    static let gridTile: CGFloat = 118
    static let segment: CGFloat = 38
    /// 내역에서 뒤에 겹친 카드가 보이는 높이와, 한 줄로 줄어든 카드.
    static let peek: CGFloat = 38
    static let smallCard: CGFloat = 60
    static let settingRow: CGFloat = 52
    static let resultRow: CGFloat = 56
    /// 달력의 폭(날짜 고르기)과 칸.
    static let calendar: CGFloat = 320
    static let calendarCell: CGFloat = 48
    static let calendarToday: CGFloat = 30
    /// 입력 칸의 이름과 고른 달의 폭.
    static let fieldLabel: CGFloat = 60
    static let goalMonth: CGFloat = 88
    static let closeIcon: CGFloat = 17
    static let chevron: CGFloat = 13
    static let menuChevron: CGFloat = 12
    static let monthChevron: CGFloat = 18
    static let checkmark: CGFloat = 16
    /// 내용이 긴 시트가 차지하는 화면의 비율.
    static let tallSheet: CGFloat = 0.66
    /// 하단 메뉴 뒤에서 내용이 흐려지는 높이.
    static let bottomFade: CGFloat = 124
    /// 하루하루의 막대.
    static let dayBars: CGFloat = 86
    static let lowBar: CGFloat = 7
    static let emptyBar: CGFloat = 3
    /// 남은 날의 점선. 점의 굵기와 간격, 그 위에 글자를 둘 때 있어야 하는 높이.
    static let paceDot: CGFloat = 1.7
    static let paceGap: CGFloat = 6
    static let paceText: CGFloat = 50
    /// 남은 날이 이보다 적으면 글자가 막대와 겹친다.
    static let paceTextDays = 10
    /// 분석의 가장 짧은 막대. 가장 긴 막대에 대한 비율.
    static let lowRatio: CGFloat = 0.02
    static let comparisonName: CGFloat = 88
    static let comparisonAmount: CGFloat = 76
    /// 캐릭터 얼굴(52×44의 두 배)과, 고른 얼굴의 테두리. 얼굴과 테두리 사이도 같은 만큼 띄운다.
    static let faceWidth: CGFloat = 104
    static let faceHeight: CGFloat = 88
    static let faceRing: CGFloat = 3
    static let pickedRing: CGFloat = 2
}

/// 장면이 있는 화면에서 카드와 그림을 두는 자리. 캐릭터마다 머리와 발의 높이가 다르다.
struct SceneLayout {
    /// 앞 카드의 위쪽 끝.
    let cardTop: CGFloat
    /// 그림을 위로 올리는 만큼.
    let shift: CGFloat
    let bubbleTop: CGFloat

    /// 장면의 아래쪽 끝. 카드 뒤에 가려진다.
    var height: CGFloat { cardTop + SceneMetrics.underCard }
}

extension Companion {
    var scene: SceneLayout {
        switch self {
        case .bulk: SceneLayout(cardTop: 292, shift: 30, bubbleTop: 66)
        case .dust: SceneLayout(cardTop: 322, shift: 8, bubbleTop: 51)
        case .god: SceneLayout(cardTop: 292, shift: 44, bubbleTop: 62)
        }
    }

    /// 장면의 위쪽이 밝아서 상태 표시줄의 글자가 어두워야 하는지.
    func isSceneBright(_ shape: WalletShape) -> Bool { !(self == .bulk && shape == .skinny) }
}

/// 도트 장면. 도트 한 점은 화면의 2다.
enum SceneMetrics {
    static let dot: CGFloat = 2
    /// 그림 한 장의 점 수.
    static let dotsWide = 231
    static let dotsHigh = 180
    static let width = CGFloat(dotsWide) * dot
    static let height = CGFloat(dotsHigh) * dot
    /// 카드 뒤로 장면이 더 내려가는 만큼.
    static let underCard: CGFloat = 24
    /// 캐릭터 고르기의 시트가 시작하는 곳과, 그때 그림을 올리는 만큼.
    static let sheetStart: CGFloat = 320
    static let sheetShift: CGFloat = 22

    static let bubbleFont = "Galmuri11-Bold"
    static let bubbleFontSize: CGFloat = 24
    static let bubbleTop: CGFloat = 62
    /// 상태 표시줄의 글자가 끝나는 곳.
    static let statusBar: CGFloat = 50
    static let bubblePaddingX: CGFloat = 14
    static let bubblePaddingY: CGFloat = 4
    static let bubbleLineSpacing: CGFloat = 2

    /// 장면 위의 둥근 버튼.
    static let buttonCircle: CGFloat = 36
    static let buttonIcon: CGFloat = 15
    static let buttonSide: CGFloat = 16

    /// 이 높이보다 낮은 화면에서는 장면과 숫자판이 함께 들어가지 않는다.
    static let keypadScreen: CGFloat = 804
    /// 가장 큰 캐릭터의 머리 끝.
    static let characterTop: CGFloat = 158

    /// 벌크 그림에서 벽 표지판이 있는 자리(둘레로 한 점씩 넓게)와, 똑같은 벽 무늬가 다시 나오는 간격.
    static let bulkSign = CGRect(x: 23 * dot, y: 48 * dot, width: 41 * dot, height: 33 * dot)
    static let bulkWallRepeat: CGFloat = 40 * dot
    /// 벌크 4→5단계 동작에서 표지판이 벽에서 떨어지기 시작하는 그림.
    static let bulkSignFallFrame = 11
    /// 표지판을 보여줄 때 말풍선이 비켜 가는 왼쪽 자리.
    static let bulkSignEnd: CGFloat = 100

    /// 분석에서 장면의 가운데만 보여줄 때 위에서 자르는 만큼, 높이, 그 안의 말풍선.
    static let cardTop: CGFloat = 45
    static let cardHeight: CGFloat = 284
    static let cardBubbleTop: CGFloat = 14
    /// 공유하는 그림의 폭과 선명도. 도트 한 점이 6픽셀로 딱 떨어진다.
    static let shareWidth: CGFloat = 394
    static let shareScale: CGFloat = 3
    /// 홈 버튼이 있는 아이폰은 상태 표시줄이 낮아서 말풍선도 올린다.
    static func bubbleTop(_ usual: CGFloat, safeAreaTop: CGFloat) -> CGFloat {
        safeAreaTop < 40 ? safeAreaTop : usual
    }

    /// 캐릭터가 말풍선에 가려지지 않게 장면을 더 올릴 수 있는 만큼.
    static func maxLift(bubbleTop: CGFloat, shift: CGFloat) -> CGFloat {
        max(0, characterTop - shift - bubbleTop - buttonCircle)
    }
}
