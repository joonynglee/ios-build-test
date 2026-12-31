import XCTest

/// 내역에서 달을 옮기고, 날짜를 눌러 그날 기록을 보고 고친다.
@MainActor
final class HistoryTests: WalletTestCase {
    func test1Browse() {
        let app = launch("history")
        record("9_history") {
            app.tabBars.buttons["내역"].tap()
            check(app, shows: "34,580엔")
            check(app, shows: "12일 중 8일은 하루 몫을 지켰어요")
            check(app, shows: "하루 몫을 넘긴 날은 모두 4일. 내일부터 하루에 3,078엔씩")
            XCTAssertFalse(app.buttons["다음 달"].isEnabled)
            pause(2)

            app.buttons["이전 달"].tap()
            check(app, shows: "77,800엔")
            check(app, shows: "12,200엔 남겼어요")
            check(app, shows: "하루 몫을 넘긴 날은 모두 8일")
            XCTAssertFalse(app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS '내일부터 하루에'")).firstMatch.exists)
            XCTAssertFalse(app.buttons["이전 달"].isEnabled)
            pause(2)
            photograph("history_past_month")
            app.buttons["다음 달"].tap()
            check(app, shows: "34,580엔")

            app.buttons["12월 5일 8,120엔, 하루 몫을 넘긴 날"].tap()
            check(app, shows: "12월 5일 토요일")
            pause(2)
            photograph("history_day")
            row(app, "운동화").tap()
            check(app, shows: "용도 고치기")
            pause(1.5)
            photograph("purpose")
            app.buttons["카페"].tap()
            pause(1)
            app.buttons["용도 저장"].tap()
            XCTAssertTrue(row(app, "카페").waitForExistence(timeout: 10))
            pause(1.5)
            closeSheet(app)

            app.buttons["목록"].tap()
            check(app, shows: "어제")
            pause(1.5)
            app.swipeUp()
            pause(2)
        }
        // 용도만 바꿨으므로 금액은 그대로다.
        app.swipeDown()
        check(app, shows: "34,580엔")
    }

    /// 지난 날에 직접 입력하고, 안 쓴 날과 앞으로 올 날을 눌러 본다.
    func test2AddOnDay() {
        let app = launch("history")
        app.tabBars.buttons["내역"].tap()
        XCTAssertTrue(app.buttons["12월 14일 쓴 돈 없음"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["12월 14일 쓴 돈 없음"].isEnabled, "앞으로 올 날을 고를 수 있다")
        app.buttons["이전 달"].tap()
        XCTAssertTrue(app.buttons["11월 7일 7,580엔, 하루 몫을 넘긴 날"].exists)
        XCTAssertTrue(app.buttons["11월 8일 2,210엔"].exists)
        app.buttons["11월 9일 쓴 돈 없음"].tap()
        check(app, shows: "쓴 돈이 없어요")
        photograph("history_day_empty")
        app.buttons["이날 지출 직접 입력"].tap()
        check(app, shows: "11월 9일에 쓴 돈")
        keypadIsReady(app)
        pause(1)
        Keypad(app).type("500")
        app.buttons["지출 저장"].tap()
        XCTAssertTrue(row(app, "미정").waitForExistence(timeout: 10))
        photograph("history_day_unknown")
        closeSheet(app)
        check(app, shows: "78,300엔")
        XCTAssertTrue(app.buttons["11월 9일 500엔"].exists)
    }

    /// 홈에서 오늘 기록의 날짜를 11일로 옮긴다.
    func test3MoveDate() {
        let app = launch("dust")
        tapRow(app, "카페")
        app.buttons["기록 고치기"].tap()
        check(app, shows: "오늘 쓴 돈")
        // 뒤에 깔린 용도 시트에도 같은 칸이 있다.
        for field in app.textFields.matching(identifier: "용도").allElementsBoundByIndex {
            XCTAssertEqual(field.value as? String, "카페")
        }
        pause(1)
        photograph("edit")
        app.buttons["날짜 오늘"].tap()
        let eleventh = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS '11일' OR label CONTAINS 'December 11'"))
        XCTAssertTrue(eleventh.firstMatch.waitForExistence(timeout: 5))
        eleventh.firstMatch.tap()
        check(app, shows: "12월 11일에 쓴 돈")
        pause(1)
        app.buttons["기록 저장"].tap()
        // (90,000 - 33,680) ÷ 19 = 2,964엔에서 1,880엔을 썼다.
        check(app, shows: "1,084엔")

        app.tabBars.buttons["내역"].tap()
        check(app, shows: "35,560엔")
        XCTAssertTrue(app.buttons["12월 11일 3,080엔, 하루 몫을 넘긴 날"].exists)
        XCTAssertTrue(app.buttons["12월 13일 1,880엔"].exists)
    }

    /// 용도를 비워 둔 기록에 나중에 용도를 적는다.
    func test4FillPurpose() {
        let app = launch("dust")
        openAddPayment(app)
        Keypad(app).type("100")
        app.buttons["지출 저장"].tap()
        XCTAssertTrue(row(app, "미정").waitForExistence(timeout: 10))
        app.swipeUp()
        pause(1)
        photograph("home_unknown")
        row(app, "미정").tap()
        check(app, shows: "어디에 쓰셨어요?")
        XCTAssertFalse(app.buttons["용도 저장"].isEnabled)
        type("약", in: app)
        photograph("purpose_ask")
        app.buttons["용도 저장"].tap()
        XCTAssertTrue(row(app, "약").waitForExistence(timeout: 10))
        XCTAssertFalse(row(app, "미정").exists)
    }

    /// 시트 바깥의 어두운 곳을 누른다.
    private func closeSheet(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        pause(1)
    }
}
