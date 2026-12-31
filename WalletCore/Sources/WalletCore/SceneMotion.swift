/// 캐릭터 장면이 지금 어떤 그림을 보여줘야 하는지 정한다. 규칙은 docs/design.md 7장.
///
/// 시계를 직접 보지 않는다. 화면이 흐른 시간을 `advance(by:)`로 알려줄 때만 움직이므로,
/// 알려주지 않으면 시간표도 그대로 멈춘다.
public struct SceneMotion: Sendable {
    public enum Picture: Hashable, Sendable {
        /// 그 단계에서 가만히 있을 때의 몇 번째 그림.
        case idle(WalletShape, frame: Int)
        /// `from`에서 그다음 단계로 가는 동작의 몇 번째 그림. 거꾸로 갈 때도 같은 묶음을 쓴다.
        case change(from: WalletShape, frame: Int)
    }

    /// 사기 전에 확인에서 마지막으로 숫자를 누른 뒤 기다리는 시간.
    public static let keypadWait = Duration.milliseconds(260)
    /// 홈에서 단계가 바뀐 뒤 기다리는 시간.
    public static let homeWait = Duration.milliseconds(380)

    private enum Act: Equatable {
        case idle
        /// 바로 옆 단계 `next`로 가는 동작.
        case change(to: WalletShape)
    }

    private let schedules: SceneSchedules
    /// 지금 서 있는 단계. 동작 중에는 그 동작을 시작한 단계다.
    public private(set) var shape: WalletShape
    /// 가려는 단계.
    public private(set) var target: WalletShape
    /// 단계를 옮기는 중인지. 말풍선은 이동하는 내내 숨긴다.
    public private(set) var isChanging = false

    /// 가만히 있을 때도 움직이는지. "동작 줄이기"나 저전력 모드에서는 첫 그림만 보여준다.
    public private(set) var idleMoves = true
    /// 단계가 바뀔 때 동작을 보여주는지. "동작 줄이기"에서는 그림만 바꾼다.
    public private(set) var changeMoves = true

    private var act = Act.idle
    private var step = 0
    /// 지금 그림을 더 보여줄 시간. 멈춰 있는 그림이면 `nil`.
    private var stepLeft: Duration?
    /// 이동을 시작하기 전에 더 기다릴 시간.
    private var waitLeft = Duration.zero
    /// 이번 이동에서 가려던 단계와 빠르기(%).
    private var journey: (target: WalletShape, speed: Int)

    public init(schedules: SceneSchedules, shape: WalletShape) {
        self.schedules = schedules
        self.shape = shape
        target = shape
        journey = (shape, 100)
        begin(.idle)
    }

    // MARK: 지금 모습

    public var picture: Picture {
        switch act {
        case .idle: .idle(shape, frame: steps[step].frame)
        case .change(let next): .change(from: min(shape, next), frame: steps[step].frame)
        }
    }

    /// 그림이 다음에 바뀔 수 있을 때까지 남은 시간. 더 움직일 일이 없으면 `nil`.
    public var untilNextFrame: Duration? {
        guard act == .idle, shape != target else { return stepLeft }
        return min(waitLeft, stepLeft ?? waitLeft)
    }

    // MARK: 바꾸기

    /// 캐릭터를 `target` 단계로 보낸다. `wait` 안에 다시 부르면 처음부터 다시 기다린다.
    ///
    /// 이미 옮기는 중이면 지금 동작만 끝까지 보여준 뒤 새 단계로 이어 간다.
    public mutating func show(_ target: WalletShape, after wait: Duration) {
        self.target = target
        guard changeMoves else { return settle() }
        waitLeft = wait
        // 떠나기 전에, 또는 이어 가려고 잠깐 선 자리에서 제자리로 돌아왔다.
        if act == .idle, target == shape { isChanging = false }
    }

    /// 아이폰 설정에 맞춘다. 옮기는 중에 동작을 끄면 바로 도착한다.
    public mutating func setMoves(idle: Bool, change: Bool) {
        guard idle != idleMoves || change != changeMoves else { return }
        idleMoves = idle
        changeMoves = change
        if !change {
            settle()
        } else if act == .idle {
            begin(.idle)
        }
    }

    /// 시간이 `elapsed`만큼 흘렀다.
    public mutating func advance(by elapsed: Duration) {
        var rest = elapsed
        while let next = untilNextFrame, next <= rest {
            spend(next)
            rest -= next
            moveOn()
        }
        spend(rest)
    }

    // MARK: 안에서만 쓰는 것

    private var steps: [FrameSchedule.Step] {
        switch act {
        case .idle: schedules.idle(shape).steps
        case .change(let next):
            next > shape
                ? schedules.change(from: shape).steps
                : schedules.change(from: next).steps.reversed()
        }
    }

    private mutating func spend(_ time: Duration) {
        if let left = stepLeft { stepLeft = left - time }
        waitLeft = max(.zero, waitLeft - time)
    }

    /// 기다림이나 지금 그림의 시간이 끝났을 때 다음으로 넘어간다.
    private mutating func moveOn() {
        if act == .idle, shape != target, waitLeft == .zero {
            depart()
        } else if stepLeft == .zero {
            if step + 1 < steps.count {
                go(to: step + 1)
            } else if case .change(let next) = act {
                arrive(at: next)
            } else {
                go(to: 0)
            }
        }
    }

    private mutating func depart() {
        let distance = abs(target.stage - shape.stage)
        journey = (target, distance >= 3 ? 220 : distance == 2 ? 150 : 100)
        isChanging = true
        begin(.change(to: neighbor))
    }

    private mutating func arrive(at next: WalletShape) {
        shape = next
        if shape == target {
            settle()
        } else if journey.target == target {
            begin(.change(to: neighbor))
        } else if waitLeft == .zero {
            depart()
        } else {
            // 아직 숫자를 누르는 중이다. 말풍선은 숨긴 채 잠깐 서서 기다린다.
            begin(.idle)
        }
    }

    private mutating func settle() {
        shape = target
        isChanging = false
        waitLeft = .zero
        begin(.idle)
    }

    /// `target` 쪽으로 바로 옆 단계.
    private var neighbor: WalletShape {
        WalletShape.allCases[shape.stage - 1 + (target > shape ? 1 : -1)]
    }

    private mutating func begin(_ act: Act) {
        self.act = act
        go(to: 0)
    }

    private mutating func go(to step: Int) {
        self.step = step
        let microseconds = steps[step].milliseconds * 1_000
        stepLeft =
            act == .idle
            ? (idleMoves ? .microseconds(microseconds) : nil)
            : .microseconds(microseconds * 100 / journey.speed)
    }
}

extension WalletShape: Comparable {
    /// 돈을 많이 남긴 단계가 먼저다.
    public static func < (left: Self, right: Self) -> Bool { left.stage < right.stage }
}
