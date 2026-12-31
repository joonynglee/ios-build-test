import WalletCore

/// 사용자가 고르는 캐릭터. 그림과 대사만 다르고 계산은 모두 같다. 대사는 docs/characters/characters.md.
enum Companion: String, CaseIterable, Codable {
    case bulk, dust, god

    var name: String {
        switch self {
        case .bulk: "벌크"
        case .dust: "먼지"
        case .god: "질러"
        }
    }

    var faceName: String { "\(rawValue)_face" }

    /// 고르는 화면에서 하는 첫인사와 소개.
    var greeting: String {
        switch self {
        case .bulk: "하체 빼고 다 해줄게"
        case .dust: "월세는 안 냅니다"
        case .god: "우리 쇼핑 갈까?"
        }
    }

    var introduction: String {
        switch self {
        case .bulk: "돈 쓰면 근손실 오는 헬창 지갑"
        case .dust: "지갑 속에 눌러사는 백수 먼지"
        case .god: "돈 쓰라고 꼬시는 악당"
        }
    }

    var explanation: String {
        switch self {
        case .bulk: "돈을 쓸수록 근육이 빠지고, 다음 날 아침에 벌크업해서 돌아와요."
        case .dust: "돈을 쓸수록 살림이 하나씩 압류되고, 다음 날 아침에 전부 돌아와요."
        case .god: "돈을 쓸수록 거대해져요. 하루 종일 심심하게 만들면 내가 이겨요."
        }
    }

    func imageName(_ shape: WalletShape) -> String { "\(rawValue)\(shape.stage)" }

    /// 처음 가는 가게에서 결제했을 때 알림으로 묻는 말. 1단계 그대로면 농담을 붙이지 않는다.
    func question(_ shape: WalletShape) -> String {
        let jokes =
            switch self {
            case .bulk: ["내 단백질", "이두가 빠졌어요.", "팔이 안 올라가요.", "운동복이 헐렁해요."]
            case .dust: ["냉장고가 나갔어요.", "화분이 나갔어요.", "소파가 나갔어요.", "전기가 나갔어요."]
            case .god: ["드디어!", "좋은 소비였다.", "더 커지는 중.", "최고의 하루다."]
            }
        let question = "어디에 쓰셨어요?"
        return switch shape {
        case .plump: question
        case .normal: "\(jokes[0]) \(question)"
        case .slim: "\(jokes[1]) \(question)"
        case .thin: "\(jokes[2]) \(question)"
        case .skinny: "\(jokes[3]) \(question)"
        }
    }

    /// 그 단계에서 하는 말. 이 중 하나를 무작위로 보여준다.
    func lines(_ shape: WalletShape) -> [String] {
        switch self {
        case .bulk:
            switch shape {
            case .plump: ["오늘 펌핑 미쳤다", "문이 좁네. 어깨 때문에", "거울 어디 있어?"]
            case .normal: ["아직 티 안 나", "조명 탓이야", "이 정도는 물 빠진 거야"]
            case .slim: ["내 이두 어디 갔어", "티셔츠가 갑자기 크네", "방금 뭐 빠졌는데"]
            case .thin: ["근손실이야 이거…", "뚜껑이 안 열려", "빈 봉도 무겁다"]
            case .skinny: ["오늘은 쉬는 날로 하자", "바람 불면 말해줘", "내일은 하체… 아니다"]
            }
        case .dust:
            switch shape {
            case .plump: ["월급날이 제일 좋아", "여기 살기 좋네요", "오늘은 아무것도 안 했어요"]
            case .normal: ["냉장고 보신 분", "푸딩도 들어 있었는데", "벽이 허전하네요"]
            case .slim: ["화분은 왜 가져가", "이름도 지어줬는데", "공기가 탁해졌어요"]
            case .thin: ["상자도 편해요", "너무하시네요", "미니멀리즘입니다"]
            case .skinny: ["불 좀 켜주세요", "신문이 따뜻하네요", "그래도 이사는 안 가요"]
            }
        case .god:
            switch shape {
            case .plump: ["뭐라도 좀 사봐…", "나 여기 있는 거 알지?", "구경만 하자, 구경만"]
            case .normal: ["하나만 더 사자", "시작이 좋은데?", "이제 몸 좀 풀렸다"]
            case .slim: ["그거 잘 어울려", "고민은 배송만 늦춰", "나 좀 큰 것 같지 않아?"]
            case .thin: ["역시 안목 있어", "오늘 좀 통하는데?", "구름이 삐걱거려"]
            case .skinny: ["잘 샀어! 또 사!", "내가 이겼다!", "천장에 닿았어"]
            }
        }
    }
}

/// 홈에서 마지막으로 보여준 모습. 앱을 새로 켜도 여기서 시작해 지금 단계로 움직인다.
struct ShownScene: Codable, Equatable {
    let companion: Companion
    let shape: WalletShape
}
