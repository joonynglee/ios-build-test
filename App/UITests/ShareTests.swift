import XCTest

/// 지어낸 결제 이미지를 진짜 공유 시트로 공유해 본다. 진짜 저장소를 쓴다.
///
/// 공유하는 쪽은 우리 앱의 시험용 버튼이다(ShareTestButtons). 실제 PayPay에서 되는지는 실제 iPhone에서 확인한다.
@MainActor
final class ShareTests: WalletTestCase {
    private func start(_ more: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-shareTest", "YES"] + more
        app.launch()
        if app.buttons["벌크로 시작하기"].waitForExistence(timeout: 5) {
            app.buttons["벌크로 시작하기"].tap()
        }
        XCTAssertTrue(app.buttons["다른 사진"].waitForExistence(timeout: 60))
        pause(2)
        if app.buttons["생활비 정하기"].exists { setBudget(app) }
        return app
    }

    /// 오늘 몫이 9,000엔이 되게 한다. 여기서 쓰는 돈이 오늘 몫을 넘으면 뒤에 하는 GoalTests가 홈에서 남은 돈을 찾지 못한다.
    /// 달 중간이면 말일까지 쓸 돈을 한 번 더 묻는다.
    private func setBudget(_ app: XCUIApplication) {
        let calendar = Calendar(identifier: .gregorian)
        let day = calendar.component(.day, from: Date())
        let days = calendar.range(of: .day, in: .month, for: Date())!.count
        app.buttons["생활비 정하기"].tap()
        keypadIsReady(app)
        pause(1.5)
        let keys = Keypad(app)
        if day > 1 {
            keys.type("270000")
            app.buttons["다음"].tap()
            check(app, shows: "말일까지 쓸 돈")
            pause(2)
        }
        keys.type(String(9_000 * (days - day + 1)))
        app.buttons["생활비 저장"].tap()
        XCTAssertTrue(app.tabBars.buttons["홈"].waitForExistence(timeout: 10))
        app.tabBars.buttons["홈"].tap()
        pause(2)
    }

    /// 공유 버튼을 누르고 공유 시트에서 우리 앱을 고른다.
    private func share(_ image: String, in app: XCUIApplication, photo: String? = nil) {
        app.buttons[image].tap()
        let icon = app.cells.matching(NSPredicate(format: "label == %@", "지갑")).firstMatch
        if !icon.waitForExistence(timeout: 20) {
            photograph("share_sheet_missing")
            save(Data(app.debugDescription.utf8), "share_sheet.txt")
            XCTFail("공유 시트에 우리 앱이 없다")
        }
        pause(1)
        if let photo { photograph(photo) }
        icon.tap()
    }

    private func check(_ app: XCUIApplication, shares text: String, photo: String? = nil) {
        let found = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", text)
        ).firstMatch
        if !found.waitForExistence(timeout: 30) {
            photograph("share_failed")
            save(Data(app.debugDescription.utf8), "share_failed.txt")
            XCTFail("공유 화면에 \"\(text)\"이 없다")
        }
        pause(1)
        if let photo { photograph(photo) }
    }

    private func closed(_ app: XCUIApplication, _ button: String) {
        app.buttons[button].firstMatch.tap()
        XCTAssertTrue(app.buttons["다른 사진"].wait(for: \.isHittable, toEqual: true, timeout: 15))
        pause(1)
    }

    /// 공유 화면이나 홈에 보이는 오늘 남은 돈. "720엔"
    private func amount(_ app: XCUIApplication, _ pattern: String) -> String? {
        let found = app.descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@", pattern)
        ).firstMatch
        guard found.waitForExistence(timeout: 8) else { return nil }
        return found.label.firstMatch(of: /[0-9,]+엔/).map { String($0.output) }
    }

    func test1Share() throws {
        let app = start()

        // 처음 보는 가게: 용도를 고르면 캐릭터와 함께 끝난다.
        share("새 가게", in: app, photo: "share_sheet")
        check(app, shares: "어디에 쓰셨어요?", photo: "share_new")
        check(app, shares: "480엔")
        type("카페", in: app)
        photograph("share_new_typed")
        app.buttons["용도 저장"].tap()
        check(app, shares: "카페로 기록했어요", photo: "share_recorded")
        closed(app, "확인")

        // 앱은 아직 공유 전의 기록을 들고 있다. 이때 직접 적어도 공유한 기록이 남아야 한다.
        openAddPayment(app)
        Keypad(app).type("300")
        type("간식", in: app)
        pickMethod("현금", in: app)
        app.buttons["지출 저장"].tap()
        XCTAssertTrue(app.buttons["다른 사진"].waitForExistence(timeout: 10))
        check(app, row: "카페", has: ["480엔"])
        check(app, row: "간식", has: ["300엔"])

        // 아는 가게: 바로 저장된다. 고치고, 되돌린다.
        share("다시 온 가게", in: app)
        check(app, shares: "카페로 기록했어요", photo: "share_known")
        let left = amount(app, "오늘 [0-9,]+엔 (남았어요|초과)")
        app.buttons["고치기"].tap()
        XCTAssertTrue(app.buttons["기록 저장"].waitForExistence(timeout: 10))
        pause(1)
        photograph("share_edit")
        let keys = Keypad(app)
        keys.delete(4)
        keys.type("860")
        app.buttons["기록 저장"].tap()
        check(app, shares: "860엔")
        XCTAssertNotEqual(left, amount(app, "오늘 [0-9,]+엔 (남았어요|초과)"))
        app.buttons["되돌리기"].tap()
        check(app, shares: "기록을 되돌렸어요", photo: "share_undone")
        closed(app, "닫기")

        // 한 번 더 공유해 두고, 앱을 다시 열면 바로 보인다. 남은 돈도 공유 화면과 같다.
        share("다시 온 가게", in: app)
        check(app, shares: "카페로 기록했어요")
        let shown = amount(app, "오늘 [0-9,]+엔 (남았어요|초과)")
        closed(app, "확인")
        XCUIDevice.shared.press(.home)
        pause(1.5)
        app.activate()
        check(app, row: "카페", has: ["1,180엔"])
        if let shown { check(app, shows: shown) }
        pause(2)
        photograph("share_home")
    }

    func test2Questions() {
        let app = start()

        // 결제 화면이 아니면 저장하지 않는다.
        share("다른 사진", in: app)
        check(app, shares: "결제 완료 화면이 아니에요", photo: "share_not_payment")
        closed(app, "닫기")

        // 금액의 단위를 못 읽으면 묻는다. 고쳐서 저장하면 용도를 묻고, 취소하면 저장하지 않는다.
        share("단위 없음", in: app)
        check(app, shares: "금액이 맞나요?", photo: "share_check")
        app.buttons["고치기"].tap()
        XCTAssertTrue(app.buttons["지출 저장"].waitForExistence(timeout: 10))
        pause(1)
        photograph("share_draft")
        app.buttons["지출 저장"].tap()
        check(app, shares: "어디에 쓰셨어요?")
        closed(app, "취소")

        // 맞다고 하고 용도는 고르지 않고 닫으면 미정으로 남는다.
        share("단위 없음", in: app)
        check(app, shares: "금액이 맞나요?")
        app.buttons["맞아요"].tap()
        check(app, shares: "어디에 쓰셨어요?")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        XCTAssertTrue(app.buttons["다른 사진"].wait(for: \.isHittable, toEqual: true, timeout: 15))

        // 같은 이미지를 또 공유하면 중복인지 묻는다.
        share("단위 없음", in: app)
        app.buttons["맞아요"].firstMatch.waitAndTap()
        check(app, shares: "중복인가요?", photo: "share_duplicate")
        closed(app, "중복이에요")

        XCUIDevice.shared.press(.home)
        pause(1.5)
        app.activate()
        check(app, row: "미정", has: ["1,200엔"])
        pause(1)
        photograph("share_home_unknown")
    }

    /// 다크 모드와 큰 글자는 ci/capture.sh가 바꾼 뒤에 부른다.
    func test3Appearance() {
        let app = start(["-shareMinutesAgo", "60"])
        share("다시 온 가게", in: app)
        let name = ProcessInfo.processInfo.environment["SHARE_LOOK"] ?? "look"
        let recorded = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "기록했어요")
        ).firstMatch
        XCTAssertTrue(recorded.waitForExistence(timeout: 30))
        pause(1)
        photograph("share_recorded_\(name)")
        app.swipeUp()
        app.buttons["되돌리기"].tap()
        check(app, shares: "기록을 되돌렸어요")
        closed(app, "닫기")
        share("단위 없음", in: app)
        check(app, shares: "금액이 맞나요?", photo: "share_check_\(name)")
        app.swipeUp()
        app.buttons["맞아요"].tap()
        pause(3)
        photograph("share_last_\(name)")
    }
}

extension XCUIElement {
    fileprivate func waitAndTap() {
        XCTAssertTrue(waitForExistence(timeout: 30))
        tap()
    }
}
