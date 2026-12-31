import XCTest

/// 캐릭터를 고르고 바꾼다. 바꿔도 돈 계산은 그대로다.
@MainActor
final class CompanionTests: WalletTestCase {
    func test1Change() {
        let app = launch("dust")
        record("14_companion") {
            check(app, shows: "440엔")
            pause(1.5)
            app.buttons["캐릭터 바꾸기"].tap()
            check(app, shows: "누구랑 지낼까요?")
            check(app, shows: "월세는 안 냅니다")
            XCTAssertTrue(app.buttons["먼지"].isSelected)
            XCTAssertFalse(app.buttons["지금 고른 캐릭터예요"].isEnabled)
            pause(2)
            app.buttons["벌크"].tap()
            check(app, shows: "하체 빼고 다 해줄게")
            XCTAssertTrue(app.buttons["벌크로 바꾸기"].isEnabled)
            pause(2.5)
            app.buttons["질러"].tap()
            check(app, shows: "우리 쇼핑 갈까?")
            check(app, shows: "돈을 쓸수록 거대해져요")
            pause(2.5)
            app.buttons["질러로 바꾸기"].tap()
            XCTAssertTrue(app.buttons["캐릭터 바꾸기"].waitForExistence(timeout: 10))
            check(app, shows: "440엔")
            pause(3)
        }
        photograph("companion_home")

        // 설정에서도 바꿀 수 있고, 닫으면 그대로다.
        app.tabBars.buttons["설정"].tap()
        check(app, row: "캐릭터", has: ["질러"])
        photograph("companion_settings")
        row(app, "캐릭터").tap()
        check(app, shows: "우리 쇼핑 갈까?")
        app.buttons["벌크"].tap()
        pause(1)
        app.buttons["닫기"].firstMatch.tap()
        pause(1.5)
        check(app, row: "캐릭터", has: ["질러"])

        // 바꾼 캐릭터로도 "사기 전에 확인"의 숫자는 같다.
        app.tabBars.buttons["홈"].tap()
        openBeforeBuy(app)
        Keypad(app).type("100")
        check(app, shows: "340엔")
        photograph("companion_before_buy")
    }
}
