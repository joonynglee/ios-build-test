import Foundation
import WalletCore

extension Currency {
    var name: String {
        switch self {
        case .yen: "엔"
        case .won: "원"
        case .dollar: "달러"
        case .yuan: "위안"
        }
    }

    var country: String {
        switch self {
        case .yen: "일본"
        case .won: "한국"
        case .dollar: "미국"
        case .yuan: "중국"
        }
    }

    /// 단위 뒤에 붙는 말. "엔을, 원을, 위안을"이지만 "달러를"이다.
    func particle(_ usual: String, _ afterDollar: String) -> String {
        self == .dollar ? afterDollar : usual
    }

    /// "엔으로", "달러로"
    var toward: String { name + particle("으로", "로") }
}

extension Money {
    /// "1,420엔", "12.50달러". 소수점 아래가 0이면 "12달러".
    var text: String {
        let number = abs(whole).grouped + (fraction.map { "." + $0 } ?? "")
        return (amount < 0 ? "-" : "") + number + currency.name
    }
}

extension AmountInput {
    /// 누른 그대로. 소수점만 눌렀으면 "12.달러".
    var text: String { whole.grouped + (fraction.map { "." + $0 } ?? "") + currency.name }
}

extension Int {
    /// 그 통화의 가장 작은 단위로 센 금액. "1,420엔", "12.50달러".
    func text(_ currency: Currency) -> String { Money(self, currency).text }

    /// 달력의 좁은 칸에 쓰는, 단위 없는 금액. 7자리부터는 "123만". 달러와 위안은 1,000부터 소수점을 뺀다.
    func shortText(_ currency: Currency) -> String {
        let money = Money(self, currency)
        if abs(money.whole) >= 1_000_000 { return (money.whole / 10_000).grouped + "만" }
        if abs(money.whole) >= 1_000 { return money.whole.grouped }
        return String(money.text.dropLast(currency.name.count))
    }

    fileprivate var grouped: String {
        formatted(.number.locale(Locale(identifier: "ko_KR")))
    }
}

extension WalletCore.Transaction {
    /// "10:40"
    var timeText: String { String(format: "%02d:%02d", hour, minute) }
}

extension WalletCore.Transaction.Method {
    var title: String {
        switch self {
        case .payPay: "PayPay"
        case .cash: "현금"
        case .other: "기타"
        }
    }

    /// 이 통화로 적을 때 고를 수 있는 방법. PayPay는 엔일 때만 있다.
    static func choices(for currency: Currency) -> [Self] {
        allCases.filter { $0 != .payPay || currency == .yen }
    }
}

extension Day {
    /// "오늘", "12월 11일". 해가 다르면 "2025년 12월 11일".
    func text(today: Day) -> String {
        self == today ? "오늘" : dateText(today: today)
    }

    /// 오늘이어도 "12월 11일". 해가 다르면 "2025년 12월 11일".
    func dateText(today: Day) -> String {
        let date = "\(month)월 \(day)일"
        return year == today.year ? date : "\(year)년 \(date)"
    }

    /// "12월". 해가 다르면 "2025년 12월".
    func monthText(today: Day) -> String {
        year == today.year ? "\(month)월" : yearMonthText
    }

    /// "2027년 3월"
    var yearMonthText: String { "\(year)년 \(month)월" }

    /// "토요일"
    var weekdayText: String { Day.weekdays[weekday] + "요일" }

    static let weekdays = ["일", "월", "화", "수", "목", "금", "토"]
}

extension Cycle {
    /// "12월". 1일에 시작하지 않으면 "12월 25일~1월 24일".
    func text(today: Day) -> String {
        if isCalendarMonth { return start.monthText(today: today) }
        return "\(start.dateText(today: today))~\(end.month)월 \(end.day)일"
    }

    /// 지금 쓰는 기간을 부르는 말.
    var nowText: String { isCalendarMonth ? "이번 달" : "이번 기간" }

    /// "12월 말", "12월 24일". 뒤에 "까지"를 붙여 쓴다.
    var endText: String { end == end.lastOfMonth ? "\(end.month)월 말" : "\(end.month)월 \(end.day)일" }
}

extension MonthAnalysis.Kept {
    /// "12일 중 8일은 하루 몫을 지켰어요"
    var text: String { "\(total)일 중 \(days)일은 하루 몫을 지켰어요" }

    /// 카드 모서리에 쓰는 짧은 말.
    var shortText: String { "\(total)일 중 \(days)일 지킴" }
}

/// 매달 며칠인지. "10일", "말일".
func monthlyDayText(_ day: Int) -> String { day == CycleStart.lastDay ? "말일" : "\(day)일" }

extension String {
    /// 숫자와 바로 뒤의 한글 사이에, 줄을 나누지 못하게 하는 보이지 않는 글자(U+2060)를 넣는다.
    var keepingAmountsWhole: String {
        replacingOccurrences(
            of: "(?<=[0-9])(?=[가-힣])", with: "\u{2060}", options: .regularExpression)
    }

    /// "간식으로", "카페로", "술로". 한글로 끝나지 않으면 "로"를 붙인다.
    var withDirectionParticle: String {
        guard let last = unicodeScalars.last?.value, (0xac00...0xd7a3).contains(last) else {
            return self + "로"
        }
        // 받침이 없거나 ㄹ이면 "로".
        return self + ([0, 8].contains((last - 0xac00) % 28) ? "로" : "으로")
    }

    /// "책이", "장보기가". 한글로 끝나지 않으면 "가"를 붙인다.
    var withSubjectParticle: String {
        guard let last = unicodeScalars.last?.value, (0xac00...0xd7a3).contains(last) else {
            return self + "가"
        }
        return self + ((last - 0xac00) % 28 == 0 ? "가" : "이")
    }
}
