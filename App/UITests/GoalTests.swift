import XCTest

/// 목표를 만들고, 고치고, 지운다.
@MainActor
final class GoalTests: WalletTestCase {
    /// CurrencyTests가 가계부를 원으로 바꿔 둔 진짜 저장소를 쓴다. 껐다 켜도 남고, 지우면 원래대로 돌아온다.
    func test1Real() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-rates", "sample"]
        app.launch()
        XCTAssertTrue(app.buttons["직접 입력"].waitForExistence(timeout: 60))
        pause(2)
        let before = leftToday(app)

        openNewGoal(app)
        Keypad(app).type("20000")
        type("제주 여행", into: "이름", in: app)
        let less = number("하루 ([0-9,]+)원씩 덜 쓰면", in: app)
        XCTAssertGreaterThan(less, 0)
        app.buttons["목표 저장"].tap()
        check(app, shows: "20,000원까지 20,000원 남았어요")
        pause(1)
        goBack(app)
        XCTAssertEqual(leftToday(app), before - less)

        app.terminate()
        app.launch()
        check(app, row: "제주 여행", has: ["20,000원 중", "0원"])
        XCTAssertEqual(leftToday(app), before - less, "껐다 켰더니 달라졌다")

        app.tabBars.buttons["설정"].tap()
        check(app, row: "목표", has: ["제주 여행"])
        row(app, "목표").tap()
        check(app, shows: "20,000원까지 20,000원 남았어요")
        deleteGoal(app)
        check(app, row: "목표", has: ["없음"])
        app.tabBars.buttons["홈"].tap()
        check(app, row: "돈을 모으고 있나요?", has: ["목표 만들기"])
        XCTAssertEqual(leftToday(app), before, "지웠는데 원래대로 돌아오지 않았다")
    }

    /// 오늘 몫 3,000엔에서 900엔을 쓴 예시.
    func test2Make() {
        let app = launch("buy")
        record("11_goal") {
            check(app, shows: "2,100엔")
            openNewGoal(app)
            Keypad(app).type("60000")
            type("오사카 여행", into: "이름", in: app)
            check(app, shows: "하루 790엔씩 덜 쓰면 돼요")
            pause(1.5)
            photograph("goal_edit")
            app.buttons["목표 저장"].tap()
            check(app, shows: "60,000엔까지 60,000엔 남았어요")
            pause(3)
            goBack(app)
            check(app, shows: "1,310엔")
            check(app, shows: "오늘 몫 2,210엔에서 900엔 썼어요")
            pause(3)

            row(app, "오사카 여행").tap()
            pause(1.5)
            app.navigationBars.buttons["고치기"].tap()
            keypadIsReady(app)
            pause(1)
            for _ in 0..<2 { app.buttons["한 달 뒤로"].tap() }
            check(app, shows: "2027년 5월")
            check(app, shows: "하루 527엔씩 덜 쓰면 돼요")
            pause(2)
            app.buttons["목표 저장"].tap()
            check(app, shows: "2027년 5월까지")
            pause(2)
            goBack(app)
            check(app, shows: "1,573엔")
            pause(2)
        }
    }

    /// 이번 달 남은 생활비로 모을 수 없거나 이름이 없으면 저장할 수 없다.
    func test3Limits() {
        let app = launch("buy")
        openNewGoal(app)
        XCTAssertFalse(app.buttons["목표 저장"].isEnabled)
        let keys = Keypad(app)
        keys.type("300000")
        type("노트북", into: "이름", in: app)
        check(app, shows: "이번 달 남은 생활비보다 많아요")
        XCTAssertFalse(app.buttons["목표 저장"].isEnabled, "모을 수 없는데 저장할 수 있다")
        photograph("goal_too_much")
        app.buttons["한 달 뒤로"].tap()
        app.buttons["한 달 뒤로"].tap()
        check(app, shows: "씩 덜 쓰면 돼요")
        XCTAssertTrue(app.buttons["목표 저장"].isEnabled)
        for _ in 0..<5 { app.buttons["한 달 앞으로"].tap() }
        check(app, shows: "2026년 12월")
        XCTAssertFalse(app.buttons["한 달 앞으로"].isEnabled, "지난달을 고를 수 있다")
        app.buttons["닫기"].firstMatch.tap()
        check(app, row: "돈을 모으고 있나요?", has: ["목표 만들기"])

        openNewGoal(app)
        Keypad(app).type("60000")
        check(app, shows: "하루 790엔씩 덜 쓰면 돼요")
        XCTAssertFalse(app.buttons["목표 저장"].isEnabled, "이름이 없는데 저장할 수 있다")
    }

    /// docs/screens/next의 home_goal, goal 그림과 같은 상태.
    func test4Screens() {
        let app = launch("goal")
        check(app, shows: "938엔")
        check(app, shows: "오늘 몫 2,518엔에서 1,580엔 썼어요")
        check(app, row: "오사카 여행", has: ["60,000엔 중", "23,400엔"])
        photograph("home_goal")

        openBeforeBuy(app)
        Keypad(app).type("100")
        check(app, shows: "838엔")
        app.buttons["닫기"].firstMatch.tap()
        pause(1.5)

        row(app, "오사카 여행").tap()
        check(app, shows: "60,000엔까지 36,600엔 남았어요")
        check(app, shows: "39%")
        check(app, shows: "하루 482엔씩 덜 쓰면 돼요")
        check(app, shows: "9,150엔이에요")
        check(app, shows: "11,200엔")
        pause(1)
        photograph("goal")
        // 왼쪽 끝에서 밀어도 뒤로 간다.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .press(
                forDuration: 0.05,
                thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        XCTAssertTrue(app.buttons["직접 입력"].waitForExistence(timeout: 10), "밀어서 뒤로 갈 수 없다")
        pause(1.5)

        row(app, "오사카 여행").tap()
        pause(1.5)
        app.navigationBars.buttons["고치기"].tap()
        keypadIsReady(app)
        pause(1)
        photograph("goal_fix")
        app.buttons["닫기"].firstMatch.tap()
        pause(1.5)
        deleteGoal(app, photo: "goal_delete")
        check(app, shows: "1,420엔")
        check(app, row: "돈을 모으고 있나요?", has: ["목표 만들기"])
    }

    /// 큰 글자에서도 이름, 달, 결과를 다 볼 수 있는지.
    func test5LargeText() {
        let app = launch(
            "buy",
            ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        let line = row(app, "돈을 모으고 있나요?")
        if !line.isHittable || line.frame.maxY > app.tabBars.firstMatch.frame.minY {
            app.swipeUp(velocity: .slow)
            pause(1)
        }
        openNewGoal(app)
        Keypad(app).type("60000")
        type("오사카 여행", into: "이름", in: app)
        photograph("goal_edit_large")
    }

    // MARK: 도구

    private func openNewGoal(_ app: XCUIApplication) {
        row(app, "돈을 모으고 있나요?").tap()
        keypadIsReady(app)
        pause(1)
    }

    private func goBack(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["직접 입력"].waitForExistence(timeout: 10))
        pause(1.5)
    }

    /// 목표 화면에서 지운다. 지우면 그 전 화면으로 돌아간다.
    private func deleteGoal(_ app: XCUIApplication, photo: String? = nil) {
        pause(1)
        app.navigationBars.buttons["고치기"].tap()
        keypadIsReady(app)
        pause(1)
        app.buttons["삭제"].tap()
        let confirm = app.alerts.buttons["삭제"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        pause(1)
        if let photo { photograph(photo) }
        confirm.tap()
        pause(2.5)
    }

    private func leftToday(_ app: XCUIApplication) -> Int {
        number("오늘 쓸 수 있는 돈[^0-9]*([0-9,]+)원", in: app)
    }

    /// 화면에 보이는 글자에서 괄호 안의 금액을 읽는다. 없으면 -1.
    private func number(_ pattern: String, in app: XCUIApplication) -> Int {
        let found = app.descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@", "(?s).*\(pattern).*")
        ).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 10), "\(pattern)이 보이지 않는다")
        let label = found.label
        guard let regex = try? NSRegularExpression(pattern: pattern),
            let match = regex.firstMatch(
                in: label, range: NSRange(label.startIndex..., in: label)),
            let range = Range(match.range(at: 1), in: label)
        else { return -1 }
        return Int(label[range].filter { $0 != "," }) ?? -1
    }
}
