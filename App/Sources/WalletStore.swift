import Foundation
import SwiftData
import WalletCore

/// 아이폰 안의 저장소. 앱, 위젯, 단축어가 같은 파일을 보도록 App Group 폴더에 둔다.
///
/// 기록은 한 건씩, 내용은 WalletCore가 읽고 쓰는 JSON 그대로 저장한다. 밖으로 보내지 않는다.
@MainActor
final class WalletStore {
    enum Failure: Error { case noSharedFolder, missingEntry }

    /// 임시. 유료 가입 뒤에 번들 이름과 함께 정한다. project.yml의 값과 같아야 한다.
    static let appGroup = "group.app.wallet"

    private let container: ModelContainer
    private let context: ModelContext
    private let ratesFile: URL
    private let companionFile: URL
    private let shownFile: URL

    init() throws {
        guard
            let folder = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: Self.appGroup)
        else { throw Failure.noSharedFolder }
        ratesFile = folder.appending(path: "rates.json")
        companionFile = folder.appending(path: "companion.txt")
        shownFile = folder.appending(path: "shown.json")
        let schema = Schema([StoredEntry.self, StoredPlan.self])
        let configuration = ModelConfiguration(
            schema: schema, url: folder.appending(path: "wallet.store"), cloudKitDatabase: .none)
        container = try ModelContainer(for: schema, configurations: configuration)
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    // MARK: 읽기

    /// 한 건이라도 읽을 수 없으면 실패한다. 일부만 보여주면 돈 계산이 조용히 틀린다.
    /// - Parameter currency: 가계부 통화. 생활비와 함께 저장해 둔다.
    func ledger(currency: Currency) throws -> Ledger {
        let stored = try context.fetch(
            FetchDescriptor<StoredEntry>(sortBy: [SortDescriptor(\.order)]))
        return Ledger(
            entries: try stored.map {
                try JSONDecoder().decode(Ledger.Entry.self, from: $0.content)
            }, currency: currency)
    }

    func plan() throws -> BudgetPlan {
        guard let stored = try context.fetch(FetchDescriptor<StoredPlan>()).first else {
            return BudgetPlan()
        }
        return try JSONDecoder().decode(BudgetPlan.self, from: stored.content)
    }

    /// 받아 둔 환율. 잃어버려도 다시 받으면 되고, 이미 반영한 기록은 쓴 환율을 따로 가지고 있다.
    func rates() -> ExchangeRates {
        (try? JSONDecoder().decode(ExchangeRates.self, from: Data(contentsOf: ratesFile)))
            ?? ExchangeRates()
    }

    /// 고른 캐릭터. 아직 고르지 않았으면 `nil`.
    func companion() -> Companion? {
        (try? String(contentsOf: companionFile, encoding: .utf8))
            .flatMap(Companion.init(rawValue:))
    }

    /// 홈에서 마지막으로 보여준 모습. 없거나 읽을 수 없으면 `nil`이고, 그때는 움직이지 않고 지금 단계로 시작한다.
    func shown() -> ShownScene? {
        try? JSONDecoder().decode(ShownScene.self, from: Data(contentsOf: shownFile))
    }

    // MARK: 쓰기

    /// `old`에서 `new`로 바뀐 기록만 저장한다. 새 기록은 늘 맨 뒤에 있다.
    /// - Parameter plan: 있으면 생활비도 함께 저장한다. 둘 다 저장되거나 둘 다 그대로다.
    func save(_ new: Ledger, replacing old: Ledger, with plan: BudgetPlan? = nil) throws {
        let before = Dictionary(uniqueKeysWithValues: old.entries.map { ($0.id, $0) })
        let kept = Set(new.entries.map(\.id))
        try commit {
            for entry in old.entries where !kept.contains(entry.id) {
                context.delete(try stored(entry.id))
            }
            var order = try lastOrder()
            for entry in new.entries where before[entry.id] != entry {
                let content = try JSONEncoder().encode(entry)
                if before[entry.id] == nil {
                    order += 1
                    context.insert(StoredEntry(entryID: entry.id, order: order, content: content))
                } else {
                    try stored(entry.id).content = content
                }
            }
            if let plan { try put(plan) }
        }
    }

    private func stored(_ id: UUID) throws -> StoredEntry {
        let found = FetchDescriptor<StoredEntry>(predicate: #Predicate { $0.entryID == id })
        guard let entry = try context.fetch(found).first else { throw Failure.missingEntry }
        return entry
    }

    /// 지금 가장 뒤에 있는 기록의 순서. 중간을 지우면 번호가 비지만, 순서는 그대로다.
    private func lastOrder() throws -> Int {
        var last = FetchDescriptor<StoredEntry>(sortBy: [SortDescriptor(\.order, order: .reverse)])
        last.fetchLimit = 1
        return try context.fetch(last).first?.order ?? -1
    }

    func save(_ plan: BudgetPlan) throws { try commit { try put(plan) } }

    private func put(_ plan: BudgetPlan) throws {
        let content = try JSONEncoder().encode(plan)
        if let stored = try context.fetch(FetchDescriptor<StoredPlan>()).first {
            stored.content = content
        } else {
            context.insert(StoredPlan(content: content))
        }
    }

    func save(_ rates: ExchangeRates) throws {
        try JSONEncoder().encode(rates).write(to: ratesFile, options: .atomic)
    }

    func save(_ companion: Companion) throws {
        try Data(companion.rawValue.utf8).write(to: companionFile, options: .atomic)
    }

    func save(_ shown: ShownScene) throws {
        try JSONEncoder().encode(shown).write(to: shownFile, options: .atomic)
    }

    /// 모두 저장되거나, 하나도 저장되지 않는다.
    private func commit(_ change: () throws -> Void) throws {
        do {
            try change()
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}

#if DEBUG
    extension WalletStore {
        /// 통화를 넣기 전의 앱이 저장한 것처럼, 오늘 쓴 1,200엔과 생활비를 옛 모양으로 넣는다. UI 테스트에서만 쓴다.
        func addOldRecord() throws {
            let now = Date.now
            let part = Calendar(identifier: .gregorian).dateComponents(
                [.year, .month, .day, .hour, .minute], from: now)
            let id = UUID()
            let content = """
                {"isAnswered":true,"purpose":"옛 기록","state":{"recorded":{}},"transferCounts":false,
                 "transaction":{"amount":1200,"day":{"day":\(part.day!),"month":\(part.month!),
                 "year":\(part.year!)},"hour":\(part.hour!),"id":"\(id)","kind":"payment",
                 "method":"cash","minute":\(part.minute!),"name":"",
                 "occurredAt":\(now.timeIntervalSinceReferenceDate)}}
                """
            context.insert(
                StoredEntry(entryID: id, order: try lastOrder() + 1, content: Data(content.utf8)))
            for plan in try context.fetch(FetchDescriptor<StoredPlan>()) {
                var saved =
                    try JSONSerialization.jsonObject(with: plan.content) as? [String: Any] ?? [:]
                saved["currency"] = nil
                plan.content = try JSONSerialization.data(withJSONObject: saved)
            }
            try context.save()
        }
    }
#endif

/// 기록 한 건.
@Model
final class StoredEntry {
    @Attribute(.unique) var entryID: UUID
    /// 기록한 순서. 용도 기억이 이 순서를 쓴다.
    var order: Int
    /// `Ledger.Entry`의 JSON.
    var content: Data

    init(entryID: UUID, order: Int, content: Data) {
        self.entryID = entryID
        self.order = order
        self.content = content
    }
}

/// 정한 생활비. 하나만 있다.
@Model
final class StoredPlan {
    /// `BudgetPlan`의 JSON.
    var content: Data

    init(content: Data) { self.content = content }
}
