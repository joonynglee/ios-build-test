import Foundation
import Observation
import UserNotifications

/// 앱이 띄우는 알림과, 그 알림에 한 답장. 알림에는 금액과 가게 이름을 적지 않는다.
@MainActor @Observable
final class Notices: NSObject {
    static let shared = Notices()

    /// 답장 칸이 있는 알림의 종류. 이름은 저장되므로 바꾸지 않는다.
    enum Reply: String, CaseIterable {
        /// "어디에 쓰셨어요?" 답은 용도다.
        case purpose
        /// "방금 결제했어요?" 답은 금액과 용도다.
        case payment

        var placeholder: String {
            switch self {
            case .purpose: "카페, 점심, 마트"
            case .payment: "968 점심"
            }
        }
    }

    /// 매주 알림을 눌러 앱을 열었는지. 화면을 연 뒤에 다시 `false`로 바꾼다.
    var wasReminderTapped = false

    /// 앱을 켜자마자 부른다. 늦으면 알림을 눌러 켠 것을 놓친다.
    func start() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories(
            Set(
                Reply.allCases.map {
                    UNNotificationCategory(
                        identifier: $0.rawValue,
                        actions: [
                            UNTextInputNotificationAction(
                                identifier: $0.rawValue, title: "답장", options: [],
                                textInputButtonTitle: "보내기", textInputPlaceholder: $0.placeholder)
                        ], intentIdentifiers: [])
                }))
    }

    nonisolated static func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [
            .alert, .sound,
        ])) ?? false
    }

    /// 바로 띄운다. 같은 이름의 알림이 있으면 쌓지 않고 바꾼다. 알림이 꺼져 있으면 아무 일도 없다.
    nonisolated static func post(
        _ id: String, title: String, body: String = "", reply: Reply? = nil,
        info: [String: String] = [:]
    ) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = info
        if let reply { content.categoryIdentifier = reply.rawValue }
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }
}

/// 알림을 다 처리했다고 iPhone에 알리는 함수. 다른 곳에서 부르지 않고 한 번만 넘긴다.
private struct Finish: @unchecked Sendable { let call: () -> Void }

extension Notices: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let finish = Finish(call: completionHandler)
        let request = response.notification.request
        let isTap = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        let id = request.identifier
        let info = request.content.userInfo as? [String: String] ?? [:]
        let text = (response as? UNTextInputNotificationResponse)?.userText
        let kind = Reply(rawValue: response.actionIdentifier)
        Task { @MainActor in
            if let text, let kind {
                await PayPayEvents.replied(text, to: kind, info: info)
            } else if isTap, id == Reminder.id {
                self.wasReminderTapped = true
            }
            finish.call()
        }
    }

    /// 앱을 보고 있을 때도 배너를 띄운다.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) ->
            Void
    ) {
        completionHandler([.banner, .sound])
    }
}
