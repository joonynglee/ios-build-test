import SwiftUI

/// 용도를 보여주는 그림. 우리가 만든 것이고, 적은 말을 보고 고른다. 모르는 말이면 동전이다.
enum PurposeIcon: String, CaseIterable {
    case bowl, coffee, bag, store, beer, train, shirt, popcorn, book, gift, pill, phone
    /// 나머지와 빈 화면, 목표.
    case coins, suitcase

    /// 전체 용도에서 고르는 것. 순서대로 보인다.
    static let choices: [(icon: PurposeIcon, title: String)] = [
        (.bowl, "식사"), (.coffee, "카페"), (.bag, "장보기"), (.store, "간식"), (.beer, "술"),
        (.train, "교통"), (.shirt, "쇼핑"), (.popcorn, "영화"), (.book, "책"), (.gift, "선물"),
        (.pill, "병원"), (.phone, "통신"),
    ]

    /// 이 말이 들어 있으면 그 그림이다. 앞에 있는 것이 먼저다.
    private static let parts: [(icon: PurposeIcon, words: [String])] = [
        (.coffee, ["카페", "커피", "디저트", "케이크"]),
        (.bowl, ["식사", "점심", "저녁", "아침", "야식", "외식", "배달", "라멘", "덮밥", "식당"]),
        (.beer, ["맥주", "술집", "술값", "회식", "이자카야", "와인"]),
        (.store, ["간식", "편의점", "과자", "음료", "아이스크림"]),
        (.bag, ["장보기", "마트", "생필품", "드러그", "식재료", "생활용품"]),
        (.train, ["교통", "지하철", "전철", "버스", "택시", "기차", "신칸센", "스이카", "충전"]),
        (.shirt, ["쇼핑", "운동화", "신발", "바지", "셔츠", "미용"]),
        (.popcorn, ["영화", "영상", "구독", "음악", "공연", "콘서트", "게임", "노래방"]),
        (.book, ["전자책", "서점", "교재", "교과서", "만화", "공책", "문구", "학원"]),
        (.gift, ["선물", "기념일", "축의금"]),
        (.pill, ["병원", "약국", "약값", "치과", "진료", "헬스"]),
        (.phone, ["통신", "휴대폰", "핸드폰", "전화", "인터넷", "데이터"]),
        (.suitcase, ["여행", "숙소", "호텔", "비행기", "항공"]),
    ]

    /// 한 글자인 말은 다른 말에 섞여 있을 수 있어서 따로 떨어져 있을 때만 본다.
    private static let short: [String: PurposeIcon] = [
        "밥": .bowl, "술": .beer, "옷": .shirt, "책": .book, "약": .pill, "차": .coffee, "빵": .store,
    ]

    /// - Parameter purpose: 용도를 적지 않았으면 `nil`.
    init(_ purpose: String?) {
        let purpose = purpose ?? ""
        let words = purpose.split(separator: " ").map(String.init)
        self =
            words.lazy.compactMap { Self.short[$0] }.first
            ?? Self.parts.first { part in part.words.contains { purpose.contains($0) } }?.icon
            ?? .coins
    }
}

struct IconView: View {
    let icon: PurposeIcon
    let size: CGFloat
    /// 파란 카드 위에서는 흰 그림을 쓴다.
    var isOnCard = false

    var body: some View {
        Image(decorative: "icon_\(icon.rawValue)" + (isOnCard ? "_card" : ""))
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .shadow(color: Palette.cardShadow, radius: size / 9, y: size / 9)
    }
}
