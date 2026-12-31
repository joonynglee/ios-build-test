import Foundation
import SwiftData
import WalletCore

/// 저장된 기록과 생활비. 늘 함께 읽고 함께 저장한다.
struct WalletRecords: Equatable {
    var ledger: Ledger
    var plan: BudgetPlan
}

/// 아이폰 안의 저장소. 앱, 공유 화면, 위젯, 단축어가 같은 파일을 보도록 App Group 폴더에 둔다.
///
/// 기록은 한 건씩, 내용은 WalletCore가 읽고 쓰는 JSON 그대로 저장한다. 밖으로 보내지 않는다.
@MainActor
final class WalletStore {
    enum Failure: Error { case noSharedFolder, busy }

    /// 임시. 유료 가입 뒤에 번들 이름과 함께 정한다. project.yml의 값과 같아야 한다.
    static let appGroup = "group.app.wallet"

    private let container: ModelContainer
    private let ratesFile: URL
    private let companionFile: URL
    private let shownFile: URL
    private let lockFile: URL

    private static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
    }

    private static func companionFile(in folder: URL) -> URL {
        folder.appending(path: "companion.txt")
    }

    /// 앱에서 캐릭터까지 골랐는지. 공유 화면은 그 전에 저장소를 만들지 않는다. 데이터 구조는 앱만 만들고 바꾼다.
    static var isSetUp: Bool {
        folder.map { FileManager.default.fileExists(atPath: companionFile(in: $0).path(percentEncoded: false)) } ?? false
    }

    init() throws {
        guard let folder = Self.folder else { throw Failure.noSharedFolder }
        ratesFile = folder.appending(path: "rates.json")
        companionFile = Self.companionFile(in: folder)
        shownFile = folder.appending(path: "shown.json")
        lockFile = folder.appending(path: "wallet.lock")
        let schema = Schema([StoredEntry.self, StoredPlan.self])
        let configuration = ModelConfiguration(
            schema: schema, url: folder.appending(path: "wallet.store"), cloudKitDatabase: .none)
        container = try ModelContainer(for: schema, configurations: configuration)
    }

    /// 한 번 쓴 것은 전에 읽은 기록을 기억하고 있어서, 다른 화면이 그사이 저장한 것을 모른다. 그래서 할 때마다 새로 만든다.
    private func newContext() -> ModelContext {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        return context
    }

    // MARK: 읽기

    /// 지금 저장된 것. 한 건이라도 읽을 수 없으면 실패한다. 일부만 보여주면 돈 계산이 조용히 틀린다.
    func read() throws -> WalletRecords { try read(in: newContext()).records }

    private func read(in context: ModelContext) throws -> (
        records: WalletRecords, entries: [StoredEntry], plan: StoredPlan?
    ) {
        let storedPlan = try context.fetch(FetchDescriptor<StoredPlan>()).first
        let plan =
            try storedPlan.map { try JSONDecoder().decode(BudgetPlan.self, from: $0.content) }
            ?? BudgetPlan()
        let entries = try context.fetch(
            FetchDescriptor<StoredEntry>(sortBy: [SortDescriptor(\.order)]))
        let ledger = Ledger(
            entries: try entries.map {
                try JSONDecoder().decode(Ledger.Entry.self, from: $0.content)
            }, currency: plan.currency)
        return (WalletRecords(ledger: ledger, plan: plan), entries, storedPlan)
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

    /// 저장된 최신 기록을 읽어 바꾸고 저장한다. 앱과 공유 화면이 함께 저장해도 서로의 기록을 지우지 않는다.
    /// 모두 저장되거나, 하나도 저장되지 않는다.
    func update<Result>(_ change: (inout WalletRecords) throws -> Result) throws
        -> (records: WalletRecords, result: Result)
    {
        try locked {
            let context = newContext()
            let old = try read(in: context)
            var new = old.records
            let result = try change(&new)
            guard new != old.records else { return (new, result) }

            // 새 기록은 늘 맨 뒤에 있다. 중간을 지우면 번호가 비지만, 순서는 그대로다.
            var order = old.entries.last?.order ?? -1
            let before = Dictionary(
                uniqueKeysWithValues: zip(old.records.ledger.entries, old.entries).map {
                    ($0.id, (entry: $0, stored: $1))
                })
            let kept = Set(new.ledger.entries.map(\.id))
            for (id, saved) in before where !kept.contains(id) { context.delete(saved.stored) }
            for entry in new.ledger.entries where before[entry.id]?.entry != entry {
                let content = try JSONEncoder().encode(entry)
                if let saved = before[entry.id] {
                    saved.stored.content = content
                } else {
                    order += 1
                    context.insert(StoredEntry(entryID: entry.id, order: order, content: content))
                }
            }
            if new.plan != old.records.plan {
                let content = try JSONEncoder().encode(new.plan)
                if let saved = old.plan {
                    saved.content = content
                } else {
                    context.insert(StoredPlan(content: content))
                }
            }
            try context.save()
            return (new, result)
        }
    }

    /// 읽고 바꿔서 저장하는 동안 다른 프로세스가 끼어들지 못하게 한다. 2초 넘게 기다려야 하면 실패한다.
    private func locked<Result>(_ work: () throws -> Result) throws -> Result {
        let file = open(lockFile.path(percentEncoded: false), O_CREAT | O_RDWR, 0o600)
        guard file >= 0 else { throw Failure.busy }
        // 닫으면 잠금도 풀린다.
        defer { close(file) }
        for _ in 0..<40 {
            if flock(file, LOCK_EX | LOCK_NB) == 0 { return try work() }
            usleep(50_000)
        }
        throw Failure.busy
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
            let context = newContext()
            let last = try read(in: context).entries.last?.order ?? -1
            context.insert(StoredEntry(entryID: id, order: last + 1, content: Data(content.utf8)))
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
