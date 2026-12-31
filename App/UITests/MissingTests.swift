import XCTest

/// PayPay 리포트의 한 달 합계와 비교한다. 예시는 12월 13일, 어제까지 33,000엔, 오늘 900엔이다.
@MainActor
final class MissingTests: WalletTestCase {
    func test1Compare() {
        let app = launch("buy")
        app.tabBars.buttons["설정"].tap()
        row(app, "빠진 결제 찾기").tap()
        keypadIsReady(app)
        XCTAssertFalse(app.buttons["비교하기"].isEnabled)
        Keypad(app).type("35800")
        photograph("missing_paid")
        app.buttons["비교하기"].tap()
        check(app, shows: "빠진 결제가 있을 수 있어요")
        check(app, shows: "1,900엔")
        check(app, shows: "33,900엔")
        pause(1)
        photograph("missing_result")

        // 환불 금액이 차액과 같을 때와 다를 때.
        enterRefund("1900", in: app)
        check(app, shows: "환불 때문일 수 있어요")
        pause(1)
        photograph("missing_refund")
        enterRefund("500", in: app)
        check(app, shows: "빠진 결제가 있을 수 있어요")

        // 보낸 돈 중 쓴 돈은 차액을 바꾸지 않는다.
        row(app, "보낸 돈 중 쓴 돈").tap()
        keypadIsReady(app)
        Keypad(app).type("10000")
        app.buttons["다음"].tap()
        check(app, shows: "보낸 돈 10,000엔 중 내가 쓴 돈")
        Keypad(app).type("30000")
        check(app, shows: "보낸 돈 10,000엔보다 많이 적을 수 없어요")
        XCTAssertFalse(app.buttons["쓴 돈 저장"].isEnabled)
        Keypad(app).delete(1)
        photograph("missing_sent")
        app.buttons["쓴 돈 저장"].tap()
        check(app, row: "보낸 돈 중 쓴 돈", has: ["3,000엔"])
        check(app, shows: "1,900엔")

        // 한 건은 직접 입력하고, 나머지는 미정으로 적는다.
        app.buttons["빠진 결제 직접 입력"].tap()
        XCTAssertTrue(app.buttons["지출 저장"].waitForExistence(timeout: 30))
        pause(1)
        Keypad(app).type("400")
        app.buttons["지출 저장"].tap()
        let rest = app.buttons["모르겠어요, 1,500엔을 미정으로 적기"]
        XCTAssertTrue(rest.waitForExistence(timeout: 10))
        pause(1)
        rest.tap()
        check(app, shows: "PayPay와 금액이 같아요")
        pause(1)
        photograph("missing_same")
        app.buttons["확인"].tap()

        // 처음 비교한 뒤에 한 번만 알림을 권한다.
        XCTAssertTrue(app.alerts.buttons["알려주세요"].waitForExistence(timeout: 10))
        pause(1)
        photograph("missing_reminder")
        app.alerts.buttons["알려주세요"].tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(system.alerts.firstMatch.waitForExistence(timeout: 10))
        system.alerts.buttons.element(boundBy: 1).tap()
        let reminder = app.switches.matching(
            NSPredicate(format: "label BEGINSWITH %@", "빠진 결제 확인 알림")
        ).firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 10))
        pause(1)
        XCTAssertEqual(reminder.value as? String, "1")
        photograph("settings_reminder")

        // (90,000 - 33,000 - 1,500 - 3,000) ÷ 19일 = 2,763엔. 오늘 쓴 돈은 900 + 400엔.
        app.tabBars.buttons["홈"].tap()
        check(app, shows: "1,463엔")
        app.tabBars.buttons["내역"].tap()
        check(app, shows: "38,800엔")
        check(app, shows: "날짜를 모르는 돈 4,500엔 포함")
        app.buttons["목록"].tap()
        pause(1)
        photograph("missing_history")
        check(app, shows: "빠진 결제 찾기로 적은 돈")
        row(app, "미정").tap()
        check(app, shows: "12월, 날짜 모름")
        pause(1)
        photograph("missing_purpose")
    }

    /// 지난달을 골라 비교한다. 앱 기록이 더 많으면 적는 버튼이 없다.
    func test2LastMonth() {
        let app = launch("history")
        app.tabBars.buttons["설정"].tap()
        row(app, "빠진 결제 찾기").tap()
        keypadIsReady(app)
        XCTAssertFalse(app.buttons["다음 달로"].isEnabled)
        app.buttons["지난달로"].tap()
        check(app, shows: "11월 支払い額(Paid)")
        XCTAssertFalse(app.buttons["지난달로"].isEnabled)
        Keypad(app).type("100")
        app.buttons["비교하기"].tap()
        check(app, shows: "앱 기록이 더 많아요")
        XCTAssertFalse(app.buttons["빠진 결제 직접 입력"].exists)
        row(app, "支払い額(Paid)").tap()
        keypadIsReady(app)
        check(app, shows: "11월 支払い額(Paid)")
    }

    private func enterRefund(_ digits: String, in app: XCUIApplication) {
        row(app, "환불(返金)").tap()
        keypadIsReady(app)
        pause(1)
        Keypad(app).type(digits)
        app.buttons["환불 금액 넣기"].tap()
        XCTAssertTrue(row(app, "환불(返金)").waitForExistence(timeout: 10))
        pause(1)
    }
}
