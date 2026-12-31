import XCTest

/// 정기 결제를 등록하고 지우고, 생활비 시작일을 바꾼다. 오늘은 12월 13일, 오늘 몫 3,000엔에서 900엔을 쓴 예시.
@MainActor
final class RecurringTests: WalletTestCase {
    /// 오늘 나가는 구독료를 등록하면 바로 적고, 빼고 정한 생활비는 그만큼 늘린다.
    func test1Add() {
        let app = launch("buy")
        record("12_recurring") {
            app.tabBars.buttons["설정"].tap()
            check(app, row: "정기 결제", has: ["없음"])
            row(app, "정기 결제").tap()
            app.buttons["정기 결제 추가"].tap()
            keypadIsReady(app)
            pause(1)
            XCTAssertFalse(app.buttons["정기 결제 저장"].isEnabled)
            Keypad(app).type("1490")
            XCTAssertFalse(app.buttons["정기 결제 저장"].isEnabled, "이름이 없는데 저장할 수 있다")
            type("영상 구독", into: "이름", in: app)
            check(app, shows: "오늘부터 적어요. 기록만 남기고")
            app.buttons["생활비에서"].tap()
            check(app, shows: "그날 쓴 돈에 들어가요")
            photograph("recurring_edit")
            app.buttons["정기 결제 저장"].tap()
            check(app, shows: "이 돈도 넣었나요?")
            pause(1.5)
            photograph("recurring_asks_budget")
            app.alerts.buttons["뺐어요, 1,490엔 늘리기"].tap()
            check(app, row: "영상 구독", has: ["매달 13일", "생활비에서", "1,490엔"])
            pause(2)
            goBack(app)
            check(app, row: "정기 결제", has: ["1개"])
            check(app, row: "한 달 생활비", has: ["91,490엔"])
            app.tabBars.buttons["홈"].tap()
            check(app, shows: "688엔")
            check(app, row: "영상 구독", has: ["정기 결제", "1,490엔"])
            pause(2)
        }

        // 지워도 지난 기록은 남는다.
        app.tabBars.buttons["설정"].tap()
        row(app, "정기 결제").tap()
        row(app, "영상 구독").tap()
        keypadIsReady(app)
        pause(1)
        app.buttons["삭제"].tap()
        check(app, shows: "지난 기록은 그대로 남아요")
        app.alerts.buttons["삭제"].tap()
        XCTAssertTrue(row(app, "영상 구독").waitForNonExistence(timeout: 10))
        goBack(app)
        app.tabBars.buttons["홈"].tap()
        check(app, row: "영상 구독", has: ["1,490엔"])
    }

    /// 생활비와 따로 내는 돈은 기록만 남기고 오늘 쓸 수 있는 돈은 그대로다.
    func test2OutsideBudget() {
        let app = launch("buy")
        app.tabBars.buttons["설정"].tap()
        row(app, "정기 결제").tap()
        app.buttons["정기 결제 추가"].tap()
        keypadIsReady(app)
        pause(1)
        Keypad(app).type("2980")
        type("휴대폰 요금", into: "이름", in: app)
        check(app, shows: "생활비와 캐릭터는 그대로예요")
        app.buttons["정기 결제 저장"].tap()
        check(app, row: "휴대폰 요금", has: ["생활비와 따로", "2,980엔"])
        goBack(app)
        check(app, row: "한 달 생활비", has: ["90,000엔"])
        app.tabBars.buttons["홈"].tap()
        check(app, shows: "2,100엔")
        check(app, row: "휴대폰 요금", has: ["생활비와 따로", "2,980엔"])
        photograph("recurring_outside")
    }

    /// 시작일을 바꿔도 오늘 쓸 수 있는 돈은 그대로고, 바로 되돌리면 처음으로 돌아간다.
    func test3StartDay() {
        let app = launch("buy")
        record("13_start_day") {
            app.tabBars.buttons["설정"].tap()
            check(app, row: "생활비 시작일", has: ["매달 1일"])
            pickStartDay("25일", in: app)
            check(app, shows: "12월 24일까지 쓰고, 12월 25일에 새로 시작해요")
            pause(1.5)
            photograph("start_day")
            app.buttons["25일로 바꾸기"].tap()
            check(app, row: "생활비 시작일", has: ["매달 25일"])
            check(app, row: "12월 24일까지 쓸 돈", has: ["69,000엔"])
            pause(2)
            app.tabBars.buttons["홈"].tap()
            check(app, shows: "2,100엔")
            check(app, shows: "12월 1일~12월 24일 생활비")
            check(app, shows: "오늘 포함 12일 남았어요")
            pause(2)
        }
        app.tabBars.buttons["설정"].tap()
        pickStartDay("1일", in: app)
        check(app, shows: "바꾸기 전으로 돌아가요")
        app.buttons["1일로 바꾸기"].tap()
        check(app, row: "생활비 시작일", has: ["매달 1일"])
        XCTAssertFalse(row(app, "12월 24일까지 쓸 돈").exists)
        app.tabBars.buttons["홈"].tap()
        check(app, shows: "12월 생활비")
        check(app, shows: "2,100엔")
    }

    private func pickStartDay(_ day: String, in app: XCUIApplication) {
        row(app, "생활비 시작일").tap()
        let choice = app.buttons[day].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        pause(1)
        choice.tap()
    }

    private func goBack(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(row(app, "생활비 시작일").waitForExistence(timeout: 10))
        pause(1)
    }
}
