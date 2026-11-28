import AppKit
import EurekaIngest
import EurekaKit
import EurekaStore
import EurekaSync
import Foundation

/// Security audit service: owns a dedicated SQLite connection + AuditPipeline + the
/// Codex/CodeBuddy/WorkBuddy/Qoder audit scanners. Claude and Trae operations arrive via EventPipeline's side
/// channel (ingestHook); the rest rely on periodic jsonl scans. store/pipeline/scanner are only
/// touched on the internal serial queue; @Published is only updated on the main thread.
final class AuditService: ObservableObject {
    /// The audit panel's current page (newest first) and total count
    @Published private(set) var events: [AuditEvent] = []
    @Published private(set) var total = 0
    @Published private(set) var riskTotal = 0
    @Published private(set) var lastError: String?
    @Published private(set) var exportMessage: String?
    /// Bumped when stored rows were re-evaluated in the background; the page reloads on change
    @Published private(set) var historyRevision = 0
    /// Unreviewed risk hits within the page's current filter (what "mark all" would touch)
    @Published private(set) var pendingInFilter = 0
    /// Risk hits the user has not marked as dealt with yet, by level (sidebar badge, overview)
    @Published private(set) var unreviewed: [RiskLevel: Int] = [:]
    /// When audit-rules.json was last changed outside the app (shown on the page until dismissed)
    @Published var rulesChangedExternallyAt: Date?
    /// The rules file as last read: the user's overrides, own rules and allow entries, plus
    /// whatever in it could not be used
    @Published private(set) var rulesState = RiskRuleStore.State()
    /// Stored hits per rule id (the rules panel's counts)
    @Published private(set) var ruleHitCounts: [String: Int] = [:]
    /// Result of the last "how many past operations would this match" request, by rule id
    @Published private(set) var rulePreview: (ruleId: String, hits: Int)?
    /// The analytics view's data for the last requested filter
    @Published private(set) var analytics: AuditAnalytics?
    @Published private(set) var analyticsLoading = false
    /// Counts grouped by source / type (the filter chips and the overview card's distribution). ⚠️
    /// `SourceFilterBar`'s `count:` closure is **called per chip** during rendering, so it may only
    /// read these two dictionaries; it must never hit the database each time.
    @Published private(set) var sourceCounts: [AgentSource: Int] = [:]
    @Published private(set) var kindCounts: [ToolKind: Int] = [:]
    /// Audit archive ledger summary (shown in the Settings popover; nil when archiving is off)
    @Published private(set) var archiveStatus: ArchiveStatus?
    /// History is still being read in the background, a little per round (first launch, a new
    /// source); the page says so and reloads now and then until it is done
    @Published private(set) var backfilling = false

    struct ArchiveStatus: Equatable {
        /// Days uploaded and matching local data
        var uploadedDays: Int
        /// Days with new local changes, waiting for the next backup upload
        var pendingDays: Int
        /// Most recent uploaded date (UTC, YYYY-MM-DD)
        var latestUploadedDay: String?
    }

    /// Called back (main thread) when audit-rules.json was changed outside the app and the change
    /// was applied, with a one-line summary of what the file now relaxes
    var onRulesChangedExternally: ((String) -> Void)?
    /// Called back (main thread) when a high-risk rule matches: AppDelegate turns it into an island
    /// card + system notification
    var onRiskAlert: ((RiskAlert) -> Void)?

    private let queue = DispatchQueue(label: "com.vinlee.eureka.audit", qos: .utility)
    private var timer: DispatchSourceTimer?

    // The members below are only accessed on queue
    private var store: EurekaStore?
    private var pipeline: AuditPipeline?
    private var codexScanner: CodexAuditScanner?
    private var codeBuddyScanner: CodeBuddyAuditScanner?
    private var workBuddyScanner: CodeBuddyAuditScanner?
    private var qoderScanner: QoderAuditScanner?
    private var cursorScanner: CursorAuditScanner?
    private var grokScanner: GrokAuditScanner?
    private var qwenScanner: QwenAuditScanner?
    private var captureEnabled = true
    private var retentionDays = 90
    private var lastPruneAt = Date.distantPast
    /// The history re-evaluation in flight, if any
    private var reevaluation: AuditReevaluator.Progress?
    private var lastUnreviewedAt = Date.distantPast
    private let ruleStore = RiskRuleStore.shared
    private var lastRuleCheckAt = Date.distantPast
    private var lastAttributionAt = Date.distantPast
    private var attributing = false
    /// Backlog state of the scan rounds (queue only): see `noteBackfill`
    private var backfillActive = false
    private var backfillInserted = 0
    private var lastBackfillRefreshAt = Date.distantPast
    /// What `analytics` was computed for; recomputed only when the filter, the rows or the rules
    /// change
    private var analyticsKey: String?

    private static let codexHealthName = "审计扫描 Codex"
    private static let codeBuddyHealthName = "审计扫描 CodeBuddy"
    private static let workBuddyHealthName = "审计扫描 WorkBuddy"
    private static let qoderHealthName = "审计扫描 Qoder"
    private static let cursorHealthName = "审计扫描 Cursor"
    private static let grokHealthName = "审计扫描 Grok"
    private static let qwenHealthName = "审计扫描 Qwen"

    func start() {
        HealthRegistry.shared.register(Self.codexHealthName, expectedInterval: 60)
        HealthRegistry.shared.register(Self.codeBuddyHealthName, expectedInterval: 60)
        HealthRegistry.shared.register(Self.workBuddyHealthName, expectedInterval: 60)
        HealthRegistry.shared.register(Self.qoderHealthName, expectedInterval: 60)
        HealthRegistry.shared.register(Self.cursorHealthName, expectedInterval: 60)
        HealthRegistry.shared.register(Self.grokHealthName, expectedInterval: 60)
        HealthRegistry.shared.register(Self.qwenHealthName, expectedInterval: 60)
        queue.async { [weak self] in
            guard let self else { return }
            do {
                // The user's rules first: everything scanned below is judged by them
                let rules = self.ruleStore.load()
                self.publish { $0.rulesState = rules }
                let store = try EurekaStore(path: EurekaStore.defaultURL())
                let pipeline = AuditPipeline(store: store)
                self.store = store
                self.pipeline = pipeline
                self.codexScanner = CodexAuditScanner(
                    sessionsRoot: CodexRolloutTailer.defaultSessionsRoot(),
                    store: store, pipeline: pipeline)
                self.codeBuddyScanner = CodeBuddyAuditScanner(
                    projectsRoot: CodeBuddyPaths.projectsRoot(),
                    store: store, pipeline: pipeline)
                // Scheduled automation runs stay out of the trail (only their tokens count)
                self.workBuddyScanner = CodeBuddyAuditScanner(
                    projectsRoot: WorkBuddyPaths.projectsRoot(),
                    store: store, pipeline: pipeline, dialect: .workbuddy,
                    lookup: WorkBuddySessionCatalog.shared.lookup)
                self.qoderScanner = QoderAuditScanner(
                    projectsRoot: QoderPaths.projectsRoot(),
                    store: store, pipeline: pipeline)
                self.cursorScanner = CursorAuditScanner(
                    dbPath: CursorPaths.globalStateDB(),
                    workspaceStorageRoot: CursorPaths.workspaceStorageRoot(),
                    store: store, pipeline: pipeline)
                self.grokScanner = GrokAuditScanner(
                    sessionsRoot: GrokPaths.sessionsRoot(),
                    store: store, pipeline: pipeline)
                self.qwenScanner = QwenAuditScanner(
                    projectsRoot: QwenPaths.projectsRoot(),
                    store: store, pipeline: pipeline)
                self.scanRound()
                self.pruneIfDue()
                self.reevaluateIfDue()
            } catch {
                self.publish { $0.lastError = L10n.format("Failed to open audit database: %@", zhHans: "审计库打开失败: %@", String(describing: error)) }
            }
        }
        // 2s near-real-time scan of Codex/CodeBuddy/WorkBuddy/Qoder/Cursor/Grok/Qwen + pruning
        // when due
        let timer = DispatchSource.makeTimerSource(queue: queue)
        // leeway lets the system coalesce wakeups to save power
        timer.schedule(deadline: .now() + 2, repeating: 2, leeway: .milliseconds(500))
        timer.setEventHandler { [weak self] in
            self?.scanRound()
            self?.pruneIfDue()
            self?.attributeModelsIfDue()
            self?.reloadRulesIfChanged()
            self?.refreshUnreviewedIfDue()
        }
        timer.resume()
        self.timer = timer
    }

    /// Claude PostToolUse side-channel events (EventPipeline queue callback -> hop onto the audit
    /// queue for serial processing) Side-channel entry for PostToolUse on the hook channels (Claude
    /// / Trae). Events carry their own source, so no distinction here.
    func ingestHook(_ event: AuditEvent, isStale: Bool) {
        queue.async { [weak self] in
            guard let self, self.captureEnabled, let pipeline = self.pipeline else { return }
            do {
                let result = try pipeline.ingest(event, isStale: isStale)
                if let alert = result.alert { self.emit(alert) }
            } catch {
                self.publish { $0.lastError = L10n.format("%@ audit write failed: %@", zhHans: "%@ 审计写入失败: %@", String(event.source.displayName), String(describing: error)) }
            }
        }
    }

    // MARK: - Settings bindings (called on the main thread, applied by hopping queues)

    func setCaptureEnabled(_ enabled: Bool) {
        queue.async { [weak self] in self?.captureEnabled = enabled }
    }

    func updateRetention(days: Int) {
        queue.async { [weak self] in
            guard let self else { return }
            self.retentionDays = days
            self.lastPruneAt = .distantPast  // prune once right away under the new policy
            self.pruneIfDue()
        }
    }

    // MARK: - Panel data

    /// Paged load (page starts at 1)
    func load(query: AuditRepo.Query, page: Int, pageSize: Int = 100) {
        queue.async { [weak self] in
            guard let self, let store = self.store else { return }
            do {
                let total = try store.audit.count(query)
                let rows = try store.audit.recent(
                    query, limit: pageSize, offset: (max(1, page) - 1) * pageSize)
                let riskTotal = try store.audit.count(.init(riskOnly: true))
                var pendingQuery = query
                pendingQuery.reviewed = false
                let pending = try store.audit.count(pendingQuery)
                // Each distribution count drops its own dimension: otherwise selecting a source
                // turns every other chip to 0, and the user can't see "how many there would be if I
                // switched".
                var sourceQuery = query
                sourceQuery.source = nil
                var kindQuery = query
                kindQuery.kind = nil
                let bySource = try store.audit.counts(by: .source, sourceQuery)
                let byKind = try store.audit.counts(by: .kind, kindQuery)
                let archive = AuditArchiveSettings.isActive
                    ? Self.archiveStatus(store: store) : nil
                self.publishUnreviewed(store)
                self.publish {
                    $0.archiveStatus = archive
                    $0.events = rows
                    $0.total = total
                    $0.riskTotal = riskTotal
                    $0.pendingInFilter = pending
                    $0.lastError = nil
                    $0.sourceCounts = Dictionary(
                        uniqueKeysWithValues: bySource.compactMap { key, value in
                            AgentSource(rawValue: key).map { ($0, value) }
                        })
                    $0.kindCounts = Dictionary(
                        uniqueKeysWithValues: byKind.compactMap { key, value in
                            ToolKind(rawValue: key).map { ($0, value) }
                        })
                }
            } catch {
                self.publish { $0.lastError = L10n.format("Failed to read audit log: %@", zhHans: "读取审计流水失败: %@", String(describing: error)) }
            }
        }
    }

    // MARK: - Review

    /// High-risk and critical hits waiting to be looked at
    var unreviewedAlerts: Int {
        (unreviewed[.high] ?? 0) + (unreviewed[.critical] ?? 0)
    }

    /// Marks one risk hit as dealt with, or puts it back
    func setReviewed(_ event: AuditEvent, reviewed: Bool) {
        queue.async { [weak self] in
            guard let self, let store = self.store else { return }
            try? store.audit.setReviewed(
                source: event.source, sessionId: event.sessionId, opId: event.opId,
                at: reviewed ? Date() : nil)
            self.publishUnreviewed(store, reload: true)
        }
    }

    /// Marks every unreviewed risk hit the filter selects as dealt with
    func markAllReviewed(query: AuditRepo.Query) {
        queue.async { [weak self] in
            guard let self, let store = self.store else { return }
            let count = (try? store.audit.markReviewed(query, at: Date())) ?? 0
            self.publish { $0.exportMessage = L10n.format("%@ marked as dealt with", zhHans: "已将 %@ 条标为已处理", String(count)) }
            self.publishUnreviewed(store, reload: true)
        }
    }

    /// Stops a rule from matching in one project from now on: an allow entry for the rule and
    /// that working directory. Stored history follows through the usual re-evaluation.
    ///
    /// Refused for `/`, the home directory and its parents: an entry there would silence the rule
    /// in every session.
    func ignore(rule: String, inProject cwd: String) {
        guard RiskRulesConfig.isProjectDirectory(cwd),
              RiskRuleEngine.current.rule(id: rule)?.isProtected != true
        else { return }
        var config = rulesState.config
        let entry = RiskRulesConfig.Allow(rule: rule, cwd: cwd)
        guard !config.allow.contains(entry) else { return }
        config.allow.append(entry)
        saveRules(config)
    }

    private func publishUnreviewed(_ store: EurekaStore, reload: Bool = false) {
        lastUnreviewedAt = Date()
        guard let counts = try? store.audit.unreviewedCounts() else { return }
        publish {
            if $0.unreviewed != counts { $0.unreviewed = counts }
            if reload { $0.historyRevision += 1 }
        }
    }

    /// New hits arrive from hooks and scanners at any time; recount every 15 seconds
    private func refreshUnreviewedIfDue() {
        guard let store, Date().timeIntervalSince(lastUnreviewedAt) > 15 else { return }
        publishUnreviewed(store)
    }

    // MARK: - Rules

    /// Saves the user's rule changes and applies them: new operations at once, stored ones by
    /// re-evaluating history in the background.
    func saveRules(_ config: RiskRulesConfig) {
        queue.async { [weak self] in
            guard let self else { return }
            do {
                let state = try self.ruleStore.save(config)
                self.publish { $0.rulesState = state }
                self.reevaluateIfDue()
            } catch {
                self.publish { $0.lastError = L10n.format("Failed to save audit rules: %@", zhHans: "审计规则保存失败: %@", String(describing: error)) }
            }
        }
    }

    /// Picks up a hand edit of audit-rules.json (checked every 10 seconds)
    private func reloadRulesIfChanged() {
        guard Date().timeIntervalSince(lastRuleCheckAt) > 10 else { return }
        lastRuleCheckAt = Date()
        guard let state = ruleStore.reloadIfChanged() else { return }
        // Not written by the app: apply it, and say so. A rules file that changes without the
        // user knowing is how an audited agent would switch its own alerts off.
        let relaxed = state.relaxations
        let summary = L10n.format(
            "%@ rules switched off, %@ allow entries", zhHans: "关闭了 %@ 条规则，白名单 %@ 条",
            String(relaxed.rulesOff), String(relaxed.allow))
        publish {
            $0.rulesState = state
            $0.rulesChangedExternallyAt = Date()
            $0.onRulesChangedExternally?(summary)
        }
        reevaluateIfDue()
    }

    /// Stored hits per rule, for the rules panel
    func loadRuleHitCounts() {
        queue.async { [weak self] in
            guard let self, let store = self.store,
                  let counts = try? store.audit.riskRuleCounts()
            else { return }
            self.publish { $0.ruleHitCounts = counts }
        }
    }

    /// Counts the stored operations a rule being edited would match, so its effect is visible
    /// before it is saved. Nothing is written.
    func previewHits(of rule: RiskRule) {
        queue.async { [weak self] in
            guard let self, let store = self.store else { return }
            let hits = (try? RiskRuleStore.historicalHits(of: rule, store: store)) ?? 0
            self.publish { $0.rulePreview = (rule.id, hits) }
        }
    }

    var rulesFileURL: URL { ruleStore.url }

    /// Computes the analytics view's data for a filter (aggregation plus parsing the newest
    /// commands, about a second on a full log), off the main thread. A repeat request for the same
    /// filter over unchanged rows is answered from the last result.
    func loadAnalytics(query: AuditRepo.Query, dimension: AuditRepo.Dimension) {
        analyticsLoading = true
        queue.async { [weak self] in
            guard let self, let store = self.store else {
                self?.publish { $0.analyticsLoading = false }
                return
            }
            do {
                let key = "\(query)|\(dimension.rawValue)|\(try store.audit.revision())|"
                    + "\(RiskRuleEngine.fingerprint)|\(self.attributedRevision)"
                if key == self.analyticsKey {
                    self.publish { $0.analyticsLoading = false }
                    return
                }
                let result = try AuditAnalyticsBuilder.build(
                    store: store, query: query, dimension: dimension)
                self.analyticsKey = key
                self.publish {
                    $0.analytics = result
                    $0.analyticsLoading = false
                }
            } catch {
                self.publish {
                    $0.analyticsLoading = false
                    $0.lastError = L10n.format("Failed to compute audit analytics: %@", zhHans: "审计统计计算失败: %@", String(describing: error))
                }
            }
        }
    }

    /// Exports the current filtered results as CSV to ~/Downloads and reveals it in Finder.
    /// Credentials in commands are masked unless `redacted` is false (the caller must warn then).
    func exportCSV(query: AuditRepo.Query, redacted: Bool = true) {
        queue.async { [weak self] in
            guard let self, let store = self.store else { return }
            do {
                let rows = try store.audit.recent(query, limit: 100_000)
                let isoFormatter = ISO8601DateFormatter()
                var csv = "timestamp,source,session,kind,tool,detail,exit_code,is_error,risk_level,risk_rule,model,cwd,reviewed_at\n"
                for row in rows {
                    // Masked unless asked otherwise: the file leaves the app and commands carry
                    // tokens (92 of them in one real log)
                    let detail = redacted
                        ? AuditRedactor.redact(detail: row.detail, tool: row.tool).text : row.detail
                    csv += [
                        isoFormatter.string(from: row.timestamp),
                        row.source.rawValue, row.sessionId, row.kind.rawValue,
                        Self.csvField(row.tool), Self.csvField(detail),
                        row.exitCode.map(String.init) ?? "",
                        row.isError ? "1" : "0",
                        row.riskLevel?.label ?? "", row.riskRule ?? "",
                        Self.csvField(row.model ?? ""),
                        Self.csvField(row.cwd ?? ""),
                        row.reviewedAt.map(isoFormatter.string(from:)) ?? "",
                    ].joined(separator: ",") + "\n"
                }
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyyMMdd-HHmmss"
                let url = FileManager.default.homeDirectoryForCurrentUser
                    .appendingPathComponent("Downloads/eureka-audit-\(formatter.string(from: Date())).csv")
                try Data(csv.utf8).write(to: url)
                self.publish { $0.exportMessage = L10n.format("Exported %@ (%@ records)", zhHans: "已导出 %@（%@ 条）", String(url.lastPathComponent), String(rows.count)) }
                DispatchQueue.main.async {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            } catch {
                self.publish { $0.exportMessage = L10n.format("Export failed: %@", zhHans: "导出失败: %@", String(describing: error)) }
            }
        }
    }

    /// Clears all audit data
    func clearAll() {
        queue.async { [weak self] in
            guard let self, let store = self.store else { return }
            try? store.audit.deleteAll()
            self.publish {
                $0.events = []
                $0.total = 0
                $0.riskTotal = 0
                $0.exportMessage = L10n.text("Audit data cleared", zhHans: "审计数据已清空")
            }
        }
    }

    // MARK: - Queue internals

    /// Scan time each source gets per round. A first launch can meet a gigabyte of history (46 s
    /// for one Codex install in one pass); read in one go it held this queue, so the page could
    /// not load and live hook events and their alerts waited behind it. Now the backlog is read a
    /// little per 2-second round, newest Codex sessions first, and everything else gets the queue
    /// in between. One slice always finishes, so a round can run past this.
    static let scanBudgetPerRound: TimeInterval = 0.25

    /// One budgeted pass over every scanner
    private func scanRound() {
        guard captureEnabled else { return }
        let sink: (RiskAlert) -> Void = { [weak self] alert in self?.emit(alert) }
        var results: [(inserted: Int, cut: Bool)] = []
        if let scanner = codexScanner {
            results.append(scan(Self.codexHealthName) {
                try scanner.scanOnce(alertSink: sink, budget: $0)
            })
        }
        if let scanner = codeBuddyScanner {
            results.append(scan(Self.codeBuddyHealthName) {
                try scanner.scanOnce(alertSink: sink, budget: $0)
            })
        }
        if let scanner = workBuddyScanner {
            results.append(scan(Self.workBuddyHealthName) {
                try scanner.scanOnce(alertSink: sink, budget: $0)
            })
        }
        if let scanner = qoderScanner {
            results.append(scan(Self.qoderHealthName) {
                try scanner.scanOnce(alertSink: sink, budget: $0)
            })
        }
        // Cursor reads a bounded window of recent sessions from its database: no backlog to pace
        if let scanner = cursorScanner {
            results.append(scan(Self.cursorHealthName) { _ in
                try scanner.scanOnce(alertSink: sink)
            })
        }
        if let scanner = grokScanner {
            results.append(scan(Self.grokHealthName) {
                try scanner.scanOnce(alertSink: sink, budget: $0)
            })
        }
        if let scanner = qwenScanner {
            results.append(scan(Self.qwenHealthName) {
                try scanner.scanOnce(alertSink: sink, budget: $0)
            })
        }
        noteBackfill(
            inserted: results.reduce(0) { $0 + $1.inserted },
            cut: results.contains { $0.cut })
    }

    /// One scanner's pass with its own allowance; `cut` = it stopped with work left
    private func scan(
        _ healthName: String, _ run: (ScanBudget) throws -> Int
    ) -> (inserted: Int, cut: Bool) {
        HealthRegistry.shared.beat(healthName)
        let budget = ScanBudget(seconds: Self.scanBudgetPerRound)
        do {
            let new = try run(budget)
            if new > 0 { HealthRegistry.shared.event(healthName) }
            return (new, budget.wasCut)
        } catch {
            HealthRegistry.shared.failure(healthName, note: "\(error)")
            return (0, false)
        }
    }

    /// While a backlog is being read the page shows a note and reloads at most every 10 s with
    /// what came in; the round that finishes it clears the note and reloads once more
    private func noteBackfill(inserted: Int, cut: Bool) {
        if cut {
            backfillInserted += inserted
            if !backfillActive {
                backfillActive = true
                publish { $0.backfilling = true }
            }
            if backfillInserted > 0, Date().timeIntervalSince(lastBackfillRefreshAt) > 10 {
                lastBackfillRefreshAt = Date()
                backfillInserted = 0
                publish { $0.historyRevision += 1 }
            }
        } else if backfillActive {
            backfillActive = false
            let reload = backfillInserted + inserted > 0
            backfillInserted = 0
            publish {
                $0.backfilling = false
                if reload { $0.historyRevision += 1 }
            }
        }
    }

    /// Stored rows carry the risk decided when they were written. When the rules differ from the
    /// ones recorded with the log (an upgrade, an edited rule file), evaluate history again so the
    /// page shows one consistent picture. No alerts come out of this.
    ///
    /// One batch per turn on the queue: a pass over 100,000 rows takes about ten seconds, and
    /// live events (and their alerts) must not wait behind it.
    private func reevaluateIfDue() {
        guard reevaluation == nil, let store, AuditReevaluator.isDue(store: store) else { return }
        reevaluation = AuditReevaluator.begin()
        queue.async { [weak self] in self?.continueReevaluation() }
    }

    private func continueReevaluation() {
        guard let store, var progress = reevaluation else { return }
        do {
            let more = try AuditReevaluator.step(&progress, store: store)
            if more {
                reevaluation = progress
                queue.async { [weak self] in self?.continueReevaluation() }
                return
            }
            reevaluation = nil
            if progress.report.changed > 0 { publish { $0.historyRevision += 1 } }
            loadRuleHitCounts()
            publishUnreviewed(store)
            // The rules may have changed while the pass ran
            reevaluateIfDue()
        } catch {
            reevaluation = nil
            publish { $0.lastError = L10n.format("Failed to re-evaluate audit history: %@", zhHans: "审计历史重判失败: %@", String(describing: error)) }
        }
    }

    /// Counts attribution passes that settled something, so cached analytics are recomputed
    private var attributedRevision = 0

    /// Once a minute, look up the model of operations that have none yet (see
    /// `AuditModelAttributor`). One batch per turn on the queue, like re-evaluation; the first run
    /// after an upgrade works through the whole history this way.
    private func attributeModelsIfDue() {
        guard !attributing, store != nil, Date().timeIntervalSince(lastAttributionAt) > 60 else {
            return
        }
        lastAttributionAt = Date()
        attributing = true
        queue.async { [weak self] in self?.continueAttribution(settledSoFar: 0) }
    }

    private func continueAttribution(settledSoFar: Int) {
        guard let store else {
            attributing = false
            return
        }
        let step = (try? AuditModelAttributor.step(store: store)) ?? (examined: 0, settled: 0)
        let settled = settledSoFar + step.settled
        // A full batch that settled something means more is waiting; one that settled nothing is
        // all recent rows whose usage has not been recorded yet, which the next minute retries
        if step.examined == AuditModelAttributor.batchSize, step.settled > 0 {
            queue.async { [weak self] in self?.continueAttribution(settledSoFar: settled) }
            return
        }
        attributing = false
        if settled > 0 {
            attributedRevision += 1
            publish { $0.historyRevision += 1 }
        }
    }

    private static func archiveStatus(store: EurekaStore) -> ArchiveStatus? {
        guard let days = try? store.audit.dayFingerprints(),
              let ledger = try? store.auditArchive.all()
        else { return nil }
        let uploaded = Dictionary(uniqueKeysWithValues: ledger.compactMap { entry in
            entry.uploadedFingerprint.map { (entry.day, $0) }
        })
        let current = days.filter { uploaded[$0.day] == $0.fingerprint }
        return ArchiveStatus(
            uploadedDays: current.count,
            pendingDays: days.count - current.count,
            latestUploadedDay: ledger.filter { $0.uploadedAt != nil }.map(\.day).max())
    }

    /// Prunes once an hour: by the day window + a fallback cap of 200k rows
    private func pruneIfDue() {
        guard let store, Date().timeIntervalSince(lastPruneAt) > 3600 else { return }
        lastPruneAt = Date()
        // With archiving on: only delete whole days that are already uploaded (on upload failure,
        // keep past retention rather than lose unarchived records)
        if AuditArchiveSettings.isActive {
            AuditArchive.prune(store: store, cutoff: AuditArchiveSettings.retentionCutoff, maxRows: 200_000)
            return
        }
        if retentionDays > 0 {
            try? store.audit.prune(
                olderThan: Date().addingTimeInterval(-Double(retentionDays) * 86400))
        }
        try? store.audit.prune(keepingLast: 200_000)
    }

    private func emit(_ alert: RiskAlert) {
        DispatchQueue.main.async { [weak self] in self?.onRiskAlert?(alert) }
    }

    private func publish(_ apply: @escaping (AuditService) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            apply(self)
        }
    }

    private static func csvField(_ value: String) -> String {
        // Wrap in quotes and escape inner quotes when the value contains a comma / quote / newline
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
