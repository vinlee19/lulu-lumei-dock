import EurekaIngest
import EurekaInstall
import EurekaKit
import EurekaStore
import SwiftUI

/// Audit tab: security audit log of agent operations.
/// Filters (source / kind / risk only / keyword) + pagination + expand full text + CSV export.
///
/// The skeleton deliberately mirrors the Skills/Memory/Plans/Agents pages (`PlansView.content` is
/// the template):
/// `header + Divider + ScrollView{ overview card / source chips / kind chips / list container }.background(surfaceSecondary)`.
/// Previously this page used none of the shared components in `Styles.swift`: it hand-copied the
/// empty state and search field, source badges were text-only `Color.orange`/`Color.cyan` capsules instead of a real `SourceBadge`, and the
/// source filter was a hardcoded `Picker` — listing only 7 of the 12 sources, which was a missing
/// feature, not just a cosmetic issue.
///
/// ⚠️ This page was promoted from Settings → Audit to a top-level tab and **no longer inherits**
/// the `.toggleStyle(.switch)` / `.controlSize(.small)` / `.font(11.5)` injected by the Settings
/// subtree, so the settings popover must declare all three itself, or control sizes and font sizes
/// jump.
struct AuditView: View {
    @ObservedObject var service: AuditService
    @ObservedObject var installer: InstallerService
    /// The four capture / alert / retention toggles used to live in a card under Settings → Audit;
    /// they are now in the header's gear popover
    @ObservedObject var settings: AppSettings
    /// Only for the "system notifications unavailable" degraded hint (dev build / permission
    /// denied)
    @ObservedObject var notificationService: NotificationService
    /// Data source for the cross-source config consistency card (it holds skills / instructions /
    /// memory library)
    @ObservedObject var skillMemory: SkillMemoryService
    /// MCP entry snapshot (for the same-name-different-meaning drift check; the caller passes the
    /// latest value on every render, and the empty default doesn't affect offscreen rendering)
    var mcpServers: [MCPServerEntry] = []

    /// The log, or the analytics over it
    enum Mode: Hashable {
        case log, analytics
    }

    @State private var mode: Mode
    private let initialDimension: AuditRepo.Dimension
    /// Set by clicking a group in the analytics view (model: "" = unattributed)
    @State private var modelFilter: String?
    @State private var projectFilter: String?
    @State private var sessionFilter: String?
    /// Triage filters: one rule, a minimum level, hits not dealt with yet, a date range
    @State private var ruleFilter: String?
    @State private var minLevel: RiskLevel?
    @State private var unreviewedOnly: Bool
    @State private var dateRange: UsageRangeSelection?
    @State private var showsRangePicker = false
    @State private var showMarkAllConfirm = false
    @State private var showRawExportConfirm = false
    @State private var sourceFilter: AgentSource?
    @State private var kindFilter: ToolKind?
    @State private var riskOnly = false
    @State private var keyword = ""
    @State private var page = 1
    @State private var pageInput = ""
    @State private var expanded: Set<String> = []
    @State private var showSettings = false
    @State private var showRules = false
    @State private var showExportConfirm = false
    @State private var showClearConfirm = false

    private let pageSize = 100

    /// Offscreen rendering / previews only: sets the initial filters (chips / search field change
    /// them during interaction). Follows `PlansView(initialLayout:)` — otherwise the empty state
    /// and the risk-only state can't be rendered automatically for checking.
    init(
        service: AuditService, installer: InstallerService, settings: AppSettings,
        notificationService: NotificationService, skillMemory: SkillMemoryService,
        mcpServers: [MCPServerEntry] = [],
        initialRiskOnly: Bool = false, initialKeyword: String = "",
        initialMode: Mode = .log, initialDimension: AuditRepo.Dimension = .model,
        initialUnreviewedOnly: Bool = false
    ) {
        self._unreviewedOnly = State(initialValue: initialUnreviewedOnly)
        self._mode = State(initialValue: initialMode)
        self.initialDimension = initialDimension
        self._service = ObservedObject(wrappedValue: service)
        self._installer = ObservedObject(wrappedValue: installer)
        self._settings = ObservedObject(wrappedValue: settings)
        self._notificationService = ObservedObject(wrappedValue: notificationService)
        self._skillMemory = ObservedObject(wrappedValue: skillMemory)
        self.mcpServers = mcpServers
        self._riskOnly = State(initialValue: initialRiskOnly)
        self._keyword = State(initialValue: initialKeyword)
    }

    private var query: AuditRepo.Query {
        // Model, project and session are exact filters set from an analytics row or a row's
        // context menu; the keyword box only searches command text and tool names
        let interval = dateRange?.resolve().interval()
        // "Not dealt with" means the hits that raised an alert: high risk and above
        return AuditRepo.Query(
            source: sourceFilter, kind: kindFilter, riskOnly: riskOnly,
            keyword: keyword.trimmingCharacters(in: .whitespaces).isEmpty ? nil : keyword,
            from: interval?.from, to: interval?.to,
            project: projectFilter, model: modelFilter, sessionId: sessionFilter,
            rule: ruleFilter, minLevel: unreviewedOnly ? max(minLevel ?? .high, .high) : minLevel,
            reviewed: unreviewedOnly ? false : nil)
    }

    private var totalPages: Int {
        max(1, (service.total + pageSize - 1) / pageSize)
    }

    private var filtering: Bool {
        sourceFilter != nil || kindFilter != nil || riskOnly
            || modelFilter != nil || projectFilter != nil || sessionFilter != nil
            || ruleFilter != nil || minLevel != nil || unreviewedOnly || dateRange != nil
            || !keyword.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            switch mode {
            case .log:
                content
            case .analytics:
                AuditAnalyticsView(service: service, initialDimension: initialDimension) {
                    dimension, key in
                    show(dimension, key)
                }
            }
        }
        .onAppear {
            installer.refresh()
            notificationService.refresh()
            reload()
        }
        .onChange(of: sourceFilter) { _, _ in resetAndReload() }
        .onChange(of: kindFilter) { _, _ in resetAndReload() }
        .onChange(of: riskOnly) { _, _ in resetAndReload() }
        .onChange(of: keyword) { _, _ in resetAndReload() }
        .onChange(of: modelFilter) { _, _ in resetAndReload() }
        .onChange(of: projectFilter) { _, _ in resetAndReload() }
        .onChange(of: sessionFilter) { _, _ in resetAndReload() }
        .onChange(of: ruleFilter) { _, _ in resetAndReload() }
        .onChange(of: minLevel) { _, _ in resetAndReload() }
        .onChange(of: unreviewedOnly) { _, _ in resetAndReload() }
        .onChange(of: dateRange) { _, _ in resetAndReload() }
        .onChange(of: service.historyRevision) { _, _ in reload() }
        .themedConfirm(
            L10n.text("Export the current filter to Downloads as CSV? Credentials in commands are masked.", zhHans: "把当前筛选结果导出为 CSV 到下载目录？命令里的凭据会打码。"),
            isPresented: $showExportConfirm,
            confirm: L10n.text("Export", zhHans: "导出")
        ) { service.exportCSV(query: query) }
        .themedConfirm(
            L10n.text("Export with the full command text? The file will contain every credential that appears in a command.", zhHans: "导出完整命令原文？文件里会包含命令中出现的所有凭据。"),
            isPresented: $showRawExportConfirm,
            confirm: L10n.text("Export unmasked", zhHans: "导出原文"), destructive: true
        ) { service.exportCSV(query: query, redacted: false) }
        .themedConfirm(
            L10n.format("Mark the %@ risk hits in this filter as dealt with?", zhHans: "把当前筛选里的 %@ 条风险命中标为已处理？", String(service.pendingInFilter)),
            isPresented: $showMarkAllConfirm,
            confirm: L10n.text("Mark all", zhHans: "全部标记")
        ) { service.markAllReviewed(query: query) }
        .themedConfirm(
            L10n.text("Clear all audit data? This cannot be undone.", zhHans: "确认清空全部审计数据？此操作不可撤销。"),
            isPresented: $showClearConfirm,
            confirm: L10n.text("Clear", zhHans: "清空"), destructive: true
        ) { service.clearAll() }
    }

    // MARK: - Header (title 15/bold + search + gear / export / clear / refresh)

    private var header: some View {
        HStack(spacing: 12) {
            Text(L10n.text("Audit", zhHans: "审计")).font(Theme.font.themed(15, .bold))
            ThemedSegmentedPicker(
                selection: $mode, options: [.log, .analytics],
                label: { $0 == .log ? L10n.text("Log", zhHans: "流水") : L10n.text("Analytics", zhHans: "分析") },
                classicWidth: 130)
            if mode == .log {
                SearchField(
                    placeholder: L10n.text("Search commands / paths / tool names", zhHans: "搜索命令 / 文件路径 / 工具名"),
                    text: $keyword, resultCount: service.total)
            }
            Spacer(minLength: 12)
            if let message = service.exportMessage {
                Text(message)
                    .font(Theme.font.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            CardActionButton(icon: "checklist", help: L10n.text("Risk rules: switch rules off, change levels, add your own, allow list", zhHans: "风险规则：开关、等级、自定义规则、白名单")) {
                showRules = true
            }
            .sheet(isPresented: $showRules) {
                AuditRulesView(service: service) { showRules = false }
            }
            CardActionButton(icon: "gearshape", help: L10n.text("Capture and retention", zhHans: "采集与保留策略")) {
                showSettings.toggle()
            }
            .popover(isPresented: $showSettings, arrowEdge: .bottom) { settingsPopover }
            if mode == .log {
                CardActionButton(icon: "calendar", help: L10n.text("Limit the log to a range of days", zhHans: "按日期范围筛选")) {
                    showsRangePicker = true
                }
                .popover(isPresented: $showsRangePicker, arrowEdge: .bottom) {
                    UsageRangePicker(
                        selection: dateRange ?? .default,
                        onApply: { selection in
                            dateRange = selection
                            showsRangePicker = false
                        },
                        onCancel: { showsRangePicker = false })
                }
                CardActionButton(icon: "square.and.arrow.up", help: L10n.text("Export the current filter as CSV", zhHans: "导出当前筛选结果为 CSV")) {
                    showExportConfirm = true
                }
                CardActionButton(icon: "trash", color: Theme.failureRed, help: L10n.text("Clear all audit data", zhHans: "清空全部审计数据")) {
                    showClearConfirm = true
                }
            }
            RefreshButton(help: L10n.text("Reload the audit log", zhHans: "重新读取审计流水")) { reload() }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    /// Capture toggles and retention policy. A popover rather than a `Menu`: there are three
    /// explanatory texts that must stay (privacy scope / heuristic disclaimer / notification
    /// fallback), and NSMenu items truncate long text.
    ///
    /// Not private so `PreviewRenderer` can render it on its own — a popover needs a real window,
    /// so it isn't rasterized when the whole page is rendered offscreen; only rendering this
    /// content view alone lets us check the layout.
    var settingsPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(L10n.text("Record an audit log of agent actions", zhHans: "记录 agent 操作审计流水"), isOn: $settings.auditEnabled)
            Text(L10n.text("Records the full commands agents run and the file paths they read or write, so you can look back later;", zhHans: "记录 agent 执行的完整命令与读写的文件路径，用于事后回溯；")
                + L10n.text(" it does not record command output. Command text is already stored in plain text in local session logs.", zhHans: "不记录任何执行输出内容。命令文本本就明文存于本地会话记录中。"))
                .font(Theme.font.caption)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
            if settings.auditEnabled {
                Divider()
                Toggle(L10n.text("Red card on the island for high-risk and critical actions", zhHans: "高危及以上操作岛内红卡告警"), isOn: $settings.auditRiskAlertsEnabled)
                Toggle(L10n.text("System notification for high-risk and critical actions (visible on the lock screen and other desktops)", zhHans: "高危及以上操作系统通知（锁屏 / 其他桌面可见）"), isOn: $settings.auditSystemNotifyEnabled)
                if let hint = notificationHint, settings.auditSystemNotifyEnabled {
                    Text(hint)
                        .font(Theme.font.caption)
                        .foregroundStyle(Theme.goldFg)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Text(L10n.text("Retention", zhHans: "保留时长"))
                    Spacer(minLength: 8)
                    Picker("", selection: $settings.auditRetentionDays) {
                        Text(L10n.text("30 days", zhHans: "30 天")).tag(30)
                        Text(L10n.text("90 days", zhHans: "90 天")).tag(90)
                        Text(L10n.text("180 days", zhHans: "180 天")).tag(180)
                        Text(L10n.text("365 days", zhHans: "365 天")).tag(365)
                        Text(L10n.text("Forever", zhHans: "永久")).tag(0)
                    }
                    .labelsHidden()
                    .frame(maxWidth: 110)
                }
                Button(L10n.text("Export the current filter unmasked…", zhHans: "导出当前筛选的原文 CSV…")) {
                    showSettings = false
                    showRawExportConfirm = true
                }
                .buttonStyle(.link)
                if settings.auditArchiveEnabled {
                    Text(archiveLine)
                        .font(Theme.font.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(L10n.text("Rules are hints read from the command text (reading a key or .env file is critical; deleting outside the project, running a downloaded script, changing startup items and similar are high risk),", zhHans: "规则是从命令文本得出的启发式提示（读取私钥、.env 等密钥为严重；删除项目之外的路径、执行下载的脚本、改开机自启项等为高危），")
                    + L10n.text(" not a sandbox. Matches are deduped and throttled.", zhHans: "非沙箱拦截；命中会去重节流。"))
                    .font(Theme.font.caption)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        // A top-level tab doesn't inherit the Settings subtree's style injection, so these three
        // lines must be declared here
        .toggleStyle(.themedSwitch)
        .controlSize(.small)
        .font(Theme.font.themed(11.5))
        .padding(Theme.spacing.card)
        .frame(width: 320)
    }

    /// Audit archive status line (shown only when archiving is on)
    private var archiveLine: String {
        guard settings.cloudBackupEnabled else {
            return L10n.text("Audit archive is on, but cloud backup is off: nothing is uploaded, and cleanup follows the retention period.", zhHans: "审计归档已开启，但云端备份未开启：不会上传，清理按原保留时长执行。")
        }
        guard let status = service.archiveStatus else { return L10n.text("Audit archive: waiting for the first backup…", zhHans: "审计归档：等待第一轮备份…") }
        var text = L10n.format("Audit archive: %@ days uploaded", zhHans: "审计归档：已上传 %@ 天", String(status.uploadedDays))
        if let day = status.latestUploadedDay { text += L10n.format(" (latest %@)", zhHans: "（最近 %@）", String(day)) }
        if status.pendingDays > 0 { text += L10n.format(", %@ days waiting to upload", zhHans: "，%@ 天待上传", String(status.pendingDays)) }
        return text + L10n.text(". Only days that have been uploaded are pruned.", zhHans: "。只清理已上传的日期。")
    }

    /// System notification fallback hint: reflects the real authorization state (unavailable in dev
    /// builds / denied / normal)
    private var notificationHint: String? {
        switch notificationService.availability {
        case .unavailableNotBundled:
            return L10n.text("Running in dev mode (swift run): system notifications are unavailable, so only the island red card alerts. They work after you install the .app.", zhHans: "当前为开发模式（swift run）运行，系统通知不可用，仅岛内红卡告警；安装为 .app 后生效。")
        case .denied:
            return L10n.text("System notification permission was denied, so only the island red card alerts. Turn it on in System Settings > Notifications > lulu-lumei-dock.", zhHans: "系统通知权限已被拒绝，仅岛内红卡告警。可在 系统设置 > 通知 > lulu-lumei-dock 中开启。")
        case .authorized, .unknown:
            return nil
        }
    }

    // MARK: - Body

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                statsCard
                // Config consistency sits on the same page as the audit log because both answer the
                // same kind of question: "what state are all my CLI configs actually in". It needs
                // no audit toggle and ignores the filters.
                ConsistencyCard(service: skillMemory, mcpDrifts: ConsistencyChecker.mcpDrifts(mcpServers))
                sourceBar
                kindBar
                if !settings.auditEnabled {
                    captureOffHint
                } else if installer.claudeStatus != .installed {
                    hooksHint
                }
                // A failed DB read used to be published but not rendered — on error the whole page
                // was silently blank, with no way to tell
                if let changedAt = service.rulesChangedExternallyAt {
                    let relaxed = service.rulesState.relaxations
                    noticeCard(
                        icon: "exclamationmark.shield.fill", tint: Theme.failureRed,
                        text: L10n.format(
                            "audit-rules.json was changed outside the app at %@ and the change is in force: %@ rules switched off, %@ allow entries. If that was not you, open the rules and check.",
                            zhHans: "audit-rules.json 在 %@ 被应用外的改动修改，并已生效：关闭了 %@ 条规则，白名单 %@ 条。如果不是你改的，请打开规则核对。",
                            changedAt.formatted(date: .omitted, time: .shortened),
                            String(relaxed.rulesOff), String(relaxed.allow))
                    ) {
                        HStack(spacing: 6) {
                            Button(L10n.text("Rules", zhHans: "查看规则")) { showRules = true }
                            Button(L10n.text("Dismiss", zhHans: "知道了")) {
                                service.rulesChangedExternallyAt = nil
                            }
                        }
                        .controlSize(.small)
                    }
                }
                if service.backfilling {
                    noticeCard(
                        icon: "clock.arrow.circlepath", tint: .secondary,
                        text: L10n.text(
                            "Still reading older history in the background, newest first. New rows appear here as they come in.",
                            zhHans: "正在后台补扫更早的历史记录（从最新的开始），新记录会陆续出现在这里。"))
                }
                if let error = service.lastError {
                    noticeCard(
                        icon: "exclamationmark.octagon.fill", tint: Theme.failureRed,
                        text: error)
                }
                if service.events.isEmpty {
                    EmptyStateView(
                        icon: "checkmark.shield",
                        title: filtering ? L10n.text("Nothing matches this filter", zhHans: "当前筛选无匹配记录") : L10n.text("No audit records yet", zhHans: "暂无审计记录"),
                        hint: filtering
                            ? L10n.text("Try another source or type, or clear the keyword", zhHans: "换个来源 / 类型，或清空关键词")
                            : L10n.text("Commands and file reads or writes show up here. Only the full command and the path are recorded, not the output.", zhHans: "agent 执行命令、读写文件后会出现在这里；只记录命令全文与文件路径，不含执行输出"))
                        .padding(.top, 40)
                } else {
                    KnowledgeListContainer {
                        VStack(spacing: 0) {
                            ForEach(Array(service.events.enumerated()), id: \.element.opId) {
                                index, event in
                                row(event)
                                if index < service.events.count - 1 {
                                    Divider().opacity(0.4).padding(.leading, 50)
                                }
                            }
                            Divider().opacity(0.4)
                            paginationBar
                        }
                    }
                }
            }
            .padding(22)
        }
        .background(Theme.surfaceSecondary)
    }

    // MARK: - Overview card

    private var statsCard: some View {
        StatOverviewCard(
            value: "\(service.total)",
            unit: L10n.text("audit events", zhHans: "审计事件"),
            subtitle: subtitle,
            distributionTitle: L10n.text("By type", zhHans: "类型分布"),
            segments: kindSegments,
            trailingNote: filtering ? L10n.text("Filtered", zhHans: "已筛选") : nil)
    }

    private var subtitle: String {
        let retention = settings.auditRetentionDays == 0
            ? L10n.text("Kept forever", zhHans: "永久保留") : L10n.format("Keep %@ days", zhHans: "保留 %@ 天", String(settings.auditRetentionDays))
        // `riskTotal` is the risk count for the **whole DB** (ignores filters); while filtered it
        // has a different base than the big number next to it, and side by side it reads as "123
        // risky out of 0" → when filtering show only the retention policy and leave the risk count
        // to the risk-only chip.
        guard service.riskTotal > 0, !filtering else { return retention }
        let critical = service.unreviewed[.critical] ?? 0
        let high = service.unreviewed[.high] ?? 0
        guard critical + high > 0 else {
            return L10n.format("Risk %@ · nothing to look at · %@", zhHans: "风险 %@ · 没有待处理 · %@", String(service.riskTotal), String(retention))
        }
        return L10n.format("To look at: %@ critical, %@ high risk · %@", zhHans: "待处理：严重 %@ · 高危 %@ · %@", String(critical), String(high), String(retention))
    }

    /// Kind distribution: top 4 + "other", same approach and color ramp as
    /// `AgentsView.modelSegments`. **Must be capped**: `ToolKind` has 9 cases, and 9 legend items
    /// at the 780pt minimum content width would fold labels like the zhHans "Command" and "16,911"
    /// into vertical one-character columns. Exact counts for all 9 kinds come from the kind chips
    /// below.
    private var kindSegments: [StatOverviewCard.Segment] {
        let shades: [Double] = [1.0, 0.78, 0.6, 0.45]
        var segments: [StatOverviewCard.Segment] = []
        var other = 0
        for (index, entry) in sortedKinds.enumerated() {
            if index < shades.count {
                segments.append(.init(label: entry.key.label, count: entry.value,
                                      color: Theme.brand.opacity(shades[index])))
            } else {
                other += entry.value
            }
        }
        if other > 0 {
            segments.append(.init(label: L10n.text("Other", zhHans: "其他"), count: other, color: Theme.brand.opacity(0.3)))
        }
        return segments
    }

    /// Kinds that have data, most first (chips and distribution share the same order)
    private var sortedKinds: [(key: ToolKind, value: Int)] {
        service.kindCounts.filter { $0.value > 0 }
            .sorted { ($0.value, $0.key.rawValue) > ($1.value, $1.key.rawValue) }
            .map { (key: $0.key, value: $0.value) }
    }

    // MARK: - Filters

    /// Source filter: switched to `SourceFilterBar`, which automatically covers **every source with
    /// data** (the old hardcoded `Picker` missed opencode/antigravity/kimi/gemini/hermes)
    private var sourceBar: some View {
        SourceFilterBar(
            selected: $sourceFilter,
            allLabel: L10n.text("All", zhHans: "全部"), allIcon: "checkmark.shield",
            totalCount: service.sourceCounts.values.reduce(0, +),
            sources: service.sourceCounts.filter { $0.value > 0 }
                .sorted { ($0.value, $0.key.rawValue) > ($1.value, $1.key.rawValue) }
                .map(\.key),
            count: { service.sourceCounts[$0] ?? 0 })
    }

    /// Kind chips + risk only (wrapping flow layout, same visual language as `SourceFilterBar`, one
    /// size smaller)
    private var kindBar: some View {
        FlowLayout(spacing: 8, lineSpacing: 8) {
            kindChip(nil, label: L10n.text("All types", zhHans: "全部类型"), icon: "square.grid.2x2",
                     count: service.kindCounts.values.reduce(0, +))
            ForEach(sortedKinds, id: \.key) { entry in
                kindChip(entry.key, label: entry.key.label, icon: entry.key.icon,
                         count: entry.value)
            }
            riskChip
            pendingChip
            if let rule = ruleFilter {
                scopeChip(
                    icon: "exclamationmark.shield",
                    label: RiskRuleEngine.title(forRule: rule) ?? rule
                ) { ruleFilter = nil }
            }
            if let level = minLevel, !unreviewedOnly {
                scopeChip(
                    icon: "arrow.up.to.line",
                    label: L10n.format("%@ and above", zhHans: "%@及以上", level.label)
                ) { minLevel = nil }
            }
            if let dateRange {
                scopeChip(icon: "calendar", label: UsageRangeText.button(dateRange)) {
                    self.dateRange = nil
                }
            }
            if service.pendingInFilter > 0, riskOnly || unreviewedOnly || ruleFilter != nil || minLevel != nil {
                Button { showMarkAllConfirm = true } label: {
                    Label(L10n.format("Mark %@ as dealt with", zhHans: "把 %@ 条标为已处理", String(service.pendingInFilter)), systemImage: "checkmark.circle")
                        .font(Theme.font.themed(11, .medium))
                        .foregroundStyle(Theme.brandFg)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
            }
            if let model = modelFilter {
                scopeChip(
                    icon: "cpu",
                    label: AuditAnalyticsView.displayName(model, dimension: .model)
                ) { modelFilter = nil }
            }
            if let project = projectFilter {
                scopeChip(
                    icon: "folder",
                    label: AuditAnalyticsView.displayName(project, dimension: .project)
                ) { projectFilter = nil }
            }
            if let session = sessionFilter {
                scopeChip(
                    icon: "bubble.left.and.bubble.right",
                    label: AuditAnalyticsView.displayName(session, dimension: .session)
                ) { sessionFilter = nil }
            }
        }
    }

    /// A filter set from elsewhere (an analytics row, a row's context menu): shown selected, and
    /// clicking it removes it
    private func scopeChip(icon: String, label: String, clear: @escaping () -> Void) -> some View {
        Button(action: clear) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(Theme.font.themed(10, .medium))
                Text(label).font(Theme.font.themed(11, .semibold)).lineLimit(1)
                Image(systemName: "xmark").font(Theme.font.themed(8, .bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Theme.brand))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(L10n.text("Remove this filter", zhHans: "取消这个筛选"))
    }

    /// Switches to the log filtered to one analytics group
    private func show(_ dimension: AuditRepo.Dimension, _ key: String) {
        switch dimension {
        case .model: modelFilter = key
        case .source: sourceFilter = AgentSource(rawValue: key)
        case .project: projectFilter = key.isEmpty ? nil : key
        case .session: sessionFilter = key
        }
        mode = .log
    }

    private func kindChip(
        _ kind: ToolKind?, label: String, icon: String, count: Int
    ) -> some View {
        let isSelected = kindFilter == kind
        return Button {
            kindFilter = (kind != nil && kindFilter == kind) ? nil : kind
        } label: {
            chipLabel(
                icon: icon, label: label, count: count,
                isSelected: isSelected, tint: Theme.brand)
        }
        .buttonStyle(.plain)
    }

    private var riskChip: some View {
        Button { riskOnly.toggle() } label: {
            chipLabel(
                icon: "exclamationmark.shield.fill", label: L10n.text("Risk only", zhHans: "仅风险"),
                count: service.riskTotal, isSelected: riskOnly, tint: Theme.failureRed)
        }
        .buttonStyle(.plain)
        .help(L10n.text("Show only actions that hit a high-risk or warning rule", zhHans: "只看命中高危 / 提醒规则的操作"))
    }

    /// High-risk and critical hits nobody has looked at yet
    private var pendingChip: some View {
        Button { unreviewedOnly.toggle() } label: {
            chipLabel(
                icon: "tray.full.fill", label: L10n.text("To look at", zhHans: "待处理"),
                count: service.unreviewedAlerts, isSelected: unreviewedOnly, tint: Theme.failureRed)
        }
        .buttonStyle(.plain)
        .help(L10n.text("High-risk and critical hits not marked as dealt with", zhHans: "还没标为已处理的高危和严重命中"))
    }

    private func chipLabel(
        icon: String, label: String, count: Int, isSelected: Bool, tint: Color
    ) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(Theme.font.themed(10, .medium))
            Text(label).font(Theme.font.themed(11, isSelected ? .semibold : .medium))
            Text("\(count)")
                .font(Theme.font.themedMono(10, .medium))
                .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.85))
                                            : AnyShapeStyle(.tertiary))
        }
        .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule().fill(isSelected ? AnyShapeStyle(tint) : AnyShapeStyle(Theme.surface)))
        .overlay(
            Capsule().strokeBorder(
                isSelected ? Color.clear : Theme.cardBorder, lineWidth: 0.8))
        .contentShape(Capsule())
    }

    // MARK: - Notice cards (capture off / hooks not installed / DB read failure share one rounded card)

    private var captureOffHint: some View {
        noticeCard(
            icon: "pause.circle.fill", tint: Theme.gold,
            text: L10n.text("Capture is off, so new actions are not recorded (history already stored is still below).", zhHans: "审计采集已关闭，不会再记录新操作（下方仍是已入库的历史）。")
        ) {
            Button(L10n.text("Turn on", zhHans: "开启")) { settings.auditEnabled = true }
                .controlSize(.small)
        }
    }

    /// Claude hooks not installed notice. Used to be a full-width, square-cornered
    /// `Color.orange.opacity(0.08)` rectangle, done nowhere else in the app.
    private var hooksHint: some View {
        noticeCard(
            icon: "exclamationmark.triangle.fill", tint: Theme.gold,
            text: L10n.text("Claude hooks are not installed, so Claude actions are not being audited yet", zhHans: "Claude hooks 未安装，Claude 的操作暂未被审计采集")
                + L10n.text(" (Codex / CodeBuddy / WorkBuddy / Qoder / Cursor / Grok / Qwen are unaffected;", zhHans: "（Codex / CodeBuddy / WorkBuddy / Qoder / Cursor / Grok / Qwen 不受影响；")
                + L10n.text(" Trae also depends on hooks — see Settings → Integrations).", zhHans: "Trae 同样依赖 hooks，见 设置 → 集成）。"),
            // The install / uninstall result must be echoed back: otherwise a refusal (unparseable
            // config / hand-edited path) gives no feedback
            detail: installer.message
        ) {
            // Install Claude hooks only. Never call installAll() — it would also write
            // ~/.codex/config.toml, conjuring up another agent's config file for someone who only
            // uses Claude.
            Button(L10n.text("Install", zhHans: "安装")) { installer.install(.claudeHooks) }
                .controlSize(.small)
        }
    }

    private func noticeCard<Action: View>(
        icon: String, tint: Color, text: String, detail: String? = nil,
        @ViewBuilder action: () -> Action = { EmptyView() }
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(Theme.font.themed(12)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(text)
                    .font(Theme.font.themed(10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail)
                        .font(Theme.font.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            action()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.radius.container, style: .continuous)
                .fill(tint.opacity(0.10)))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radius.container, style: .continuous)
                .strokeBorder(tint.opacity(0.25), lineWidth: 0.5))
    }

    // MARK: - Row (KnowledgeRow: brand-tinted hover + 3pt leading bar + context menu, same as the four knowledge pages)

    @ViewBuilder
    private func row(_ event: AuditEvent) -> some View {
        let isExpanded = expanded.contains(event.opId)
        let isReviewed = event.riskLevel != nil && event.reviewedAt != nil
        KnowledgeRow(onOpen: { toggle(event.opId) }) {
            HStack(alignment: .top, spacing: 10) {
                kindTile(event.kind)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(event.tool)
                            .font(Theme.font.monoSkillName(12, weight: .semibold))
                            .lineLimit(1)
                        SourceBadge(source: event.source, size: 12)
                        if let level = event.riskLevel {
                            TagChip(
                                // Only the rule id is stored; the title comes from the rules in force
                                event.riskRule.flatMap(RiskRuleEngine.title(forRule:)) ?? level.label,
                                tint: Theme.riskColor(level))
                        }
                        if isReviewed {
                            Image(systemName: "checkmark.circle.fill")
                                .font(Theme.font.themed(10))
                                .foregroundStyle(Theme.enabledGreen)
                                .help(L10n.text("Dealt with", zhHans: "已处理"))
                        }
                        if event.isError {
                            TagChip(
                                event.exitCode.map { L10n.format("Exit %@", zhHans: "退出码 %@", String($0)) } ?? L10n.text("Failed", zhHans: "失败"),
                                tint: Theme.failureRed)
                        }
                        // cwd was always stored but never shown, wasted
                        if let project = projectName(event.cwd) {
                            TagChip(project, neutral: true)
                        }
                        if let model = event.model, !model.isEmpty {
                            TagChip(model, neutral: true)
                        }
                        Spacer(minLength: 0)
                    }
                    Text(isExpanded ? event.detail : firstLine(event.detail))
                        .font(Theme.font.monoSkillName(10.5, weight: .regular))
                        .foregroundStyle(.primary)
                        .lineLimit(isExpanded ? nil : 1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        // The expanded state must lock its vertical intrinsic height, or multi-line
                        // commands get squashed back to one line (the old version had this line
                        // too)
                        .fixedSize(horizontal: false, vertical: isExpanded)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text(event.timestamp, format: .dateTime.month().day().hour().minute())
                    .font(Theme.font.themedMono(10))
                    .foregroundStyle(.tertiary)
                    .fixedSize()
            }
            // A hit that was dealt with steps back
            .opacity(isReviewed ? 0.55 : 1)
        } menu: {
            if event.riskLevel != nil {
                Button(isReviewed ? L10n.text("Mark as not dealt with", zhHans: "标为未处理") : L10n.text("Mark as dealt with", zhHans: "标为已处理")) {
                    service.setReviewed(event, reviewed: !isReviewed)
                }
                if let rule = event.riskRule {
                    Button(L10n.text("Only this rule", zhHans: "只看这条规则")) { ruleFilter = rule }
                    // Not offered for a session started in the home directory or `/`: the entry
                    // would cover every session. The full path is shown, since it is the scope.
                    if let cwd = event.cwd, RiskRulesConfig.isProjectDirectory(cwd),
                       RiskRuleEngine.current.rule(id: rule)?.isProtected != true {
                        Button(L10n.format("Stop flagging this rule in %@", zhHans: "以后在 %@ 里忽略这条规则", (cwd as NSString).abbreviatingWithTildeInPath)) {
                            service.ignore(rule: rule, inProject: cwd)
                        }
                    }
                }
                if let level = event.riskLevel {
                    Button(L10n.format("Only %@ and above", zhHans: "只看%@及以上", level.label)) { minLevel = level }
                }
                Divider()
            }
            Button(L10n.text("Open the session", zhHans: "打开会话")) {
                NotificationCenter.default.post(name: .eurekaRevealSession, object: event.sessionId)
            }
            Button(isExpanded ? L10n.text("Collapse", zhHans: "收起") : L10n.text("Expand", zhHans: "展开全文")) { toggle(event.opId) }
            Button(L10n.text("Copy full arguments", zhHans: "复制参数全文")) { copy(event.detail) }
            if let cwd = event.cwd, !cwd.isEmpty {
                Button(L10n.text("Copy working directory", zhHans: "复制工作目录")) { copy(cwd) }
            }
            Divider()
            Button(L10n.text("Only this session", zhHans: "只看这个会话")) { sessionFilter = event.sessionId }
            if let cwd = event.cwd, !cwd.isEmpty {
                Button(L10n.text("Only this project", zhHans: "只看这个项目")) { projectFilter = cwd }
            }
            if let model = event.model, !model.isEmpty {
                Button(L10n.format("Only %@", zhHans: "只看 %@", model)) { modelFilter = model }
            }
            Button(L10n.format("Only %@", zhHans: "只看 %@", String(event.source.displayName))) { sourceFilter = event.source }
            Button(L10n.format("Only “%@”", zhHans: "只看「%@」", String(event.kind.label))) { kindFilter = event.kind }
        }
    }

    /// Kind icon tile: reuses `TileSpec` + `ToolKind.icon`, positioned like `SourceLogoTile` on the
    /// four knowledge pages
    private func kindTile(_ kind: ToolKind) -> some View {
        RoundedRectangle(cornerRadius: TileSpec.radius(28), style: .continuous)
            .fill(TileSpec.fill(Theme.brand))
            .frame(width: 28, height: 28)
            .overlay(
                RoundedRectangle(cornerRadius: TileSpec.radius(28), style: .continuous)
                    .strokeBorder(TileSpec.border(Theme.brand), lineWidth: 0.5))
            .overlay(
                Image(systemName: kind.icon)
                    .font(Theme.font.themed(12, .medium))
                    .foregroundStyle(Theme.brandFg))
            .help(kind.label)
    }

    // MARK: - Pagination (after UsageDashboardView.paginationBar, including the previously missing "Go to")

    private var paginationBar: some View {
        HStack(spacing: 8) {
            Text(L10n.format("%@ total", zhHans: "共 %@ 条", String(service.total)))
                .font(Theme.font.themedMono(10))
                .foregroundStyle(.tertiary)
            // Same as subtitle: the whole-DB risk count and the filtered "N total" have different
            // bases, so don't show them side by side
            if service.riskTotal > 0, !filtering {
                Text(L10n.format("· Risk %@", zhHans: "· 风险 %@", String(service.riskTotal)))
                    .font(Theme.font.themedMono(10))
                    .foregroundStyle(Theme.failureRed)
            }
            Spacer()
            Button { goTo(page - 1) } label: {
                Image(systemName: "chevron.left").font(Theme.font.themed(9))
            }
            .buttonStyle(.borderless)
            .disabled(page <= 1)
            Text("\(page) / \(totalPages)")
                .font(Theme.font.themedMono(10))
                .foregroundStyle(.secondary)
            Button { goTo(page + 1) } label: {
                Image(systemName: "chevron.right").font(Theme.font.themed(9))
            }
            .buttonStyle(.borderless)
            .disabled(page >= totalPages)
            Text(L10n.text("Go to", zhHans: "跳至")).font(Theme.font.themed(10)).foregroundStyle(.tertiary)
            TextField("", text: $pageInput)
                .textFieldStyle(.roundedBorder)
                .frame(width: 40)
                .font(Theme.font.themedMono(10))
                .multilineTextAlignment(.center)
                .onSubmit {
                    if let target = Int(pageInput.trimmingCharacters(in: .whitespaces)) {
                        goTo(target)
                    }
                    pageInput = ""
                }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    // MARK: - Helpers

    private func toggle(_ opId: String) {
        if expanded.contains(opId) { expanded.remove(opId) } else { expanded.insert(opId) }
    }

    private func goTo(_ target: Int) {
        page = min(max(1, target), totalPages)
        reload()
    }

    private func reload() {
        service.load(query: query, page: page, pageSize: pageSize)
    }

    private func resetAndReload() {
        page = 1
        expanded.removeAll()
        reload()
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func firstLine(_ text: String) -> String {
        guard !text.isEmpty else { return "—" }
        return text.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? text
    }

    /// cwd → project name (the last path component is enough; not worth pulling in EurekaUsage's
    /// ProjectResolver for a display string)
    private func projectName(_ cwd: String?) -> String? {
        guard let cwd, !cwd.isEmpty else { return nil }
        let name = URL(fileURLWithPath: cwd).lastPathComponent
        return name.isEmpty || name == "/" ? nil : name
    }
}
