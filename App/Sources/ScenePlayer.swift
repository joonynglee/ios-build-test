import Observation
import SwiftUI
import WalletCore

/// 캐릭터 장면의 움직임과 대사. 홈과 "사기 전에 확인"이 하나를 같이 써서, 화면을 닫아도 이어진다.
@MainActor @Observable
final class ScenePlayer {
    let companion: Companion
    /// 하던 재생을 멈추고 새로 시작해야 할 때마다 커진다.
    private(set) var revision = 0
    /// 지금 보이는 단계. 옮기는 중이면 떠나온 단계다.
    /// `motion`은 그림이 바뀔 때마다 달라져서, 화면 전체가 보는 것은 단계가 바뀔 때만 바꾼다.
    private(set) var shape: WalletShape

    private let artist: SceneArtist
    private var motion: SceneMotion
    private var art: SceneArt?
    /// 지금 단계에서 하는 말과, 옮기는 중이면 도착해서 할 말.
    private var currentLine: String
    private var nextLine: String

    /// 시간을 마지막으로 흘려보낸 때와, 지금 재생하고 있는 화면 수.
    @ObservationIgnored private var lastTick = ContinuousClock.now
    @ObservationIgnored private var viewers = 0

    convenience init(companion: Companion, shape: WalletShape, line: String) {
        self.init(artist: SceneArtist(companion), shape: shape, line: line)
    }

    /// 같은 캐릭터를 다른 모습으로 하나 더 보여줄 때 쓴다. 그림은 `other`와 함께 쓰고 다시 불러오지 않는다.
    convenience init(sharing other: ScenePlayer, shape: WalletShape, line: String) {
        self.init(artist: other.artist, shape: shape, line: line)
    }

    private init(artist: SceneArtist, shape: WalletShape, line: String) {
        self.artist = artist
        companion = artist.companion
        motion = SceneMotion(schedules: artist.schedules, shape: shape)
        self.shape = shape
        currentLine = line
        nextLine = line
    }

    // MARK: 지금 모습

    var picture: SceneMotion.Picture { motion.picture }


    /// 그림을 아직 다 불러오지 않았으면 그 단계의 정지 그림.
    var image: Image {
        if let frame = art?[motion.picture] {
            Image(decorative: frame, scale: 1)
        } else {
            Image(decorative: companion.imageName(motion.shape))
        }
    }

    /// 단계를 옮기는 동안에는 말하지 않는다.
    var line: String? { motion.isChanging ? nil : currentLine }

    // MARK: 바꾸기

    func show(_ shape: WalletShape, after wait: Duration) {
        if shape != motion.target {
            nextLine = companion.lines(shape).randomElement() ?? ""
        }
        restart { $0.show(shape, after: wait) }
    }

    /// 아이폰의 "동작 줄이기"와 저전력 모드에 맞춘다.
    func follow(reduceMotion: Bool, lowPower: Bool) {
        restart { $0.setMoves(idle: !reduceMotion && !lowPower, change: !reduceMotion) }
    }

    // MARK: 재생

    /// 화면에 보이는 동안 재생한다. 부른 쪽이 취소하면 그 자리에 멈춘다.
    func run() async {
        guard motion.changeMoves else { return }
        await loadArt()
        guard !Task.isCancelled else { return }

        if viewers == 0 { lastTick = .now }
        viewers += 1
        defer { viewers -= 1 }
        while let wait = motion.untilNextFrame {
            do {
                try await Task.sleep(
                    until: lastTick + wait, tolerance: .milliseconds(2), clock: .continuous)
            } catch {
                return
            }
            tick()
        }
    }

    private func loadArt() async {
        if art == nil { art = await artist.art() }
    }

    private func tick() {
        let now = ContinuousClock.now
        update { $0.advance(by: now - lastTick) }
        lastTick = now
    }

    private func restart(_ change: (inout SceneMotion) -> Void) {
        if viewers > 0 { tick() }
        update(change)
        revision += 1
    }

    /// 새 단계에 도착하면 그때 대사를 바꾼다.
    private func update(_ change: (inout SceneMotion) -> Void) {
        let before = (motion.shape, motion.isChanging)
        change(&motion)
        if shape != motion.shape { shape = motion.shape }
        if !motion.isChanging, before != (motion.shape, false) { currentLine = nextLine }
    }
}
