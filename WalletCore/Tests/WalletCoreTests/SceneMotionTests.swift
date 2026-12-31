import Foundation
import Testing

@testable import WalletCore

/// 앱에 들어가는 진짜 시간표. `docs/characters`에 있다.
private func readSchedules(_ character: String) throws -> SceneSchedules {
    let characters = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "docs/characters")
    return try SceneSchedules(
        character: character,
        idle: Data(contentsOf: characters.appending(path: "idle/idle.json")),
        change: Data(contentsOf: characters.appending(path: "change/change.json")))
}

extension FrameSchedule {
    fileprivate var total: Int { steps.map(\.milliseconds).reduce(0, +) }
}

extension SceneMotion {
    /// 1ms씩 흘려보내며 그림이 바뀐 순서를 모은다.
    fileprivate mutating func play(_ milliseconds: Int) -> [Picture] {
        var seen = [picture]
        for _ in 0..<milliseconds {
            advance(by: .milliseconds(1))
            if picture != seen.last { seen.append(picture) }
        }
        return seen
    }

    /// 다 옮길 때까지 걸린 시간(ms)과 지나간 단계.
    fileprivate mutating func travel() -> (time: Int, stages: [Int]) {
        var time = 0
        var stages = [shape.stage]
        while shape != target || isChanging, time < 60_000 {
            advance(by: .milliseconds(1))
            time += 1
            if shape.stage != stages.last { stages.append(shape.stage) }
        }
        return (time, stages)
    }
}

@Suite("캐릭터 움직임 시간표")
struct SceneScheduleTests {
    @Test("세 캐릭터의 시간표를 모두 읽는다", arguments: ["bulk", "dust", "god"])
    func reads(character: String) throws {
        let schedules = try readSchedules(character)
        for shape in WalletShape.allCases {
            #expect(schedules.idle(shape).total > 0)
            if shape != .skinny { #expect(schedules.change(from: shape).total > 0) }
        }
    }

    @Test("문서의 값과 같다")
    func values() throws {
        let dust = try readSchedules("dust")
        #expect(dust.idle(.plump).frames == 5)
        #expect(dust.idle(.plump).total == 5_140)
        #expect(dust.idle(.plump).steps[2] == .init(frame: 1, milliseconds: 500))
        #expect(dust.change(from: .thin).frames == 22)
        #expect(dust.change(from: .thin).total == 1_400)
    }

    @Test("없는 캐릭터나 맞지 않는 시간표는 읽지 않는다")
    func broken() {
        #expect(throws: SceneSchedules.Missing.self) { try readSchedules("cat") }
        for steps in ["[]", "[[3, 60]]", "[[0, 60]]", "[[1, 0]]", "[[1]]"] {
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(
                    FrameSchedule.self, from: Data(#"{"frames": 2, "steps": \#(steps)}"#.utf8))
            }
        }
    }
}

@Suite("캐릭터 움직임")
struct SceneMotionTests {
    private func start(_ shape: WalletShape, _ character: String = "dust") throws -> SceneMotion {
        SceneMotion(schedules: try readSchedules(character), shape: shape)
    }

    @Test("가만히 있으면 시간표대로 보여주고 처음으로 돌아간다")
    func idle() throws {
        var motion = try start(.plump)
        let frames = [1, 2, 1, 3, 1, 4, 5]
        #expect(motion.picture == .idle(.plump, frame: 1))
        #expect(motion.untilNextFrame == .milliseconds(900))
        #expect(motion.play(5_139) == frames.map { .idle(.plump, frame: $0) })
        motion.advance(by: .milliseconds(1))
        #expect(motion.picture == .idle(.plump, frame: 1))
        #expect(motion.untilNextFrame == .milliseconds(900))
    }

    @Test("한꺼번에 흐른 시간도 1ms씩 흐른 것과 같다")
    func longStep() throws {
        var once = try start(.plump)
        var slowly = once
        once.show(.skinny, after: SceneMotion.keypadWait)
        slowly.show(.skinny, after: SceneMotion.keypadWait)
        once.advance(by: .milliseconds(1_234))
        _ = slowly.play(1_234)
        #expect(once.picture == slowly.picture)
        #expect(once.untilNextFrame == slowly.untilNextFrame)
    }

    @Test("시간을 알려주지 않으면 멈춰 있다")
    func paused() throws {
        var motion = try start(.plump)
        motion.advance(by: .milliseconds(300))
        motion.advance(by: .zero)
        #expect(motion.untilNextFrame == .milliseconds(600))
    }

    @Test("숫자를 누르고 0.26초 뒤에 시작하고, 끝나면 새 단계의 첫 그림부터 움직인다")
    func oneStage() throws {
        var motion = try start(.thin)
        motion.show(.skinny, after: SceneMotion.keypadWait)
        motion.advance(by: .milliseconds(259))
        #expect(!motion.isChanging)
        #expect(motion.picture == .idle(.thin, frame: 1))

        motion.advance(by: .milliseconds(1))
        #expect(motion.isChanging)
        #expect(motion.picture == .change(from: .thin, frame: 1))

        let seen = motion.play(1_399)
        #expect(seen == (1...22).map { .change(from: .thin, frame: $0) })
        #expect(motion.isChanging)

        motion.advance(by: .milliseconds(1))
        #expect(!motion.isChanging)
        #expect(motion.picture == .idle(.skinny, frame: 1))
        #expect(motion.untilNextFrame == .milliseconds(1_200))
    }

    @Test("홈에서는 0.38초 뒤에 시작한다")
    func homeWait() throws {
        var motion = try start(.plump)
        motion.show(.normal, after: SceneMotion.homeWait)
        motion.advance(by: .milliseconds(379))
        #expect(motion.picture == .idle(.plump, frame: 1))
        motion.advance(by: .milliseconds(1))
        #expect(motion.picture == .change(from: .plump, frame: 1))
    }

    @Test("금액을 줄이면 같은 그림을 같은 시간만큼 거꾸로 보여준다")
    func backwards() throws {
        var motion = try start(.skinny, "bulk")
        motion.show(.thin, after: .zero)
        motion.advance(by: .zero)
        #expect(motion.picture == .change(from: .thin, frame: 23))
        #expect(motion.untilNextFrame == .milliseconds(90))
        #expect(motion.play(1_819) == (1...23).reversed().map { .change(from: .thin, frame: $0) })
        motion.advance(by: .milliseconds(1))
        #expect(motion.picture == .idle(.thin, frame: 1))
    }

    private static let trips: [(WalletShape, WalletShape, Int, [Int])] = [
        (.plump, .normal, 840, [1, 2]),
        (.normal, .thin, (720 + 1_420) * 10 / 15, [2, 3, 4]),
        (.skinny, .slim, (1_400 + 1_420) * 10 / 15, [5, 4, 3]),
        (.normal, .skinny, (720 + 1_420 + 1_400) * 10 / 22, [2, 3, 4, 5]),
        (.skinny, .plump, (840 + 720 + 1_420 + 1_400) * 10 / 22, [5, 4, 3, 2, 1]),
    ]

    @Test(
        "여러 단계를 건너뛰면 사이 동작을 차례로, 두 단계는 1.5배, 그보다 멀면 2.2배 빠르게",
        arguments: trips)
    func skipping(from: WalletShape, to: WalletShape, time: Int, stages: [Int]) throws {
        var motion = try start(from)
        motion.show(to, after: .zero)
        let trip = motion.travel()
        #expect(abs(trip.time - time) <= 1)
        #expect(trip.stages == stages)
        #expect(motion.picture == .idle(to, frame: 1))
    }

    @Test("빨리 누르는 동안에는 기다리고, 원래 단계로 돌아오면 움직이지 않는다")
    func typingFast() throws {
        var motion = try start(.normal)
        for target in [WalletShape.slim, .thin, .skinny] {
            motion.show(target, after: SceneMotion.keypadWait)
            motion.advance(by: .milliseconds(200))
            #expect(!motion.isChanging)
        }
        motion.show(.normal, after: SceneMotion.keypadWait)
        for _ in 0..<200 {
            motion.advance(by: .milliseconds(10))
            #expect(!motion.isChanging)
        }
        #expect(motion.shape == .normal)
    }

    @Test("동작 중에 단계가 또 바뀌면 지금 동작만 끝내고 새 단계로 이어 간다")
    func changingMidway() throws {
        var motion = try start(.plump)
        motion.show(.skinny, after: .zero)
        motion.advance(by: .milliseconds(100))  // 1→2가 2.2배로 도는 중
        motion.show(.plump, after: .milliseconds(100))
        let trip = motion.travel()
        #expect(trip.stages == [1, 2, 1])
        // 되돌아가는 것은 한 단계이므로 원래 속도다.
        let expected = 840 * 10 / 22 - 100 + 840
        #expect(abs(trip.time - expected) <= 1)
    }

    @Test("같은 단계로 다시 눌러도 하던 이동을 그대로 이어 간다")
    func sameTargetMidway() throws {
        var motion = try start(.normal)
        motion.show(.thin, after: .zero)
        motion.advance(by: .milliseconds(400))
        motion.show(.thin, after: SceneMotion.keypadWait)
        let trip = motion.travel()
        let expected = (720 + 1_420) * 10 / 15 - 400
        #expect(abs(trip.time - expected) <= 1)
    }

    @Test("동작이 끝났을 때 아직 누르는 중이면 말풍선을 숨긴 채 기다린다")
    func holding() throws {
        var motion = try start(.plump)
        motion.show(.normal, after: .zero)
        motion.advance(by: .milliseconds(830))
        motion.show(.slim, after: SceneMotion.keypadWait)
        motion.advance(by: .milliseconds(20))
        #expect(motion.picture == .idle(.normal, frame: 1))
        #expect(motion.isChanging)

        // 그 자리의 단계로 돌아오면 바로 끝난다.
        var staying = motion
        staying.show(.normal, after: SceneMotion.keypadWait)
        #expect(!staying.isChanging)

        motion.advance(by: .milliseconds(239))
        #expect(motion.picture == .idle(.normal, frame: 1))
        motion.advance(by: .milliseconds(1))
        #expect(motion.picture == .change(from: .normal, frame: 1))
    }

    @Test("동작 줄이기를 켜면 첫 그림만 보여주고 단계는 바로 바꾼다")
    func reduceMotion() throws {
        var motion = try start(.plump)
        motion.advance(by: .milliseconds(1_000))
        motion.setMoves(idle: false, change: false)
        #expect(motion.picture == .idle(.plump, frame: 1))
        #expect(motion.untilNextFrame == nil)

        motion.show(.skinny, after: SceneMotion.keypadWait)
        #expect(motion.picture == .idle(.skinny, frame: 1))
        #expect(!motion.isChanging)
        #expect(motion.untilNextFrame == nil)
        motion.advance(by: .seconds(10))
        #expect(motion.picture == .idle(.skinny, frame: 1))
    }

    @Test("옮기는 중에 동작 줄이기를 켜면 바로 도착한다")
    func reduceMotionMidway() throws {
        var motion = try start(.plump)
        motion.show(.thin, after: .zero)
        motion.advance(by: .milliseconds(500))
        motion.setMoves(idle: false, change: false)
        #expect(motion.picture == .idle(.thin, frame: 1))
        #expect(!motion.isChanging)
    }

    @Test("저전력 모드에서는 가만히 있을 때만 멈추고, 바뀌는 동작은 보여준다")
    func lowPower() throws {
        var motion = try start(.plump)
        motion.setMoves(idle: false, change: true)
        #expect(motion.untilNextFrame == nil)

        motion.show(.normal, after: SceneMotion.keypadWait)
        #expect(motion.untilNextFrame == SceneMotion.keypadWait)
        let trip = motion.travel()
        #expect(trip.time == 260 + 840)
        #expect(trip.stages == [1, 2])
        #expect(motion.picture == .idle(.normal, frame: 1))
        #expect(motion.untilNextFrame == nil)

        motion.setMoves(idle: true, change: true)
        #expect(motion.untilNextFrame == .milliseconds(800))
    }

    @Test("언제 어떻게 눌러도 있는 그림만 보여주고, 손을 떼면 마지막 단계에 도착한다", arguments: 1...60)
    func random(seed: Int) throws {
        var dice = Dice(state: UInt64(seed))
        let character = ["bulk", "dust", "god"][dice.roll(0...2)]
        let schedules = try readSchedules(character)
        var motion = SceneMotion(schedules: schedules, shape: WalletShape.allCases[dice.roll(0...4)])
        /// 같은 일을 하되 시간을 잘게 나눠 흘려보낸다.
        var slow = motion
        for _ in 1...60 {
            switch dice.roll(1...10) {
            case ...5:
                let shape = WalletShape.allCases[dice.roll(0...4)]
                let wait = dice.chance(50) ? SceneMotion.keypadWait : SceneMotion.homeWait
                motion.show(shape, after: wait)
                slow.show(shape, after: wait)
            case 6:
                let (idle, change) = (dice.chance(70), dice.chance(80))
                motion.setMoves(idle: idle, change: change)
                slow.setMoves(idle: idle, change: change)
            default: break
            }
            let time = dice.roll(0...1_500)
            motion.advance(by: .milliseconds(time))
            let first = dice.roll(0...time)
            slow.advance(by: .milliseconds(first))
            slow.advance(by: .milliseconds(time - first))
            #expect(motion.picture == slow.picture)
            #expect(motion.untilNextFrame == slow.untilNextFrame)
            #expect(motion.isChanging == slow.isChanging)
            switch motion.picture {
            case .idle(let shape, let frame):
                #expect((1...schedules.idle(shape).frames).contains(frame))
            case .change(let shape, let frame):
                #expect((1...schedules.change(from: shape).frames).contains(frame))
            }
        }
        motion.advance(by: .seconds(30))
        #expect(motion.shape == motion.target)
        #expect(!motion.isChanging)
    }
}
