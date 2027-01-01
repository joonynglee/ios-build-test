import XCTest

/// 단축어가 부를 일을 시험용 버튼으로 대신 부르고, 뜬 알림에 답장한다(PayPayTestButtons). 진짜 저장소를 쓴다.
///
/// 단축어가 실제로 우리 앱을 부르는지는 실제 iPhone에서 확인한다.
@MainActor
final class NoticeTests: WalletTestCase {
    private let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    func test1Reply() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-paypayTest", "YES"]
        app.launch()
        if app.buttons["벌크로 시작하기"].waitForExistence(timeout: 5) {
            app.buttons["벌크로 시작하기"].tap()
        }
        let closed = app.buttons["PayPay 닫음"]
        XCTAssertTrue(closed.waitForExistence(timeout: 60))
        pause(2)

        // 닫았을 때. 금액을 알 수 없는 답장이면 다시 묻는다.
        closed.tap()
        // 앞의 테스트에서 이미 허용했으면 묻지 않고 바로 뜬다. 묻는 창을 찾는 동안 배너가 사라지지 않게 먼저 본다.
        if !banner("방금 결제했어요?").waitForExistence(timeout: 4) { allowNotices(app) }
        reply("우표", to: "방금 결제했어요?", photo: "notice_closed")
        reply("968 우표", to: "금액을 알 수 없어요")
        check(app, row: "우표", has: ["968엔"])

        // 결제 알림이 왔을 때.
        app.buttons["결제 알림"].tap()
        reply("공책", to: "어디에 쓰셨어요?", photo: "notice_paid")
        check(app, row: "공책", has: ["サンプル食堂", "1,480엔"])

        // 같은 알림이 또 오거나 광고가 오면 아무 일도 없다.
        app.buttons["결제 알림"].tap()
        app.buttons["광고 알림"].tap()
        XCTAssertFalse(banner("").waitForExistence(timeout: 4))
        XCTAssertEqual(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "공책")).count, 1)
        photograph("notice_home")
    }

    private func banner(_ title: String) -> XCUIElement {
        let looks = system.descendants(matching: .any).matching(
            identifier: "NotificationShortLookView")
        return title.isEmpty
            ? looks.firstMatch
            : looks.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
    }

    /// 배너를 길게 눌러 펼치고 답장한다.
    private func reply(_ text: String, to title: String, photo: String? = nil) {
        let found = banner(title)
        XCTAssertTrue(found.waitForExistence(timeout: 10), system.debugDescription)
        if let photo { photograph(photo) }
        // 빨리 쓸어내리면 배너가 닫힌다.
        found.press(forDuration: 1.5)
        let answer = system.buttons["답장"]
        let field = system.descendants(matching: .any).matching(
            NSPredicate(
                format: "elementType IN %@",
                [XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue])
        ).firstMatch
        if answer.waitForExistence(timeout: 5) { answer.tap() }
        if !field.waitForExistence(timeout: 5) { photograph("notice_no_field") }
        XCTAssertTrue(field.exists, system.debugDescription)
        field.typeText(text)
        pause(1)
        if let photo { photograph("\(photo)_reply") }
        system.buttons["보내기"].tap()
        pause(2)
    }
}
