import XCTest

/// 다른 통화로 적고, 실제 금액으로 고치고, 가계부 통화를 바꾼다.
@MainActor
final class CurrencyTests: WalletTestCase {
    /// EntryTests가 생활비를 정해 둔 진짜 저장소를 쓴다. 환율만 지어낸 것이다(1원 0.122엔).
    func test1Real() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-rates", "sample"]
        app.launch()
        XCTAssertTrue(app.buttons["직접 입력"].waitForExistence(timeout: 60))
        pause(2)

        record("9_currency_add") {
            openAddPayment(app)
            pickCurrency("원", in: app)
            check(app, shows: "엔으로 바꿔서 기록해요")
            XCTAssertFalse(app.buttons["PayPay"].exists, "원인데 PayPay를 고를 수 있다")
            Keypad(app).type("1000")
            check(app, shows: "약 122엔")
            check(app, shows: "오늘 환율")
            type("책", in: app)
            pause(1)
            app.buttons["지출 저장"].tap()
            check(app, row: "책", has: ["122엔", "1,000원"])
            pause(3)

            tapRow(app, "책")
            check(app, shows: "122엔으로 반영했어요")
            pause(2)
            app.buttons["금액 고치기"].tap()
            check(app, shows: "실제로 빠져나간 돈")
            pause(1)
            Keypad(app).type("130")
            pause(1)
            app.buttons["금액 저장"].tap()
            check(app, shows: "130엔으로 고쳤어요")
            pause(2)
            closeSheet(app)
            check(app, row: "책", has: ["130엔", "1,000원"])
            pause(2)
        }

        app.swipeDown()
        pause(1)
        record("10_currency_base") {
            openBeforeBuy(app)
            pickCurrency("달러", in: app)
            Keypad(app).type("2.50")
            check(app, price: "2.50달러")
            check(app, shows: "약 407엔")
            pause(2)
            app.buttons["닫기"].firstMatch.tap()
            pause(1.5)

            app.tabBars.buttons["설정"].tap()
            pause(1)
            changeBase(app, to: "한국")
            pause(1)
            app.buttons["원으로 바꾸기"].tap()
            check(app, shows: "가계부를 원으로 바꿨어요")
            pause(2)
            photograph("currency_changed")
            app.alerts.buttons["그대로 쓰기"].tap()
            check(app, row: "한 달 생활비", has: ["원"])
            check(app, row: "가계부 통화", has: ["원"])
            pause(1.5)
            app.tabBars.buttons["홈"].tap()
            // 실제로 빠져나간 130엔을 원으로 바꾼 금액. 처음 적은 금액은 그대로 남는다.
            check(app, row: "책", has: ["1,066원", "1,000원"])
            pause(3)
        }

        app.terminate()
        app.launch()
        check(app, row: "책", has: ["1,066원", "1,000원"])
    }

    /// 진짜 환율을 인터넷에서 받아온다. 저장하지 않는다.
    func test2RealRate() {
        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["직접 입력"].waitForExistence(timeout: 60))
        pause(1)
        openAddPayment(app)
        // 앞의 테스트가 가계부를 원으로 바꿔 두었다.
        XCTAssertTrue(row(app, "통화 바꾸기, 지금은 원").exists)
        pickCurrency("달러", in: app)
        Keypad(app).type("10")
        let rate = app.descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@", "약 1[0-9],[0-9]{3}원.*환율"))
        XCTAssertTrue(rate.firstMatch.waitForExistence(timeout: 25), "진짜 환율을 받지 못했다")
        photograph("currency_real_rate")
    }

    /// 인터넷이 안 되고 받아 둔 환율도 없을 때. 기록은 저장하고 예산에는 넣지 않는다.
    func test3NoInternet() {
        let app = launch("dust", ["-rates", "none"])
        check(app, shows: "440엔")
        openAddPayment(app)
        pickCurrency("위안", in: app)
        Keypad(app).type("12.50")
        check(app, shows: "환율을 아직 못 받았어요")
        photograph("currency_no_rate")
        app.buttons["지출 저장"].tap()
        XCTAssertTrue(app.buttons["직접 입력"].waitForExistence(timeout: 10))
        pause(1)
        check(app, shows: "440엔")
        check(app, row: "미정", has: ["12.50위안", "환율 기다리는 중"])
        app.swipeUp()
        pause(1)
        photograph("currency_waiting")

        openBeforeBuyFromTop(app)
        pickCurrency("원", in: app)
        Keypad(app).type("5000")
        check(app, shows: "환율을 아직 못 받았어요")
        pause(1)
        photograph("currency_before_buy_no_rate")
        app.buttons["닫기"].firstMatch.tap()
        pause(1)

        app.tabBars.buttons["설정"].tap()
        changeBase(app, to: "한국")
        app.buttons["원으로 바꾸기"].tap()
        check(app, shows: "환율을 받지 못했어요")
        app.alerts.buttons["확인"].tap()
        closeSheet(app)
        check(app, row: "한 달 생활비", has: ["90,000엔"])
        check(app, row: "가계부 통화", has: ["엔"])
    }

    /// docs/screens/next의 통화 그림과 같은 상태를 눌러서 만든다.
    func test4Screens() {
        let app = launch("currency")
        openAddPayment(app)
        Keypad(app).type("50000")
        type("선물", in: app)
        pickCurrency("원", in: app)
        XCTAssertTrue(app.buttons["기타"].isSelected)
        pickCurrency("원", in: app, photo: "currency_menu")
        app.buttons["날짜 오늘"].tap()
        pause(1.5)
        let eleventh = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS '11일' OR label CONTAINS 'December 11'"))
        XCTAssertTrue(eleventh.firstMatch.waitForExistence(timeout: 5))
        eleventh.firstMatch.tap()
        check(app, shows: "12월 11일 환율")
        pause(1)
        photograph("currency_past")
        app.buttons["닫기"].firstMatch.tap()
        pause(1.5)

        tapRow(app, "책")
        check(app, shows: "1,830엔으로 반영했어요")
        pause(1.5)
        photograph("currency_record")
        app.buttons["금액 고치기"].tap()
        check(app, shows: "실제로 빠져나간 돈")
        pause(1)
        Keypad(app).type("1880")
        pause(1)
        photograph("currency_fix_amount")
        app.buttons["금액 저장"].tap()
        check(app, shows: "1,880엔으로 고쳤어요")
        closeSheet(app)

        app.tabBars.buttons["설정"].tap()
        changeBase(app, to: "한국")
        pause(1)
        photograph("currency_settings")
        app.buttons["원으로 바꾸기"].tap()
        check(app, shows: "한 달 생활비는 737,705원이 됐어요")
        app.alerts.buttons["생활비 고치기"].tap()
        keypadIsReady(app)
        check(app, shows: "0원")
    }

    // MARK: 도구

    /// 시트 밖의 어두운 곳을 누른다.
    private func closeSheet(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        pause(1.5)
    }

    private func openBeforeBuyFromTop(_ app: XCUIApplication) {
        app.swipeDown()
        pause(1)
        openBeforeBuy(app)
    }

    private func changeBase(_ app: XCUIApplication, to country: String) {
        row(app, "가계부 통화").tap()
        let choice = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", country))
            .firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 10), app.debugDescription)
        pause(1)
        choice.tap()
        pause(1)
    }
}
