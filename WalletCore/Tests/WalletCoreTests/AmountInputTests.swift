import Testing

@testable import WalletCore

@Suite("숫자판으로 금액 넣기")
struct AmountInputTests {
    private func amount(_ keys: AmountInput.Key...) -> Int {
        var input = AmountInput()
        keys.forEach { input.press($0) }
        return input.amount
    }

    @Test("누른 순서대로 금액이 된다")
    func typing() {
        #expect(amount() == 0)
        #expect(amount(.digit(1), .digit(6), .doubleZero) == 1_600)
        #expect(amount(.digit(1), .digit(0), .digit(5)) == 105)
    }

    @Test("맨 앞의 0은 무시한다")
    func leadingZeros() {
        #expect(amount(.digit(0), .doubleZero) == 0)
        #expect(amount(.doubleZero, .digit(0), .digit(8)) == 8)
    }

    @Test("지우기는 끝자리를 하나씩 지우고, 0엔에서는 그대로다")
    func deleting() {
        #expect(amount(.digit(1), .digit(2), .digit(3), .delete) == 12)
        #expect(amount(.digit(1), .delete) == 0)
        #expect(amount(.delete) == 0)
    }

    @Test("7자리를 넘는 숫자는 무시한다")
    func maxDigits() {
        var input = AmountInput()
        for _ in 1...30 { input.press(.digit(9)) }
        #expect(input.amount == 9_999_999)
        input.press(.doubleZero)
        #expect(input.amount == 9_999_999)

        // 6자리에서 00을 누르면 0 하나만 넣지 않고 그대로 둔다.
        input.press(.delete)
        input.press(.doubleZero)
        #expect(input.amount == 999_999)
        input.press(.digit(0))
        #expect(input.amount == 9_999_990)
    }

    private func dollars(_ keys: AmountInput.Key...) -> AmountInput {
        var input = AmountInput(.dollar)
        keys.forEach { input.press($0) }
        return input
    }

    @Test("달러는 소수점 아래 두 자리까지 넣고, 가장 작은 단위로 센다")
    func decimals() {
        let price = dollars(.digit(1), .digit(2), .point, .digit(5), .digit(0))
        #expect(price.money == Money(1_250, .dollar))
        #expect(dollars(.digit(1), .digit(2)).amount == 1_200)
        #expect(dollars(.digit(1), .digit(2), .point).amount == 1_200)
        #expect(dollars(.digit(1), .digit(2), .point, .digit(5)).amount == 1_250)
        #expect(dollars(.point, .digit(0), .digit(5)).amount == 5)
        // 세 번째 자리와 두 번째 소수점은 무시한다.
        #expect(
            dollars(.digit(1), .point, .digit(2), .point, .digit(3), .digit(4)).amount == 123)
    }

    @Test("지우기는 소수점도 하나씩 지운다")
    func deletingDecimals() {
        var price = dollars(.digit(1), .digit(2), .point, .digit(5))
        price.press(.delete)
        #expect(price.fraction == "")
        price.press(.delete)
        #expect(price.fraction == nil)
        #expect(price.amount == 1_200)
        price.press(.delete)
        #expect(price.amount == 100)
    }

    @Test("엔과 원에는 소수점이 없다")
    func noDecimals() {
        #expect(amount(.digit(1), .digit(2), .point, .digit(5)) == 125)
    }

    @Test("통화를 바꿔도 넣은 숫자는 그대로고, 소수점이 없는 통화면 소수점 아래만 지운다")
    func changingCurrency() {
        var price = dollars(.digit(1), .digit(2), .point, .digit(5))
        price.change(to: .yuan)
        #expect(price.money == Money(1_250, .yuan))
        price.change(to: .won)
        #expect(price.money == Money(12, .won))
        price.change(to: .dollar)
        #expect(price.money == Money(1_200, .dollar))
    }

    @Test("이미 적은 금액에서 이어서 고친다")
    func editing() {
        for money in [
            Money(1_250, .dollar), Money(1_205, .yuan), Money(1_200, .dollar), Money(5, .dollar),
            Money(50_000, .won),
        ] {
            #expect(AmountInput(money).money == money)
        }
        var long = AmountInput(Money(81_900_000, .won))
        long.press(.digit(1))
        #expect(long.amount == 81_900_000)
        long.press(.delete)
        #expect(long.amount == 8_190_000)
    }

    @Test("더 길게 넣을 수 없을 때만 글쇠를 거절한다")
    func refusing() {
        let empty = AmountInput()
        #expect(!empty.refuses(.digit(0)))
        #expect(!empty.refuses(.doubleZero))
        #expect(!empty.refuses(.delete))

        var full = AmountInput(Money(999_999, .yen))
        #expect(!full.refuses(.digit(1)))
        #expect(full.refuses(.doubleZero))
        full.press(.digit(9))
        #expect(full.refuses(.digit(1)))
        #expect(!full.refuses(.delete))

        let price = dollars(.digit(1), .point, .digit(5), .digit(0))
        #expect(price.refuses(.digit(1)))
        #expect(price.refuses(.point))
    }
}
