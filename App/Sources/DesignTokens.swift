import SwiftUI
import WalletCore

// docs/design.md 3~5장과 10장의 값. 화면 코드에는 색이나 숫자를 직접 쓰지 않고 여기 것을 쓴다.

// MARK: 색

enum Palette {
    static let background = Color(light: 0xffffff, dark: 0x141415)
    /// 보조 버튼, 입력 칸, 생활비 상자.
    static let softSurface = Color(light: 0xf3f3f5, dark: 0x242426)
    static let track = Color(light: 0xdedee3, dark: 0x3b3b3e)
    static let text = Color(light: 0x17171a, dark: 0xf2f2f4)
    static let secondaryText = Color(light: 0x55555b, dark: 0xb4b4b9)
    static let caption = Color(light: 0x6a6a70, dark: 0x97979c)

    /// 아직 넣지 않은 금액 "0엔".
    static let placeholder = Color(light: 0xc4c4cb, dark: 0x4a4a4f)

    static let onAccent = Color.white

    /// 직접 입력의 날짜와 시각 알약, 고른 결제 방법.
    static let pill = Color(light: 0xe3e3e7, dark: 0x3b3b3e)
    static let segment = Color(light: 0xffffff, dark: 0x48484c)
    static let softShadow = Color.black.opacity(0.08)
    static let chevron = Color(hex: 0x8d8d92)

    /// 내역의 막대. 하루 몫을 넘긴 날이나 고른 날만 글자색으로 진하게 한다.
    static let bar = Color(light: 0xcfcfd6, dark: 0x4a4a4f)
    /// 달력의 앞으로 올 날, 더 갈 수 없는 달 화살표.
    static let disabled = Color(light: 0xc4c4cb, dark: 0x4a4a4f)
    /// 되돌릴 수 없는 "삭제". 늘 글자와 함께 쓴다.
    static let delete = Color(light: 0xc8281e, dark: 0xff8078)
    /// "초과"라는 글자. 금액은 글자색으로 둔다.
    static let over = delete

    /// 공유 화면의 카드 뒤를 어둡게 한다.
    static let dim = Color.black.opacity(0.4)

    /// 도트 장면 위의 것은 다크 모드에서도 그대로다.
    static let sceneInk = Color(hex: 0x1a1230)
    static let scenePaper = Color.white
    static let sceneIcon = Color(hex: 0x17171a)
}

extension Companion {
    /// 주 버튼 바탕.
    var accent: Color { Color(hex: accentHex.light) }
    /// 강조 글자와 선택 테두리.
    var accentText: Color { Color(light: accentHex.light, dark: accentHex.dark) }

    private var accentHex: (light: UInt32, dark: UInt32) {
        switch self {
        case .bulk: (0x1f5fe0, 0x8fc0ff)
        case .dust: (0x17805a, 0x36c98f)
        case .god: (0xcf1f5f, 0xff86b1)
        }
    }
}

extension UIColor {
    fileprivate convenience init(hex: UInt32) {
        self.init(
            red: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: 1)
    }
}

extension Color {
    fileprivate init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }

    fileprivate init(light: UInt32, dark: UInt32) {
        self.init(
            uiColor: UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? dark : light) })
    }
}

// MARK: 글자

/// 크기와 줄 높이는 아이폰의 글자 크기 설정을 따라 커진다.
struct TypeStyle {
    let size: CGFloat
    let line: CGFloat
    let weight: Font.Weight
    let relativeTo: Font.TextStyle

    /// 오늘 쓸 수 있는 돈, 직접 입력의 금액.
    static let hero = TypeStyle(size: 46, line: 54, weight: .bold, relativeTo: .largeTitle)
    /// 통화 버튼 옆에 다 들어가지 않는 긴 금액.
    static let longHero = TypeStyle(size: 36, line: 54, weight: .bold, relativeTo: .largeTitle)
    static let longAmount = TypeStyle(size: 36, line: 48, weight: .bold, relativeTo: .largeTitle)
    /// 사기 전에 확인의 금액.
    static let amount = TypeStyle(size: 40, line: 48, weight: .bold, relativeTo: .largeTitle)
    /// 아래에서 올라오는 시트의 제목.
    static let sheetTitle = TypeStyle(size: 24, line: 32, weight: .bold, relativeTo: .title2)
    /// 화면 제목.
    static let title = TypeStyle(size: 26, line: 34, weight: .bold, relativeTo: .title)
    /// 숫자판.
    static let key = TypeStyle(size: 26, line: 32, weight: .medium, relativeTo: .title)
    static let keyIcon = TypeStyle(size: 20, line: 32, weight: .medium, relativeTo: .title)
    /// 날짜 제목.
    static let section = TypeStyle(size: 18, line: 26, weight: .semibold, relativeTo: .headline)
    /// 거래의 용도.
    static let rowTitle = TypeStyle(size: 17, line: 24, weight: .medium, relativeTo: .body)
    /// 금액 왼쪽의 설명.
    static let rowLabel = TypeStyle(size: 17, line: 24, weight: .regular, relativeTo: .body)
    /// 거래 금액.
    static let rowAmount = TypeStyle(size: 17, line: 24, weight: .semibold, relativeTo: .body)
    static let body = TypeStyle(size: 16, line: 22, weight: .medium, relativeTo: .callout)
    /// 캐릭터의 설명.
    static let about = TypeStyle(size: 16, line: 24, weight: .regular, relativeTo: .callout)
    static let button = TypeStyle(size: 16, line: 22, weight: .semibold, relativeTo: .callout)
    /// 큰 금액 아래 설명, 하루 합계.
    static let note = TypeStyle(size: 15, line: 22, weight: .regular, relativeTo: .subheadline)
    static let caption = TypeStyle(size: 14, line: 20, weight: .regular, relativeTo: .footnote)
    /// 시트의 날짜, 달력과 목록을 바꾸는 버튼, "용도 적기".
    static let small = TypeStyle(size: 15, line: 22, weight: .medium, relativeTo: .subheadline)
    static let smallStrong = TypeStyle(
        size: 15, line: 22, weight: .semibold, relativeTo: .subheadline)
    /// 막대그래프의 "1일", 요일.
    static let axis = TypeStyle(size: 13, line: 18, weight: .regular, relativeTo: .caption)
    /// 달력의 날짜와 그날 쓴 돈.
    static let calendarDay = TypeStyle(size: 16, line: 28, weight: .medium, relativeTo: .callout)
    static let calendarAmount = TypeStyle(size: 12, line: 16, weight: .regular, relativeTo: .caption2)
    /// 막대그래프의 "오늘".
    static let axisStrong = TypeStyle(size: 13, line: 18, weight: .semibold, relativeTo: .caption)
    /// 달력에서 하루 몫을 넘긴 날.
    static let calendarOverAmount = TypeStyle(
        size: 12, line: 16, weight: .bold, relativeTo: .caption2)

    func with(_ newWeight: Font.Weight) -> TypeStyle {
        TypeStyle(size: size, line: line, weight: newWeight, relativeTo: relativeTo)
    }
}

extension WalletShape {
    /// 오늘 쓸 수 있는 돈의 굵기. 많이 남았을수록 굵다.
    var amountWeight: Font.Weight {
        switch self {
        case .plump: .heavy
        case .normal: .bold
        case .slim: .medium
        case .thin, .skinny: .light
        }
    }
}

private struct TypeStyleModifier: ViewModifier {
    @ScaledMetric private var size: CGFloat
    @ScaledMetric private var line: CGFloat
    private let weight: Font.Weight

    init(_ style: TypeStyle) {
        _size = ScaledMetric(wrappedValue: style.size, relativeTo: style.relativeTo)
        _line = ScaledMetric(wrappedValue: style.line, relativeTo: style.relativeTo)
        weight = style.weight
    }

    func body(content: Content) -> some View {
        content
            .font(.system(size: size, weight: weight))
            .frame(minHeight: line)
    }
}

extension View {
    func typeStyle(_ style: TypeStyle) -> some View { modifier(TypeStyleModifier(style)) }

    /// 긴 금액은 줄을 바꾸지 않고 크기를 줄인다.
    func amountFits() -> some View { lineLimit(1).minimumScaleFactor(0.5) }

    /// 글자의 속을 비우고 테두리만 남긴다.
    func hollow(_ isHollow: Bool) -> some View { modifier(Hollow(isHollow: isHollow)) }
}

/// SwiftUI의 `Text`에는 테두리만 그리는 방법이 없다. 여덟 방향으로 조금씩 옮긴 글자를 겹친 뒤 가운데를 파낸다.
private struct Hollow: ViewModifier {
    let isHollow: Bool

    func body(content: Content) -> some View {
        if isHollow {
            ZStack {
                ForEach(0..<8, id: \.self) { index in
                    let angle = CGFloat(index) * .pi / 4
                    content.offset(x: cos(angle) * Size.outline, y: sin(angle) * Size.outline)
                }
                content.blendMode(.destinationOut)
            }
            // 테두리가 바깥으로 나간 만큼 글자 사이를 벌린다.
            .tracking(Size.outline * 2)
            // 겹친 것끼리만 파내고 뒤의 배경은 건드리지 않는다.
            .compositingGroup()
        } else {
            content
        }
    }
}

extension Text {
    /// 금액이 들어간 문장. 줄 끝에서 "5,000"과 "엔"이 나뉘지 않는다. 화면 읽기에는 원래 문장을 넘긴다.
    static func sentence(_ text: String) -> Text {
        Text(verbatim: text.keepingAmountsWhole).accessibilityLabel(Text(verbatim: text))
    }

    /// "180엔 초과". 금액은 그대로 두고 "초과"만 빨갛게 한다.
    static func over(_ amount: String) -> Text {
        Text("\(Text(verbatim: amount)) \(Text(verbatim: "초과").foregroundStyle(Palette.over))")
    }
}

// MARK: 여백과 모양

enum Spacing {
    static let screen: CGFloat = 20
    static let box: CGFloat = 16
    static let sections: CGFloat = 32
    static let near: CGFloat = 8
    static let tight: CGFloat = 4
    /// 용도와 가게 이름 사이.
    static let lines: CGFloat = 2
    static let blocks: CGFloat = 12
    static let aboveBar: CGFloat = 11
    static let rowPadding: CGFloat = 10
    static let sheetTop: CGFloat = 25
    static let aboveButtons: CGFloat = 20
    static let aboveCaption: CGFloat = 6
    static let aboveResults: CGFloat = 14
    static let smallButton: CGFloat = 18
    /// 숫자판이 있는 시트의 위와 아래, 숫자판의 양옆.
    static let keypadSheetTop: CGFloat = 22
    static let keypadBottom: CGFloat = 26
    static let keypadSide: CGFloat = 12
    /// 제목줄과 금액 사이, 날짜 알약의 안쪽과 오른쪽.
    static let underTitleBar: CGFloat = 28
    static let pillPadding: CGFloat = 7
    static let pillSide: CGFloat = 10
    /// 상태 표시줄과 화면 제목 사이.
    static let aboveTitle: CGFloat = 7
    /// 내역의 달 이동 줄은 상태 표시줄에 조금 붙이고, 화살표가 글자 줄에 맞게 왼쪽으로 뺀다.
    static let monthTop: CGFloat = -6
    static let monthSide: CGFloat = -15
    /// 막대 사이, 달력이 양옆으로 나가는 만큼.
    static let bars: CGFloat = 3
    static let aboveBars: CGFloat = 24
    static let calendarSide: CGFloat = -4
    /// 아래에서 올라오는 시트의 위.
    static let sheetInside: CGFloat = 28
    static let aboveSave: CGFloat = 24
    /// 떠 있는 하단 메뉴에 마지막 줄이 가려지지 않게 두는 자리.
    static let listEnd: CGFloat = 32
    /// 목표 화면의 묶음 사이.
    static let goalSections: CGFloat = 40
    /// 캐릭터 고르기의 버튼 아래.
    static let pickBottom: CGFloat = 34
    /// 분석의 묶음 사이, 기록이 없을 때의 위.
    static let reportSections: CGFloat = 36
    static let emptyReport: CGFloat = 56
    /// 공유 화면의 카드와 화면 끝 사이.
    static let shareCard: CGFloat = 8

    /// 화면 맨 위에서 직접 입력의 제목줄까지. 홈 버튼이 있는 아이폰은 상태 표시줄 바로 밑이다.
    static func aboveTitleBar(safeAreaTop: CGFloat) -> CGFloat {
        safeAreaTop < 40 ? safeAreaTop : safeAreaTop - 6
    }
}

enum Radius {
    static let sheet: CGFloat = 28
    static let box: CGFloat = 16
    /// 공유 화면의 카드.
    static let shareCard: CGFloat = 36
    static let segment: CGFloat = 12
    /// 내역의 달력과 목록을 바꾸는 버튼.
    static let views: CGFloat = 14
    static let view: CGFloat = 10
    static let bar: CGFloat = 2
    /// 캐릭터 얼굴.
    static let face: CGFloat = 20
}

enum Size {
    static let homeButton: CGFloat = 52
    static let touch: CGFloat = 44
    static let budgetBar: CGFloat = 6
    /// 숫자판 한 칸의 높이.
    static let key: CGFloat = 56
    /// 작은 화면이나 큰 글자에서 결과를 보여줄 자리를 더 남긴다.
    static let smallKey: CGFloat = 46
    static let saveButton: CGFloat = 56
    static let closeIcon: CGFloat = 15
    /// 직접 입력의 칸 하나, 고른 결제 방법, "용도"라는 말의 폭, 달력의 폭.
    static let entryBox: CGFloat = 56
    static let segment: CGFloat = 48
    static let purposeLabel: CGFloat = 60
    /// 목표의 "이름"이라는 말과 고른 달의 폭.
    static let goalLabel: CGFloat = 68
    static let goalMonth: CGFloat = 88
    static let calendar: CGFloat = 320
    /// 캐릭터 얼굴(52×44의 두 배)과, 고른 얼굴의 테두리. 얼굴과 테두리 사이도 같은 만큼 띄운다.
    static let faceWidth: CGFloat = 104
    static let faceHeight: CGFloat = 88
    static let faceRing: CGFloat = 3
    /// 설정 한 줄.
    static let settingRow: CGFloat = 60
    static let chevron: CGFloat = 14
    /// 통화 버튼의 화살표, 고른 통화의 표시.
    static let menuChevron: CGFloat = 11
    static let checkmark: CGFloat = 16
    /// 내용이 긴 시트가 차지하는 화면의 비율.
    static let tallSheet: CGFloat = 0.62
    /// 내역.
    static let monthName: CGFloat = 104
    static let monthChevron: CGFloat = 18
    static let bars: CGFloat = 132
    /// 남은 날의 점선. 점의 굵기와 간격, 그 위에 글자를 둘 때 있어야 하는 높이.
    static let paceDot: CGFloat = 1.5
    static let paceGap: CGFloat = 6
    static let paceText: CGFloat = 56
    /// 남은 날이 이보다 적으면 글자가 막대와 겹친다.
    static let paceTextDays = 10
    static let lowBar: CGFloat = 4
    static let emptyBar: CGFloat = 3
    /// 분석의 가장 짧은 막대. 가장 긴 막대에 대한 비율.
    static let lowRatio: CGFloat = 0.02
    static let view: CGFloat = 36
    static let calendarCell: CGFloat = 56
    static let calendarToday: CGFloat = 28
    /// 속이 빈 금액의 테두리.
    static let outline: CGFloat = 1.25
}

/// 도트 장면. 도트 한 점은 화면의 2다.
enum SceneMetrics {
    static let dot: CGFloat = 2
    /// 그림 한 장의 점 수.
    static let dotsWide = 231
    static let dotsHigh = 180
    static let width = CGFloat(dotsWide) * dot
    static let height = CGFloat(dotsHigh) * dot
    static let sheetStart: CGFloat = 332
    /// 홈의 금액이 굴러가는 시간과, 덮고 있던 화면이 내려가기를 기다리는 시간(초).
    static let amountRoll = 0.6
    static let amountWait = 0.3

    static let bubbleFont = "Galmuri11-Bold"
    static let bubbleFontSize: CGFloat = 24
    static let bubbleTop: CGFloat = 57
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

    /// 분석에서 장면의 가운데만 보여줄 때 위에서 자르는 만큼, 높이, 그 안의 말풍선.
    static let cardTop: CGFloat = 45
    static let cardHeight: CGFloat = 284
    static let cardBubbleTop: CGFloat = 14
    /// 공유하는 그림의 폭과 선명도. 도트 한 점이 6픽셀로 딱 떨어진다.
    static let shareWidth: CGFloat = 394
    static let shareScale: CGFloat = 3
    /// 공유 화면 위의 장면 띠. 위에서 자르는 만큼, 높이, 그 안의 말풍선.
    static let stripTop: CGFloat = 160
    static let stripHeight: CGFloat = 172
    static let stripBubbleTop: CGFloat = 7

    /// 홈 버튼이 있는 아이폰은 상태 표시줄이 낮아서 말풍선도 올린다.
    static func bubbleTop(safeAreaTop: CGFloat) -> CGFloat {
        safeAreaTop < 40 ? safeAreaTop : bubbleTop
    }

    /// 캐릭터가 말풍선에 가려지지 않게 장면을 올릴 수 있는 만큼.
    static func maxLift(bubbleTop: CGFloat) -> CGFloat {
        characterTop - bubbleTop - buttonCircle
    }
}
