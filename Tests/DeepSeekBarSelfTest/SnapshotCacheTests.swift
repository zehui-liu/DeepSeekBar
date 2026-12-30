// SPDX-License-Identifier: MIT
import Foundation
import DeepSeekBarCore

private func tempDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("DeepSeekBarSelfTest-\(UUID().uuidString)", isDirectory: true)
}

func runSnapshotCacheTests() {
    SelfTest.suite("Snapshot cache & demo data")

    do {
        let dir = tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let cache = SnapshotCache(directory: dir)
        SelfTest.check(cache.load() == nil, "fresh cache should be empty")

        let now = Date(timeIntervalSince1970: 1_798_452_780)
        let snapshot = DemoData.snapshot(now: now)
        try cache.save(snapshot)
        let loaded = SnapshotCache(directory: dir).load()
        SelfTest.equal(loaded, snapshot)
    } catch {
        SelfTest.check(false, "snapshot cache roundtrip threw \(error)")
    }

    do {
        let dir = tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let cache = SnapshotCache(directory: dir)
        try cache.save(DemoData.snapshot())
        cache.clear()
        SelfTest.check(cache.load() == nil, "cleared cache should be empty")
    } catch {
        SelfTest.check(false, "snapshot cache clear threw \(error)")
    }

    // Demo data mirrors the approved mockup.
    do {
        let tz = TimeZone(identifier: "Asia/Shanghai")!
        let now = Date(timeIntervalSince1970: 1_798_452_780)
        let snapshot = DemoData.snapshot(now: now, timeZone: tz)

        SelfTest.equal(snapshot.balance.currency, "CNY")
        SelfTest.equal(snapshot.balance.total, Decimal(string: "42.10"))
        SelfTest.equal(snapshot.today.cost, Decimal(string: "0.83"))
        SelfTest.equal(snapshot.today.totalTokens, 1_240_000)
        SelfTest.equal(snapshot.today.requests, 56)
        SelfTest.equal(snapshot.month.cost, Decimal(string: "18.47"))
        SelfTest.equal(snapshot.month.totalTokens, 27_600_000)

        SelfTest.equal(snapshot.dailyCosts.count, 30)
        SelfTest.equal(snapshot.dailyCosts.last?.cost, Decimal(string: "0.83"))
        let last7 = snapshot.dailyCosts.suffix(7).map(\.cost)
        let expected7 = ["0.42", "0.95", "0.61", "1.28", "0.74", "0.52", "0.83"].map { Decimal(string: $0)! }
        SelfTest.equal(last7, expected7)
        let total = snapshot.dailyCosts.reduce(Decimal(0)) { $0 + $1.cost }
        SelfTest.equal(total, Decimal(string: "18.47"))
    }
}
