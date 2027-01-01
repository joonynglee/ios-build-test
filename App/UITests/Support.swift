import XCTest

/// 진짜 버튼을 누르고, 장면을 녹화하고, 사진을 남기는 도구. 녹화는 ci/capture.sh가 한다.
@MainActor
class WalletTestCase: XCTestCase {
    /// 예시로 켠다. 예시는 저장소를 쓰지 않는다.
    func launch(_ sample: String, _ more: [String] = []) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-sample", sample] + more
        app.launch()
        XCTAssertTrue(app.buttons["사기 전에 확인"].waitForExistence(timeout: 60))
        pause(2)
        return app
    }

    func openBeforeBuy(_ app: XCUIApplication) {
        app.buttons["사기 전에 확인"].tap()
        keypadIsReady(app)
        pause(1)
    }

    func openAddPayment(_ app: XCUIApplication) {
        app.buttons["직접 입력"].tap()
        XCTAssertTrue(app.buttons["지출 저장"].waitForExistence(timeout: 30))
        pause(1)
    }

    /// 금액 옆의 버튼을 눌러 통화를 고른다.
    func pickCurrency(_ name: String, in app: XCUIApplication, photo: String? = nil) {
        row(app, "통화 바꾸기").tap()
        let choice = row(app, name)
        XCTAssertTrue(choice.waitForExistence(timeout: 10), app.debugDescription)
        pause(1)
        if let photo { photograph(photo) }
        choice.tap()
        XCTAssertTrue(row(app, "통화 바꾸기, 지금은 \(name)").waitForExistence(timeout: 10))
        pause(1)
    }

    func keypadIsReady(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["지우기"].waitForExistence(timeout: 30))
    }

    /// 화면 어딘가에 이 글자가 보이는지.
    func check(
        _ app: XCUIApplication, shows text: String, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let found = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", text))
        XCTAssertTrue(
            found.firstMatch.waitForExistence(timeout: 8), "\"\(text)\"이 보이지 않는다", file: file,
            line: line)
    }

    /// 이 말로 시작하는 줄에 이 글자들이 다 있는지.
    func check(
        _ app: XCUIApplication, row start: String, has texts: [String],
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let parts = texts.map { NSPredicate(format: "label CONTAINS %@", $0) }
        let found = app.buttons.matching(
            NSCompoundPredicate(
                andPredicateWithSubpredicates: [
                    NSPredicate(format: "label BEGINSWITH %@", start)
                ] + parts))
        XCTAssertTrue(
            found.firstMatch.waitForExistence(timeout: 8),
            "\(start) 줄에 \(texts)가 없다: \(row(app, start).label)", file: file, line: line)
    }

    /// "이걸 사면" 아래의 금액.
    func check(_ app: XCUIApplication, price: String) {
        let shown = app.descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@", "(?s)이걸 사면.*[^0-9,]\(price)"))
        XCTAssertTrue(shown.firstMatch.waitForExistence(timeout: 5), "금액이 \(price)이 아니다")
    }

    /// 홈이나 내역에 있는 기록 한 줄.
    func row(_ app: XCUIApplication, _ start: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    /// 홈의 기록 한 줄을 누른다. 하단 메뉴에 가려져 있으면 홈을 올린 뒤에 누른다.
    func tapRow(_ app: XCUIApplication, _ start: String) {
        let found = row(app, start)
        XCTAssertTrue(found.waitForExistence(timeout: 10), "\(start) 줄이 없다")
        if found.frame.maxY > app.tabBars.firstMatch.frame.minY {
            app.swipeUp(velocity: .slow)
            pause(1)
        }
        found.tap()
    }

    /// 글자 칸에 적는다. 직접 입력에서는 전체 용도를 열어서 적고 돌아온다.
    func type(_ purpose: String, into label: String = "용도", in app: XCUIApplication) {
        let field = app.textFields[label]
        let more = app.buttons["용도 더 보기"]
        let opensAll = label == "용도" && more.exists && more.isHittable
        if opensAll { more.tap() }
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        // 가상 Mac이 느리면 누른 것이 먹히지 않아 글자가 하나도 안 들어간다. 그때만 한 번 더 한다.
        for again in [false, true] {
            if again { print("글자가 안 들어가서 칸을 다시 눌렀다: \(purpose)") }
            field.tap()
            pause(1)
            field.typeText(purpose)
            pause(1)
            if (field.value as? String)?.contains(purpose) == true { break }
        }
        field.typeText("\n")
        pause(1)
        XCTAssertEqual(field.value as? String, purpose)
        if opensAll {
            app.buttons["용도 저장"].firstMatch.tap()
            XCTAssertTrue(more.wait(for: \.isHittable, toEqual: true, timeout: 10))
            pause(1)
        }
    }

    /// 직접 입력에서 결제 방법을 고른다.
    func pickMethod(_ name: String, in app: XCUIApplication) {
        row(app, "결제 방법").tap()
        let choice = app.buttons[name].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 10), app.debugDescription)
        pause(1)
        choice.tap()
        checkMethod(name, in: app)
        pause(1)
    }

    func checkMethod(_ name: String, in app: XCUIApplication) {
        XCTAssertTrue(row(app, "결제 방법, 지금은 \(name)").waitForExistence(timeout: 10))
    }

    /// 사람처럼 홈 화면의 아이콘을 눌러 켠다.
    func openFromHomeScreen(_ app: XCUIApplication) {
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let icon = home.icons["지갑"].firstMatch
        if !icon.isHittable { home.swipeLeft() }
        pause(0.5)
        icon.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
    }

    /// 아이폰이 알림을 허용할지 물으면 허용한다. 이미 허용했으면 묻지 않는다.
    /// iOS 버전마다 묻는 창이 속한 곳이 달라서 버튼을 여러 곳에서 찾는다.
    @discardableResult
    func allowNotices(_ app: XCUIApplication) -> Bool {
        let places = [XCUIApplication(bundleIdentifier: "com.apple.springboard"), app]
        let allow = NSPredicate(format: "label IN %@", ["Allow", "허용"])
        for _ in 0..<8 {
            for place in places {
                let button = place.buttons.matching(allow).firstMatch
                if button.exists {
                    button.tap()
                    return true
                }
            }
            pause(1)
        }
        return false
    }

    func pause(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    // MARK: 녹화와 사진

    /// 시뮬레이터의 테스트는 Mac의 폴더에 바로 쓸 수 있다. 여기서 녹화 스크립트와 신호를 주고받는다.
    private let folder = URL(filePath: "/private/tmp/wallet-recording")

    func save(_ data: Data, _ name: String) {
        XCTAssertNoThrow(try data.write(to: folder.appending(path: name)))
    }

    func photograph(_ name: String) {
        save(XCUIScreen.main.screenshot().pngRepresentation, "\(name).png")
    }

    func record(_ name: String, _ scene: () -> Void) {
        save(Data(), "\(name).start")
        let isRecording = waitForSignal("\(name).recording")
        pause(1.5)
        scene()
        save(Data(), "\(name).stop")
        if isRecording { waitForSignal("\(name).saved") }
    }

    /// 녹화가 안 되는 것은 Mac 사정이지 앱 문제가 아니므로 테스트를 실패시키지 않고 적어만 둔다.
    @discardableResult
    private func waitForSignal(_ name: String) -> Bool {
        let path = folder.appending(path: name).path()
        // 가상 Mac이 느리면 녹화를 켜는 데 30초가 넘게 걸리기도 한다.
        for _ in 0..<900 where !FileManager.default.fileExists(atPath: path) { pause(0.1) }
        let came = FileManager.default.fileExists(atPath: path)
        if !came { print("녹화 신호가 오지 않았다: \(name)") }
        return came
    }
}

/// 누를 자리를 미리 찾아 둔다. 누를 때마다 찾으면 손가락보다 훨씬 느리다.
@MainActor
struct Spot {
    private let place: XCUICoordinate

    init(_ app: XCUIApplication, _ element: XCUIElement) {
        let frame = element.frame
        place = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX, dy: frame.midY))
    }

    func tap() { place.tap() }
}

@MainActor
struct Keypad {
    private let keys: [String: Spot]

    init(_ app: XCUIApplication) {
        // 숫자 하나하나 찾지 않고, "1"과 "지우기" 사이를 4줄 3칸으로 나눈다.
        let first = app.buttons["1"].firstMatch.frame
        let last = app.buttons["지우기"].firstMatch.frame
        let rows = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["00", "0", "지우기"]]
        var keys: [String: Spot] = [:]
        for (row, names) in rows.enumerated() {
            for (column, name) in names.enumerated() {
                keys[name] = Spot(
                    app,
                    x: first.midX + (last.midX - first.midX) * CGFloat(column) / 2,
                    y: first.midY + (last.midY - first.midY) * CGFloat(row) / 3)
            }
        }
        self.keys = keys
    }

    func type(_ digits: String) {
        // 달러와 위안의 "."은 "00" 자리에 있다.
        for digit in digits { keys[digit == "." ? "00" : String(digit)]!.tap() }
    }

    func delete(_ count: Int) {
        for _ in 0..<count { keys["지우기"]!.tap() }
    }
}

extension Spot {
    fileprivate init(_ app: XCUIApplication, x: CGFloat, y: CGFloat) {
        place = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }
}
