import SwiftUI
import UIKit

/// 결제 앱의 공유 버튼에서 우리 앱을 고르면 뜨는 화면. 결제 앱이 뒤에 보이게 바탕을 비워 둔다.
@objc(ShareViewController)
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let image = items.flatMap { $0.attachments ?? [] }
            .first { $0.canLoadObject(ofClass: UIImage.self) }
        let screen = ShareView(model: ShareModel(image: image)) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
        let host = UIHostingController(rootView: screen)
        host.view.backgroundColor = .clear
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }
}
