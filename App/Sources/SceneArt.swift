import ImageIO
import SwiftUI
import WalletCore

/// 캐릭터 하나의 움직이는 그림 전부. 재생하다가 늦지 않게 한 장씩 잘라 미리 풀어 둔다.
///
/// `CGImage`는 만든 뒤에 바뀌지 않으므로 다른 스레드에서 만들어 넘겨도 된다.
struct SceneArt: @unchecked Sendable {
    let companion: Companion
    private var images: [SceneMotion.Picture: CGImage] = [:]

    subscript(picture: SceneMotion.Picture) -> CGImage? { images[picture] }

    /// 그림이 많아서 화면을 멈추지 않게 메인 스레드 밖에서 부른다.
    init(_ companion: Companion, schedules: SceneSchedules) {
        self.companion = companion
        for shape in WalletShape.allCases {
            let idle = companion.imageName(shape) + "_idle"
            for (index, image) in Self.cut(idle, frames: schedules.idle(shape).frames).enumerated() {
                images[.idle(shape, frame: index + 1)] = image
            }
            guard shape != .skinny else { continue }
            let change = companion.imageName(shape) + "\(shape.stage + 1)"
            let frames = schedules.change(from: shape).frames
            for (index, image) in Self.cut(change, frames: frames).enumerated() {
                images[.change(from: shape, frame: index + 1)] = image
            }
        }
    }

    /// 세로로 이어 붙인 그림을 한 장씩 자른다.
    private static func cut(_ name: String, frames: Int) -> [CGImage] {
        let size = CGSize(width: SceneMetrics.dotsWide, height: SceneMetrics.dotsHigh)
        let decodeNow = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let strip = CGImageSourceCreateImageAtIndex(source, 0, decodeNow),
            strip.width == SceneMetrics.dotsWide, strip.height == SceneMetrics.dotsHigh * frames
        else {
            // 앱에서는 정지 그림을 대신 보여준다.
            assertionFailure("\(name).png이 없거나 크기가 다르다")
            return []
        }
        return (0..<frames).compactMap { index in
            let place = CGRect(origin: CGPoint(x: 0, y: size.height * CGFloat(index)), size: size)
            guard let frame = strip.cropping(to: place),
                let canvas = CGContext(
                    data: nil, width: frame.width, height: frame.height, bitsPerComponent: 8,
                    bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
                        | CGBitmapInfo.byteOrder32Little.rawValue)
            else { return nil }
            canvas.draw(frame, in: CGRect(origin: .zero, size: size))
            return canvas.makeImage()
        }
    }
}

/// 캐릭터 하나의 그림을 한 번만 불러와 여러 장면에 나눠 준다.
@MainActor
final class SceneArtist {
    let companion: Companion
    let schedules: SceneSchedules
    private var loading: Task<SceneArt, Never>?

    init(_ companion: Companion) {
        self.companion = companion
        schedules = companion.readSchedules()
    }

    func art() async -> SceneArt {
        let task =
            loading
            ?? Task.detached(priority: .userInitiated) { [companion, schedules] in
                SceneArt(companion, schedules: schedules)
            }
        loading = task
        return await task.value
    }
}

extension Companion {
    /// 움직임 시간표. 파일은 앱에 함께 들어 있고, 내용은 WalletCore 테스트가 확인한다.
    func readSchedules() -> SceneSchedules {
        func data(_ name: String) throws -> Data {
            try Data(contentsOf: Bundle.main.url(forResource: name, withExtension: "json")!)
        }
        return try! SceneSchedules(
            character: rawValue, idle: data("idle"), change: data("change"))
    }
}
