import EurekaIngest
import EurekaKit
import EurekaStore
import Foundation

func codexAuditScannerTests(_ t: TestRunner) {
    t.suite("CodexAuditScanner · Codex 审计采集")

    func makeStore() throws -> EurekaStore {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("eureka-auditscan-\(UUID().uuidString)/test.sqlite")
        return try EurekaStore(path: url)
    }

    /// Today's date directory (rolloutFiles looks back from Date())
    func makeDayDir() throws -> (root: URL, dayDir: URL) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("eureka-auditscan-\(UUID().uuidString)", isDirectory: true)
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        let dayDir = root
            .appendingPathComponent(String(format: "%04d", parts.year!), isDirectory: true)
            .appendingPathComponent(String(format: "%02d", parts.month!), isDirectory: true)
            .appendingPathComponent(String(format: "%02d", parts.day!), isDirectory: true)
        try FileManager.default.createDirectory(at: dayDir, withIntermediateDirectories: true)
        return (root, dayDir)
    }

    t.test("解析 trail fixture：function_call/mcp/web 成行，_ 前缀跳过，exit_code 回填") {
        let store = try makeStore()
        let (root, dayDir) = try makeDayDir()
        try FileManager.default.copyItem(
            at: fixtureURL("codex-rollout-trail.jsonl"),
            to: dayDir.appendingPathComponent("rollout-2026-07-01T12-00-00-trail.jsonl"))

        let scanner = CodexAuditScanner(
            sessionsRoot: root, store: store, pipeline: AuditPipeline(store: store))
        let inserted = try scanner.scanOnce()
        // exec_command + mcp + web_search + shell = 4 (_query-docs skipped)
        try expectEqual(inserted, 4)

        let rows = try store.audit.recent(limit: 100)
        try expectEqual(rows.count, 4)

        func row(tool: String) -> AuditEvent? { rows.first { $0.tool == tool } }
        let exec = row(tool: "exec_command")
        try expectEqual(exec?.kind, .command)
        try expectEqual(exec?.detail, "ls -la")
        try expectEqual(exec?.exitCode, 1, "function_call_output exit_code=1 应回填")
        try expect(exec?.isError == true)

        try expectEqual(row(tool: "context7.query-docs")?.kind, .mcp)
        try expect(row(tool: "context7.query-docs")?.isError == true, "mcp result.Err 应置失败")
        try expectEqual(row(tool: "context7.query-docs")?.detail, "swiftpm resources")

        let web = row(tool: "web_search")
        try expectEqual(web?.kind, .web)
        try expectEqual(web?.detail, "SwiftPM resources copy")

        let shell = row(tool: "shell")
        try expectEqual(shell?.kind, .command)
        try expectEqual(shell?.detail, "swift test")

        try expect(rows.first { $0.tool == "_query-docs" } == nil, "_ 前缀 MCP 代理应跳过")
    }

    t.test("压缩 rollout（.jsonl.zst）扫完不再重读：偏移按解压大小比较") {
        let store = try makeStore()
        let (root, dayDir) = try makeDayDir()
        try FileManager.default.copyItem(
            at: fixtureURL("zstd/codex-rollout-trail.jsonl.zst"),
            to: dayDir.appendingPathComponent("rollout-2026-07-01T12-00-00-trail.jsonl.zst"))
        let scanner = CodexAuditScanner(
            sessionsRoot: root, store: store, pipeline: AuditPipeline(store: store))
        try expectEqual(try scanner.scanOnce(), 4)
        // The saved offset is in decompressed bytes, past the compressed file size. Compared
        // with the compressed size it looked like a truncated file, so every round read the whole
        // rollout again; with the rows gone that re-read would insert them a second time.
        try store.audit.deleteAll()
        try expectEqual(try scanner.scanOnce(), 0, "a fully read .zst must not be read again")
    }

    t.test("预算用完分轮补扫：每轮至少前进一个文件，最新会话先扫，扫完不再标记未完成") {
        let store = try makeStore()
        let (root, dayDir) = try makeDayDir()
        let trail = try String(contentsOf: fixtureURL("codex-rollout-trail.jsonl"), encoding: .utf8)
        let old = dayDir.appendingPathComponent("rollout-2026-07-01T12-00-00-old.jsonl")
        let new = dayDir.appendingPathComponent("rollout-2026-07-01T13-00-00-new.jsonl")
        try trail.replacingOccurrences(of: "fixture-codex-trail-1", with: "session-old")
            .write(to: old, atomically: true, encoding: .utf8)
        try trail.replacingOccurrences(of: "fixture-codex-trail-1", with: "session-new")
            .write(to: new, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(-3600)], ofItemAtPath: old.path)
        let scanner = CodexAuditScanner(
            sessionsRoot: root, store: store, pipeline: AuditPipeline(store: store))

        // An allowance that is already spent still lets one file through
        let first = ScanBudget(seconds: 0)
        try expectEqual(try scanner.scanOnce(budget: first), 4)
        try expect(first.wasCut, "the second file is left for the next round")
        try expectEqual(
            Set(try store.audit.recent(limit: 100).map(\.sessionId)), ["session-new"],
            "the most recently written rollout goes first")

        let second = ScanBudget(seconds: 0)
        try expectEqual(try scanner.scanOnce(budget: second), 4)
        try expect(!second.wasCut, "nothing is left once every file is read")

        let idle = ScanBudget(seconds: 0)
        try expectEqual(try scanner.scanOnce(budget: idle), 0)
        try expect(!idle.wasCut, "a round with nothing to read is not cut")
    }

    t.test("幂等重扫：offset 已过，+0") {
        let store = try makeStore()
        let (root, dayDir) = try makeDayDir()
        try FileManager.default.copyItem(
            at: fixtureURL("codex-rollout-trail.jsonl"),
            to: dayDir.appendingPathComponent("rollout-2026-07-01T12-00-00-trail.jsonl"))
        let scanner = CodexAuditScanner(
            sessionsRoot: root, store: store, pipeline: AuditPipeline(store: store))
        try expectEqual(try scanner.scanOnce(), 4)
        try expectEqual(try scanner.scanOnce(), 0, "重扫不应重复插入")
        try expectEqual(try store.audit.count(), 4)
    }

    t.test("陈旧事件（fixture 旧时间戳）只入库不告警") {
        let store = try makeStore()
        let (root, dayDir) = try makeDayDir()
        // Write a high-risk command but with a very old timestamp → stale
        let lines = [
            #"{"type":"session_meta","payload":{"id":"s-old","cwd":"/w"}}"#,
            #"{"type":"response_item","timestamp":"2020-01-01T00:00:00.000Z","payload":{"type":"function_call","name":"shell","arguments":"{\"command\":[\"bash\",\"-lc\",\"sudo rm -rf /\"]}","call_id":"c1"}}"#,
        ].joined(separator: "\n") + "\n"
        try lines.write(
            to: dayDir.appendingPathComponent("rollout-stale.jsonl"),
            atomically: true, encoding: .utf8)

        var alerts: [RiskAlert] = []
        let scanner = CodexAuditScanner(
            sessionsRoot: root, store: store, pipeline: AuditPipeline(store: store))
        try expectEqual(try scanner.scanOnce { alerts.append($0) }, 1)
        try expect(alerts.isEmpty, "陈旧高危事件不应告警")
        // but it is stored and flagged as risky
        try expectEqual(try store.audit.count(.init(riskOnly: true)), 1)
        try expectEqual(try store.audit.recent(limit: 1)[0].riskRule, "rm-rf")
    }

    t.test("新鲜高危事件触发告警") {
        let store = try makeStore()
        let (root, dayDir) = try makeDayDir()
        let nowISO = ISO8601DateFormatter().string(from: Date())
        let lines = [
            #"{"type":"session_meta","payload":{"id":"s-fresh","cwd":"/w"}}"#,
            #"{"type":"response_item","timestamp":"\#(nowISO)","payload":{"type":"function_call","name":"exec_command","arguments":"{\"cmd\":\"sudo rm -rf /srv/x\"}","call_id":"c9"}}"#,
        ].joined(separator: "\n") + "\n"
        try lines.write(
            to: dayDir.appendingPathComponent("rollout-fresh.jsonl"),
            atomically: true, encoding: .utf8)

        var alerts: [RiskAlert] = []
        let scanner = CodexAuditScanner(
            sessionsRoot: root, store: store, pipeline: AuditPipeline(store: store))
        _ = try scanner.scanOnce { alerts.append($0) }
        try expectEqual(alerts.count, 1)
        try expectEqual(alerts.first?.ruleId, "rm-rf")
        try expectEqual(alerts.first?.source, .codex)
    }

    t.test("resume 的旧会话（老日期目录）审计行不丢") {
        let store = try makeStore()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("eureka-auditscan-\(UUID().uuidString)", isDirectory: true)
        // A rollout in a very old creation-day directory: appended in place after resume, so
        // counting only recent date directories would miss it
        let oldDayDir = root.appendingPathComponent("2025/01/01", isDirectory: true)
        try FileManager.default.createDirectory(at: oldDayDir, withIntermediateDirectories: true)
        try FileManager.default.copyItem(
            at: fixtureURL("codex-rollout-trail.jsonl"),
            to: oldDayDir.appendingPathComponent("rollout-2025-01-01T10-00-00-resumed.jsonl"))

        let scanner = CodexAuditScanner(
            sessionsRoot: root, store: store, pipeline: AuditPipeline(store: store))
        try expectEqual(try scanner.scanOnce(), 4, "老日期目录里的活跃会话必须扫到")
        try expectEqual(try store.audit.count(), 4)
    }
}
