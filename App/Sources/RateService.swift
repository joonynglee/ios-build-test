import Foundation
import WalletCore

/// 환율을 받아온다. 앱이 인터넷에 연결하는 곳은 여기 하나다. 보내는 것은 통화와 날짜뿐이다(SPEC.md 10번).
enum RateService {
    /// 주소를 물어 받은 답을 그대로 돌려준다. 테스트에서는 지어낸 답으로 바꾼다.
    typealias Source = @Sendable (RateQuery) async throws -> String

    enum Failure: Error { case refused }

    static let frankfurter: Source = { query in
        var request = URLRequest(url: URL(string: query.address)!)
        // 넣지 않으면 iOS가 아이폰의 언어와 앱, 기기 정보를 붙인다.
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        request.setValue("app", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.refused }
        return String(decoding: data, as: UTF8.self)
    }

    /// 쿠키와 받은 답을 따로 남기지 않는다. 환율은 `WalletStore`가 저장한다.
    private static let session: URLSession = {
        let settings = URLSessionConfiguration.ephemeral
        settings.httpCookieStorage = nil
        settings.urlCache = nil
        settings.timeoutIntervalForRequest = 10
        return URLSession(configuration: settings)
    }()
}
