#if DEBUG
    import SwiftUI

    /// `-shareTest YES`로 켜면 나오는, 지어낸 결제 이미지를 공유하는 버튼. 공유 화면을 시뮬레이터에서 확인할 때만 쓴다.
    ///
    /// 글자의 순서만 실제 이미지와 같다(SPEC.md 2번). 가게와 금액은 지어냈다.
    struct ShareTestButtons: View {
        static var isOn: Bool { UserDefaults.standard.bool(forKey: "shareTest") }

        /// 이미지에 적힌 결제 시각. 같은 이미지를 다시 공유할 수 있게 처음 켰을 때로 둔다.
        /// `-shareMinutesAgo 60`이면 한 시간 전이다. 앞의 테스트가 적은 결제와 중복으로 보이지 않게 한다.
        @State private var paidAt = Date.now
            - Double(UserDefaults.standard.integer(forKey: "shareMinutesAgo") * 60)

        var body: some View {
            HStack(spacing: Spacing.tight) {
                button("새 가게", ["サンプル商店", "サンプル商店新宿1丁目店"], "480")
                button("다시 온 가게", ["サンプル商店", "サンプル商店新宿1丁目店"], "1,180")
                button("단위 없음", ["サンプル書店", "サンプル書店渋谷店"], "1,200", unit: "")
                button("다른 사진", nil, "")
            }
            .padding(.top, SceneMetrics.bubbleTop)
        }

        private func button(
            _ title: String, _ store: [String]?, _ amount: String, unit: String = "yen"
        ) -> some View {
            let image = Image(uiImage: picture(store, amount, unit))
            return ShareLink(item: image, preview: SharePreview(title, image: image)) {
                Text(title)
                    .typeStyle(.caption)
                    .foregroundStyle(Palette.sceneInk)
                    .padding(Spacing.near)
                    .background(Palette.scenePaper)
            }
        }

        private func picture(_ store: [String]?, _ amount: String, _ unit: String) -> UIImage {
            let size = CGSize(width: 1_170, height: 1_500)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                UIColor.white.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                guard let store else { return }
                var top: CGFloat = 200
                func line(_ parts: [(String, CGFloat)]) {
                    let text = NSMutableAttributedString()
                    for (part, size) in parts {
                        text.append(
                            NSAttributedString(
                                string: part,
                                attributes: [
                                    .font: UIFont.systemFont(ofSize: size, weight: .semibold),
                                    .foregroundColor: UIColor.black,
                                ]))
                    }
                    let box = text.size()
                    text.draw(at: CGPoint(x: (size.width - box.width) / 2, y: top))
                    top += box.height + 36
                }
                line([(store[0], 60)])
                line([(store[1], 40)])
                line([(time, 36)])
                line([(amount, 130), (unit.isEmpty ? "" : " " + unit, 56)])
                line([("Payment Completed", 48)])
                line([("Pending Points", 36)])
                line([("24 pt (to be awarded 1/30)", 36)])
            }
        }

        private var time: String {
            let part = Calendar(identifier: .gregorian).dateComponents(
                [.year, .month, .day, .hour, .minute], from: paidAt)
            return String(
                format: "%04d/%02d/%02d %02d:%02d", part.year!, part.month!, part.day!, part.hour!,
                part.minute!)
        }
    }
#endif
