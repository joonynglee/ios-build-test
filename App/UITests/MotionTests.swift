import XCTest

/// 진짜 버튼을 눌러 캐릭터의 움직임을 보여준다. 장면마다 ci/capture.sh가 화면을 녹화한다.
@MainActor
final class MotionTests: WalletTestCase {
    // MARK: 사용자가 보는 장면

    func test1Dust() {
        let app = launch("dust")
        openBeforeBuy(app)
        let keys = Keypad(app)
        record("1_dust") {
            keys.type("1600")
            check(app, price: "1,600엔")
            pause(5)
            keys.delete(4)
            check(app, price: "0엔")
            pause(4)
        }
    }

    func test2Bulk() {
        let app = launch("buy")
        openBeforeBuy(app)
        let keys = Keypad(app)
        record("2_bulk") {
            keys.type("1600")
            check(app, price: "1,600엔")
            pause(4)
            keys.delete(4)
            check(app, price: "0엔")
            pause(4)
        }
    }

    func test3BulkToStage5() { spendAll("bulkstart", record: "3_bulk_stage5") }

    func test4GodToStage5() { spendAll("godstart", record: "4_god_stage5") }

    // MARK: 확인용

    /// 닫으면 홈에서 원래 단계로 돌아가는 동작이 나온다.
    func test5Close() {
        let app = launch("dust")
        let open = Spot(app, app.buttons["사기 전에 확인"])
        record("5_close") {
            open.tap()
            keypadIsReady(app)
            Keypad(app).type("1600")
            pause(3)
            app.buttons["닫기"].firstMatch.tap()
            pause(4)
            XCTAssertTrue(app.buttons["사기 전에 확인"].isHittable)
        }
    }

    /// 큰 글자에서는 장면이 올라가서 벽 표지판을 덮어 둔다. 4→5단계에서 떨어질 때를 본다.
    func test6LargeText() {
        let app = launch(
            "buy",
            [
                "-UIPreferredContentSizeCategoryName",
                "UICTContentSizeCategoryAccessibilityL",
            ])
        openBeforeBuy(app)
        let keys = Keypad(app)
        record("6_large_text") {
            keys.type("1600")
            pause(3)
            keys.type("0")
            pause(4)
            keys.delete(1)
            pause(3)
        }
    }

    /// 앱을 끄기 전에 1단계를 봤으면, 새로 켰을 때 거기서 지금 단계(4단계)로 움직인다.
    func test8Launch() {
        record("8_launch") {
            let app = launch("dust", ["-shown", "1"])
            pause(4)
            check(app, shows: "440엔")
        }
    }

    /// "동작 줄이기"를 켠 채로 따로 돌린다.
    func test7ReduceMotion() {
        let app = launch("buy")
        openBeforeBuy(app)
        let keys = Keypad(app)
        record("7_reduce_motion") {
            pause(3)
            keys.type("1600")
            pause(3)
            keys.delete(4)
            pause(3)
        }
    }

    // MARK: 부드러운 화면

    /// 숫자를 천천히 누르고 지운다. 카드 색이 금액을 따라 옮겨 갔다가 그대로 돌아오는지 본다.
    func test9Tone() {
        let app = launch("buy")
        openBeforeBuy(app)
        let keys = Keypad(app)
        record("9_tone") {
            for key in ["9", "0", "0"] {
                keys.type(key)
                pause(1)
            }
            check(app, price: "900엔")
            keys.delete(3)
            pause(1.2)
            for key in ["1", "6", "0", "0", "0"] {
                keys.type(key)
                pause(1)
            }
            check(app, price: "16,000엔")
            for _ in 1...5 {
                keys.delete(1)
                pause(1)
            }
            check(app, price: "0엔")
        }
    }

    /// 내역에서 보는 방법과 달을 바꾸고, 아래로 내려 카드를 줄인다.
    func test9History() {
        let app = launch("report")
        app.tabBars.buttons["내역"].tap()
        pause(2)
        record("9_pages") {
            for mode in ["목록", "분석", "달력"] {
                app.buttons[mode].firstMatch.tap()
                pause(1.2)
            }
            app.buttons["이전 달"].firstMatch.tap()
            pause(1.5)
            app.buttons["다음 달"].firstMatch.tap()
            pause(1.5)
            app.buttons["목록"].firstMatch.tap()
            pause(1)
            app.swipeUp(velocity: .slow)
            pause(1)
            app.swipeDown(velocity: .slow)
            pause(1)
        }
    }

    /// 직접 입력에서 용도를 고르고 금액을 넣으면 저장 버튼이 켜진다.
    func test9Entry() {
        let app = launch("report")
        openAddPayment(app)
        let keys = Keypad(app)
        record("9_entry") {
            keys.type("1")
            pause(0.8)
            keys.type("200")
            pause(1)
            for purpose in ["카페", "간식"] where app.buttons[purpose].firstMatch.exists {
                app.buttons[purpose].firstMatch.tap()
                pause(1)
            }
            // 더 길게 넣을 수 없으면 금액이 흔들리고 까닭을 말한다.
            keys.type("0009")
            pause(1.5)
            check(app, shows: "1,200,000")
            keys.delete(7)
            pause(1)
        }
    }

    /// 홈에서 결제를 네 번 입력해 1단계부터 5단계까지 간다.
    private func spendAll(_ sample: String, record name: String) {
        let app = launch(sample)
        let open = Spot(app, app.buttons["직접 입력"])
        openAddPayment(app)
        let keys = Keypad(app)
        let save = Spot(app, app.buttons["지출 저장"])
        app.buttons["닫기"].firstMatch.tap()
        pause(1.5)
        record(name) {
            for price in ["900", "680", "980", "620"] {
                open.tap()
                pause(1.2)
                keys.type(price)
                save.tap()
                pause(4)
            }
            // 5단계의 배경이 움직이지 않는지 점 단위로 비교할 사진.
            for index in 1...8 {
                photograph("\(name)_still\(index)")
                pause(0.35)
            }
        }
        check(app, shows: "180엔 초과")
    }
}
