import CoreML
import UIKit
import Vision
import WalletCore

/// 이미지의 글자를 기기 안에서 읽는다. 이미지는 저장하지도 보내지도 않는다.
enum ReceiptReader {
    /// 큰 사진을 그대로 풀면 공유 화면에 허락된 메모리를 넘는다.
    private static let longestSide: CGFloat = 3_000

    static func lines(in image: UIImage) async throws -> [PayPayReceipt.Line] {
        guard let picture = await shrunk(image).cgImage else { return [] }
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [
            Locale.Language(identifier: "ja-JP"), Locale.Language(identifier: "en-US"),
        ]
        // 가게 이름과 숫자를 아는 낱말로 바꾸지 않고 보이는 그대로 읽는다.
        request.usesLanguageCorrection = false
        return try await read(picture, with: request).map {
            // Vision은 아래에서부터 잰다.
            let box = $0.boundingBox.cgRect
            return PayPayReceipt.Line(
                text: $0.transcript, top: Double(1 - box.maxY), height: Double(box.height))
        }
    }

    /// 글자를 읽는 전용 칩(Neural Engine)을 쓸 수 없으면 실패한다. 그때는 CPU로 한 번 더 읽는다.
    private static func read(_ picture: CGImage, with request: RecognizeTextRequest) async throws
        -> [RecognizedTextObservation]
    {
        do {
            return try await request.perform(on: picture)
        } catch {
            note("처음: \(error)")
            var retry = request
            for (stage, devices) in request.supportedComputeStageDevices {
                note("\(stage): \(devices)")
                let cpu = devices.first { if case .cpu = $0 { true } else { false } }
                if let cpu { retry.setComputeDevice(cpu, for: stage) }
            }
            do {
                return try await retry.perform(on: picture)
            } catch {
                note("CPU: \(error)")
                throw error
            }
        }
    }

    /// 시뮬레이터에서만 남기는 기록. 화면을 확인할 때 ci/capture.sh가 가져간다.
    static func note(_ text: String) {
        #if DEBUG && targetEnvironment(simulator)
            guard
                let folder = FileManager.default.containerURL(
                    forSecurityApplicationGroupIdentifier: "group.app.wallet")
            else { return }
            let file = folder.appending(path: "share-notes.txt")
            let before = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            try? Data((before + text + "\n").utf8).write(to: file)
        #endif
    }

    private static func shrunk(_ image: UIImage) async -> UIImage {
        let longest = max(image.size.width, image.size.height) * image.scale
        guard longest > longestSide else { return image }
        let ratio = longestSide / longest
        let size = CGSize(
            width: image.size.width * image.scale * ratio,
            height: image.size.height * image.scale * ratio)
        return await image.byPreparingThumbnail(ofSize: size) ?? image
    }
}
