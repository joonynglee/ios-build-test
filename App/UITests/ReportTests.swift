import XCTest

/// 내역의 "분석". 숫자는 docs/screens/next의 분석 그림과 같다.
@MainActor
final class ReportTests: WalletTestCase {
    func test1Report() {
        let app = launch("report")
        record("13_report") {
            app.tabBars.buttons["내역"].tap()
            app.buttons["분석"].tap()
            check(app, shows: "11월 이맘때보다 3,760엔 덜 썼어요")
            check(app, shows: "12월 13일까지 34,580엔, 11월 13일까지 38,340엔")
            // 이번 달은 아직 끝나지 않아 하루 몫을 지킨 날을 말하지 않는다.
            XCTAssertFalse(app.buttons["금액 빼고 공유"].exists)
            pause(2)
            app.swipeUp()
            check(app, shows: "나머지 4가지")
            check(app, shows: "장보기가 11월 이맘때보다 3,650엔 늘었어요")
            check(app, shows: "골목 커피에 4번 갔어요")
            pause(2)
            app.swipeDown()
            pause(1)

            app.buttons["이전 달"].tap()
            check(app, shows: "10월보다 1,000엔 덜 썼어요")
            check(app, shows: "11월 77,800엔, 10월 78,800엔")
            pause(1.5)
            app.swipeUp()
            check(app, shows: "책이 10월보다 1,760엔 늘었어요")
            pause(1)
            app.swipeUp()
            check(app, shows: "30일 중 22일은 하루 몫을 지켰어요")
            check(app, shows: "11월의 벌크는 이런 모습이에요")
            pause(3)
            app.buttons["금액 빼고 공유"].tap()
            pause(4)
        }
        photograph("report_share")
        let sheet = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier CONTAINS 'Activity'"))
        XCTAssertTrue(sheet.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
    }

    /// 기록이 없으면 분석에서 바로 적을 수 있고, 적으면 분석이 나온다.
    func test2Empty() {
        let app = launch("empty")
        app.tabBars.buttons["내역"].tap()
        app.buttons["분석"].tap()
        check(app, shows: "12월 기록이 아직 없어요")
        XCTAssertFalse(app.buttons["이전 달"].isEnabled)
        app.buttons["직접 입력"].firstMatch.tap()
        keypadIsReady(app)
        pause(1)
        Keypad(app).type("1200")
        app.buttons["지출 저장"].tap()
        check(app, shows: "어디에 썼나")
        check(app, shows: "미정")
        XCTAssertFalse(app.staticTexts["눈에 띄는 점"].exists)
        photograph("report_first")
    }
}
