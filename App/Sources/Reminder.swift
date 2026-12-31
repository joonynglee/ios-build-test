import Foundation
import Observation
import UserNotifications

/// 일주일에 한 번 "빠진 결제 찾기"를 권하는 알림(SPEC.md 2번). 아이폰 안에서만 예약하고 금액은 적지 않는다.
@MainActor @Observable
final class Reminder {
    nonisolated static let id = "weekly-missing-payments"
    private static let onKey = "reminderOn"
    private static let askedKey = "reminderAsked"

    /// 설정에 보여줄 상태. 아이폰 설정에서 알림을 껐으면 꺼진 것으로 본다.
    private(set) var isOn = false

    /// 알려드릴지 이미 물어봤는지. 한 번만 묻는다.
    var wasAsked: Bool { UserDefaults.standard.bool(forKey: Self.askedKey) }

    /// 아이폰 설정에서 바꾸고 돌아왔을 수 있다.
    func refresh() async {
        isOn = UserDefaults.standard.bool(forKey: Self.onKey) ? await Self.isAllowed() : false
    }

    func markAsked() { UserDefaults.standard.set(true, forKey: Self.askedKey) }

    /// - Returns: 아이폰이 알림을 막아서 켜지 못했으면 `false`.
    func turnOn() async -> Bool {
        markAsked()
        guard await Self.schedule() else {
            isOn = false
            return false
        }
        UserDefaults.standard.set(true, forKey: Self.onKey)
        isOn = true
        return true
    }

    func turnOff() {
        markAsked()
        UserDefaults.standard.set(false, forKey: Self.onKey)
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [Self.id])
        isOn = false
    }

    private nonisolated static func isAllowed() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus == .authorized
    }

    /// 매주 일요일 저녁 8시. 같은 이름으로 다시 예약하면 쌓이지 않고 바뀐다.
    private nonisolated static func schedule() async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard await Notices.ask() else { return false }
        let content = UNMutableNotificationContent()
        content.title = "빠진 결제가 없는지 볼까요?"
        content.body = "PayPay 리포트의 금액 하나만 넣으면 돼요"
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: DateComponents(hour: 20, weekday: 1), repeats: true)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }
}
