import XCTest

/// 생활비를 정하고, 결제를 적고, 껐다 켜도 남아 있는지 진짜 버튼을 눌러 본다.
@MainActor
final class EntryTests: WalletTestCase {
    /// 예시 없이 처음 켠 앱으로, 사용자가 하는 순서 그대로. 진짜 저장소를 쓴다.
    func test1FirstUse() {
        let app = XCUIApplication()
        app.launch()
        // 처음에는 캐릭터부터 고른다. 고르기 전에는 닫을 수 없다.
        XCTAssertTrue(app.buttons["벌크로 시작하기"].waitForExistence(timeout: 60))
        XCTAssertFalse(app.buttons["닫기"].exists)
        pause(2)
        photograph("first_pick")
        app.buttons["먼지"].tap()
        pause(1)
        app.buttons["먼지로 시작하기"].tap()
        let setBudget = app.buttons["생활비 정하기"]
        XCTAssertTrue(setBudget.waitForExistence(timeout: 30))
        pause(1)
        // 홈에 예시 숫자가 하나도 없어야 한다.
        let money = app.descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@", "(?s).*[0-9]엔.*"))
        XCTAssertEqual(money.count, 0, "처음 켰는데 금액이 보인다")
        photograph("first_launch")
        app.tabBars.buttons["내역"].tap()
        app.buttons["목록"].tap()
        check(app, shows: "기록이 아직 없어요")
        photograph("history_empty")
        XCTAssertFalse(app.buttons["이전 달"].isEnabled)
        app.tabBars.buttons["홈"].tap()

        // 오늘 몫이 3,000엔이 되게 넣는다. 달 중간이면 말일까지 쓸 돈을 한 번 더 묻는다.
        let calendar = Calendar(identifier: .gregorian)
        let day = calendar.component(.day, from: Date())
        let daysInMonth = calendar.range(of: .day, in: .month, for: Date())!.count
        let asksTwice = day > 1
        let share = 3_000

        record("0_first_use") {
            setBudget.tap()
            keypadIsReady(app)
            pause(1.5)
            let keys = Keypad(app)
            if asksTwice {
                keys.type("90000")
                pause(1)
                photograph("budget_month")
                app.buttons["다음"].tap()
                check(app, shows: "말일까지 쓸 돈")
                pause(2)
                keys.type(String(share * (daysInMonth - day + 1)))
            } else {
                keys.type(String(share * daysInMonth))
            }
            pause(1)
            photograph("budget_first_month")
            app.buttons["생활비 저장"].tap()
            XCTAssertTrue(app.tabBars.buttons["홈"].waitForExistence(timeout: 10))
            pause(2)
            photograph("settings_real")

            app.tabBars.buttons["홈"].tap()
            check(app, shows: "3,000엔")
            pause(2.5)

            app.buttons["직접 입력"].tap()
            XCTAssertTrue(app.buttons["지출 저장"].waitForExistence(timeout: 10))
            pause(1)
            Keypad(app).type("1600")
            type("커피", in: app)
            pickMethod("현금", in: app)
            pause(1.5)
            app.buttons["지출 저장"].tap()
            // 3,000엔 중 1,400엔이 남아 1단계에서 3단계가 된다.
            check(app, shows: "1,400엔")
            pause(4)
            app.swipeUp()
            check(app, shows: "커피")
            pause(2)

            XCUIDevice.shared.press(.home)
            pause(1.5)
            app.terminate()
            XCTAssertEqual(app.state, .notRunning)
            pause(1.5)
            openFromHomeScreen(app)
            check(app, shows: "1,400엔")
            pause(3)
            app.swipeUp()
            check(app, shows: "커피")
            pause(2.5)
            app.tabBars.buttons["설정"].tap()
            // 고른 캐릭터도 껐다 켜면 남아 있다.
            check(app, row: "캐릭터", has: ["먼지"])
            check(app, shows: asksTwice ? "90,000엔" : (share * daysInMonth).formatted() + "엔")
            pause(2)
        }
    }

    /// 앞의 테스트가 진짜 저장소에 남긴 커피 1,600엔을 고치고, 지우고, 다시 켜 본다.
    func test1RealEditAndDelete() {
        let app = XCUIApplication()
        app.launch()
        check(app, shows: "1,400엔")
        // 숫자판과 저장 버튼의 자리를 미리 찾아 둔다. 고치는 화면도 자리가 같다.
        openAddPayment(app)
        let keys = Keypad(app)
        let save = Spot(app, app.buttons["지출 저장"])
        app.buttons["닫기"].firstMatch.tap()
        pause(2)

        record("8_edit_delete") {
            tapRow(app, "커피")
            check(app, shows: "용도 고치기")
            pause(2)
            photograph("purpose_real")
            app.buttons["기록 고치기"].tap()
            XCTAssertTrue(app.buttons["기록 저장"].waitForExistence(timeout: 10))
            pause(1.5)
            keys.delete(4)
            keys.type("600")
            pause(1.5)
            save.tap()
            check(app, shows: "2,400엔")
            pause(4)

            tapRow(app, "커피")
            app.buttons["기록 고치기"].tap()
            XCTAssertTrue(app.buttons["삭제"].waitForExistence(timeout: 10))
            pause(1)
            // 묻지 않고 지우고, 아래에서 되돌릴 수 있다.
            app.buttons["삭제"].tap()
            let undo = app.buttons["되돌리기"].firstMatch
            XCTAssertTrue(undo.waitForExistence(timeout: 5))
            photograph("delete_undo")
            undo.tap()
            check(app, shows: "2,400엔")
            XCTAssertTrue(undo.waitForNonExistence(timeout: 5))
            pause(1)
            tapRow(app, "커피")
            app.buttons["기록 고치기"].tap()
            XCTAssertTrue(app.buttons["삭제"].waitForExistence(timeout: 10))
            pause(1)
            app.buttons["삭제"].tap()
            check(app, shows: "3,000엔")
            pause(8)
            XCTAssertFalse(undo.exists, "되돌리기가 저절로 사라지지 않았다")
            XCTAssertFalse(row(app, "커피").exists)

            XCUIDevice.shared.press(.home)
            pause(1)
            app.terminate()
            openFromHomeScreen(app)
            check(app, shows: "3,000엔")
            pause(3)
            XCTAssertFalse(row(app, "커피").exists, "지운 기록이 되살아났다")
        }
    }

    /// 통화를 넣기 전에 저장한 기록과 생활비가 엔으로 그대로 보이고, 고칠 수도 있다.
    func test1RealOldRecord() {
        let old = XCUIApplication()
        old.launchArguments = ["-addOldRecord", "YES"]
        old.launch()
        check(old, shows: "1,800엔")
        old.terminate()

        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        check(app, shows: "1,800엔")
        tapRow(app, "옛 기록")
        app.buttons["기록 고치기"].tap()
        XCTAssertTrue(app.buttons["기록 저장"].waitForExistence(timeout: 10))
        pause(1)
        let keys = Keypad(app)
        keys.delete(4)
        keys.type("600")
        app.buttons["기록 저장"].tap()
        check(app, shows: "2,400엔")
        pause(1)
        app.terminate()
        app.launch()
        check(app, shows: "2,400엔")
        XCTAssertTrue(row(app, "옛 기록").exists)
    }

    /// docs/screens의 add, add_date 그림과 같은 상태를 진짜로 눌러서 만든다.
    func test2PastDate() {
        let app = launch("dust")
        openAddPayment(app)
        XCTAssertFalse(app.buttons["지출 저장"].isEnabled, "0엔인데 저장할 수 있다")
        Keypad(app).type("1200")
        type("마트", in: app)
        pickMethod("현금", in: app)
        check(app, shows: "오늘 쓴 돈")
        pause(1)
        photograph("add")

        app.buttons["날짜 오늘"].tap()
        pause(1.5)
        photograph("add_date")
        let eleventh = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS '11일' OR label CONTAINS 'December 11'"))
        XCTAssertTrue(eleventh.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        eleventh.firstMatch.tap()
        check(app, shows: "12월 11일에 쓴 돈")
        pause(1)
        photograph("add_past")

        app.buttons["시각 14:20"].tap()
        pause(1.5)
        photograph("add_time")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        pause(1)

        app.buttons["지출 저장"].tap()
        // 홈에 안 보이는 날짜라 어디에 적었는지 알려준다.
        check(app, shows: "12월 11일에 적었어요")
        photograph("home_notice")
        // 11일에 1,200엔을 더 썼으므로 오늘 몫이 3,000엔에서 2,936엔으로 줄어든다.
        check(app, shows: "376엔")
        pause(1)
        photograph("home_after_past")
    }

    /// 5분 안에 같은 금액을 또 적으면 먼저 묻는다.
    func test3Duplicate() {
        let app = launch("dust")
        addPayment("150", in: app)
        check(app, shows: "290엔")

        addPayment("150", in: app)
        check(app, shows: "중복인가요?")
        photograph("add_duplicate")
        app.buttons["중복이에요"].firstMatch.tap()
        XCTAssertTrue(app.buttons["직접 입력"].waitForExistence(timeout: 10))
        pause(1)
        check(app, shows: "290엔")

        addPayment("150", in: app)
        check(app, shows: "중복인가요?")
        app.buttons["따로 산 거예요"].firstMatch.tap()
        check(app, shows: "140엔")
    }

    /// 설정에서 생활비를 바꾸면 홈이 바로 바뀐다.
    func test4ChangeBudget() {
        let app = launch("dust")
        app.tabBars.buttons["설정"].tap()
        check(app, shows: "90,000엔")
        // 아직 안 되는 기능은 보이지 않아야 한다. 스위치는 빠진 결제 확인 알림 하나다.
        // 아이폰은 스위치 하나를 줄과 단추 두 개로 센다. 단추에는 이름이 없다.
        let names = app.switches.allElementsBoundByIndex.map(\.label).filter { !$0.isEmpty }
        XCTAssertTrue(names.allSatisfy { $0.hasPrefix("빠진 결제 확인 알림") }, "\(names)")
        app.buttons.matching(NSPredicate(format: "label CONTAINS '한 달 생활비'")).firstMatch.tap()
        keypadIsReady(app)
        pause(1)
        Keypad(app).type("120000")
        app.buttons["생활비 저장"].tap()
        check(app, shows: "120,000엔")
        pause(1)
        app.tabBars.buttons["홈"].tap()
        // (120,000 - 33,000) ÷ 19 = 4,578엔에서 2,560엔을 썼다.
        check(app, shows: "2,018엔")
    }

    /// "사기 전에 확인"의 "생활비 정하기"도 같은 곳으로 간다.
    func test5BudgetFromBeforeBuy() {
        let app = launch("nobudget")
        openBeforeBuy(app)
        app.buttons["생활비 정하기"].firstMatch.tap()
        check(app, shows: "한 달에 쓸 돈")
        app.buttons["닫기"].firstMatch.tap()
        XCTAssertTrue(app.tabBars.buttons["설정"].waitForExistence(timeout: 10))
        check(app, shows: "아직 안 정했어요")
    }

    // MARK: 도구

    private func addPayment(_ price: String, in app: XCUIApplication) {
        openAddPayment(app)
        Keypad(app).type(price)
        app.buttons["지출 저장"].tap()
    }
}
