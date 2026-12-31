import Foundation

/// 이어 붙인 그림 묶음 하나의 시간표. `docs/characters`의 `idle.json`, `change.json`에 들어 있는 모양이다.
public struct FrameSchedule: Equatable, Sendable, Decodable {
    public struct Step: Equatable, Sendable {
        /// 몇 번째 그림인지. 1부터 센다.
        public let frame: Int
        public let milliseconds: Int
    }

    /// 묶음에 들어 있는 그림 수.
    public let frames: Int
    /// 보여주는 순서. 비어 있지 않다.
    public let steps: [Step]

    private enum CodingKeys: CodingKey { case frames, steps }

    /// 없는 그림을 가리키거나 보여주는 시간이 없는 줄이 있으면 읽지 않는다.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let frames = try values.decode(Int.self, forKey: .frames)
        let rows = try values.decode([[Int]].self, forKey: .steps)
        guard !rows.isEmpty,
            rows.allSatisfy({ $0.count == 2 && (1...max(1, frames)).contains($0[0]) && $0[1] > 0 })
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .steps, in: values, debugDescription: "시간표가 맞지 않음")
        }
        self.frames = frames
        steps = rows.map { Step(frame: $0[0], milliseconds: $0[1]) }
    }
}

/// 캐릭터 하나의 시간표 전부.
public struct SceneSchedules: Equatable, Sendable {
    /// 1~5단계에서 가만히 있을 때.
    private let idle: [FrameSchedule]
    /// 1→2, 2→3, 3→4, 4→5단계로 바뀔 때.
    private let change: [FrameSchedule]

    public struct Missing: Error {
        public let name: String
    }

    /// - Parameters:
    ///   - character: 파일 이름 앞에 붙는 캐릭터 이름. `bulk`, `dust`, `god`.
    ///   - idle: `idle.json`의 내용.
    ///   - change: `change.json`의 내용.
    public init(character: String, idle: Data, change: Data) throws {
        func pick(_ names: [String], from data: Data) throws -> [FrameSchedule] {
            let all = try JSONDecoder().decode([String: FrameSchedule].self, from: data)
            return try names.map { name in
                guard let schedule = all[name] else { throw Missing(name: name) }
                return schedule
            }
        }
        self.idle = try pick((1...5).map { "\(character)\($0)" }, from: idle)
        self.change = try pick((1...4).map { "\(character)\($0)\($0 + 1)" }, from: change)
    }

    public func idle(_ shape: WalletShape) -> FrameSchedule { idle[shape.stage - 1] }

    /// `shape`에서 그다음 단계로 가는 동작. 5단계 다음은 없다.
    public func change(from shape: WalletShape) -> FrameSchedule { change[shape.stage - 1] }
}
