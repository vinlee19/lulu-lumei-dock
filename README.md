# lulu-lumei-dock ✦

**English** · [中文](README.zh-CN.md)

**A macOS menu-bar "Dynamic Island" for your local AI coding agents.**

Surfaces live task activity, a ccusage-accurate usage ledger, subscription rate‑limit
gauges, session/skill/agent/memory management, an audit trail and cloud backup — for
**Claude Code · Codex CLI · OpenCode · Grok · Antigravity · Kimi Code · Gemini CLI · Qwen Code · Hermes Agent · CodeBuddy · WorkBuddy · Qoder · Cursor · Trae · ZCode**, all in one overlay.

`Swift 5.10 + SwiftPM` · `Sparkle is the only third‑party dependency` · `all data stays local`
· builds with Command Line Tools (no full Xcode needed)

> **About the name** — the project (this repo) is **lulu-lumei-dock**. It is built on the internal
> **Eureka** codebase, so the Swift module names (`EurekaKit`, …), the bundle identifier
> (`com.vinlee.eureka`) and the on‑disk data directory (`~/Library/Application Support/Eureka/`) keep the
> `Eureka` name for compatibility. Renaming those would break the relay stable path and existing installs,
> so they are intentionally left as‑is.

<p align="center">
  <img src="docs/images/eureka-demo-en.gif" alt="lulu-lumei-dock feature tour" width="720">
</p>

|  |  |
|---|---|
| ![compact](docs/images/island-compact.png) | ![finished](docs/images/island-finished.png) |
| **Running** — source badge (✳ Claude / ⌨ Codex) + count + timer | **Finished** — duration / session / project / source |
| ![tasklist](docs/images/island-tasklist.png) | ![wellness](docs/images/island-wellness.png) |
| **Task list** — current tool / ctx% / idle sessions | **Wellness** — a gentle nudge after long vibe‑coding |

## Install

**Homebrew (recommended)**

```bash
brew tap vinlee19/tap
brew install --cask lulu-lumei-dock
```

**Manual** — download the latest `.zip` from [Releases](https://github.com/vinlee19/lulu-lumei-dock/releases), unzip `lulu-lumei-dock.app` into `/Applications`.

Starting with `v0.1.5`, installed apps can check for signed updates in **Settings → About**. `v0.1.4`
and earlier need one final manual/Homebrew upgrade before in-app updates become available.

**First launch:** the app is **ad‑hoc signed** (not Apple‑notarized), so Gatekeeper may block it. Either right‑click the app → **Open** → **Open**, or run:

```bash
xattr -dr com.apple.quarantine /Applications/lulu-lumei-dock.app
```

> The installed bundle is `lulu-lumei-dock.app` and data lives in `~/Library/Application Support/Eureka/` (the internal name stays `Eureka` for compatibility). Building from source? See [Development](#development).

## Language

The interface is **English by default**. Switch to 简体中文 in **Settings → General → Language**.
The choice is saved on this Mac and applies immediately, including the menu bar menus and the island.
Nothing is sent off the machine.

## What is this?

`lulu-lumei-dock` is a native macOS menu‑bar app that watches the local logs of your AI coding
agents and turns them into a live **Dynamic Island** overlay near the notch, plus a full panel
with usage analytics, rate limits, and management for sessions, skills, agents and memory.

It works with fifteen agents out of the box — **Claude Code, Codex CLI, OpenCode, Grok,
Antigravity, Kimi Code, Gemini CLI, Qwen Code, Hermes Agent, CodeBuddy, WorkBuddy, Qoder, Cursor, Trae, and ZCode** — and needs **no network** for its core features: everything is
derived by reading local transcript / rollout / session / database files. The updater checks this repository's GitHub
Releases feed by default (disable it in Settings → About); the Claude subscription rate-limit gauge is the
other network feature and remains opt-in/off by default.

It also works **without installing any hooks** — transcript/rollout watchers are the fallback, so
sessions opened before hooks were installed are still visible. The one exception is **Trae**, whose
session database is encrypted and which writes no transcript: hooks are its only live channel (and
Trae itself gates hooks per account — see the Trae footnote under [Supported agents](#supported-agents)).

## Features

**Dynamic Island notifications**
- A compact capsule pins to the top while sessions are open (fuses with the notch, or drag it
  anywhere and it snaps back to center): running sources light up, sources with only idle sessions
  stay dimmed, and the island hides only when no session is open and nothing finished is unread.
  Fused with the notch, each side of the capsule is only as wide as what it shows (an empty side
  stays at the notch), so it covers as little of the menu bar and its status items as it can.
- Every card auto‑dismisses back to the capsule (hover to pause): finished / errored / interrupted
  after the configured delay (6s by default, 3–15s in Settings), waiting‑for‑permission / input after
  that plus 4s — long enough to read, short enough to stop owning your screen. Nothing is lost when a
  waiting card collapses: the capsule stays amber, the task list still shows what it's waiting for, and
  the system notification remains in Notification Center.
- Sound alerts (on by default): each card type — finished, failed, interrupted, waiting for
  permission, waiting for input, island question — plays its own macOS alert sound, picked per type
  in Settings (sounds dropped into `~/Library/Sounds` show up too). No card, no sound; several events
  within 1.5s ring once, and a more urgent one cuts in.
- Multi‑task merged counts, queued finished cards shown one by one, click the capsule to expand the
  task list (current tool, context usage `ctx%`, idle sessions).
- Toggle time display: elapsed duration ↔ the session's original start time (resolved across resume
  chains to the true creation moment).
- Unified per‑source brand marks across the whole island (Claude star, Codex pinwheel, Grok slash,
  opencode terminal, Antigravity chevrons) — one per supported agent.

**Menu bar** — e.g. `▶2 · 37%`: active task count + the max of your subscription limits (Codex 5h /
Grok weekly / Claude / Antigravity), colored 60% amber / 85% red, with a tooltip breakdown.

**Sessions** — one browser for every agent's past and running sessions: search by title, project or
id, filter by agent and time range, sort by activity / size / duration / project, and open any
session to read its prompts, replies, thinking and per-turn tool activity, with its cost and context
usage. Sessions where nothing was asked and nothing was answered (opened and closed without a word)
are left out; prompt-only (interrupted) and reply-only (subagent) sessions stay. Codex compresses a
closed session's rollout to `.jsonl.zst`, which is decoded in-app (no zstd install needed).
Antigravity conversations from both the `agy` CLI and the IDE are listed under Antigravity's own
titles.

**Usage ledger** (0.00% diff vs. `ccusage`) — today / this week / this month / custom range, broken
down by source, model, project (grouped to repo root) and session; estimated cost (with separate
cache pricing, resolved from the LiteLLM + models.dev public price catalogs — refreshed daily, with a
local cache and a bundled snapshot as offline fallback; subscription plans such as Kimi Code or GLM
Coding Plan are shown at their pay-as-you-go API-equivalent price); a day/hour trend chart; a weekday×hour activity heatmap; and a
**skills / plugins** tab counting `skill` / `mcp` / `agent` / `command` / `tool` invocations. Export
the last 30 days to CSV.

**Skills** — browse, create, edit, and enable/disable skills across every tool that has them.
Enable/disable is non‑destructive: the skill folder is moved to a sibling `*.eureka-disabled`
directory — except for Hermes, where the app instead edits `skills.disabled` in
`~/.hermes/config.yaml`, because moving the folder would break Hermes' bundled‑skill checksum
accounting (so no `*.eureka-disabled` directory appears for Hermes skills). Plus a
dedicated **usage‑analytics** view (list ↔ stats toggle):
- Three rankings: **recently used / most used / longest unused**, each with last‑active time and
  cumulative count.
- Every list row shows its **last‑active** time.
- A **detail page** per skill: description, a cross‑tool **configuration matrix** (which of
  Claude/Codex/Grok/Antigravity/opencode has it, and whether it is user‑authored or tool‑bundled,
  shown as brand logos), and invocation stats — **count, trigger‑time tokens, and a daily trend**.
- Note on data: per‑skill invocation data is only recoverable for **Claude** (its transcript records
  `Skill` calls with usage on the same record). Trigger‑time tokens ≈ the context size at the moment
  of invocation, not the skill's full execution cost — this is labeled in the UI.

**Memory** — what the agents *wrote down themselves*, across tools, with in‑app markdown preview +
edit (atomic save with timestamped backup). Persistent **instructions** you wrote for them
(`CLAUDE.md` / `AGENTS.md` / …) live on their own tab — see **Instructions** below; keeping both in one
number made "how much memory is there" meaningless.
- Note on Codex: it has **no per‑project memory** — one global git repo at `~/.codex/memories` whose
  three top‑level files form a pipeline (`raw_memories.md` → `MEMORY.md` → `memory_summary.md`), with
  project attribution written *inside* (`applies_to: cwd=…`). Its sibling directories are deliberately
  **not** memories: `rollout_summaries/` are per‑session summaries, `extensions/` is meta‑instruction,
  and `skills/` holds an actual skill (indexed as a skill).
- **Memory libraries** — Claude (and Qwen) keep agent‑written memories in
  `projects/<encoded>/memory/`: one `MEMORY.md` index plus one file per fact. Each library folds into
  a single row (entry count, size, how many origin sessions are still openable) and opens into its own
  page with type filters. Counts include library entries — the page total is the real file count, not
  just the handful of global files.
- **Memory graph** — a third layout next to list/icons. Entries sit in swimlanes by
  `metadata.type`, `[[wiki links]]` between them are drawn as edges, and each memory links to the
  **session that wrote it** — click that node to jump straight to the session page. Links that resolve
  to nothing and origin sessions whose transcript is gone are counted in the legend rather than
  silently dropped. Memory detail pages carry the same graph scoped to one hop.

**Instructions** — the persistent rules *you* wrote for the agents: `CLAUDE.md`, Claude's modular
rules in `~/.claude/rules/**/*.md` and `<repo>/.claude/rules/**/*.md` (discovered recursively,
symlinked shared rule directories included), `AGENTS.md` (with `AGENTS.override.md` precedence),
`GEMINI.md`, `QWEN.md`, `<repo>/.cursor/rules/*.mdc`, and Hermes' `SOUL.md`. Same
browse/preview/edit workflow as Memory, with its own count and global-vs-project breakdown.

**Agent** — manage agent / subagent definitions across tools, mirroring the skills workflow.

**Plans** — browse and manage agent plan documents.

**Prompts** — every question you have asked any agent, extracted from the session transcripts of
the 14 readable sources (Trae's encrypted database is out of reach) into
one browsable, searchable library. Extraction is incremental; favorites, tags, use counts and
removals are yours and survive re‑extraction. The tab is built around reuse, not logging:
- **Three sections**: 收藏 (your curated assets) → 高频重复 (clusters of the same ask, with ×N and
  cross‑project badges — prime candidates for a skill) → 最近. Noise (`<command-name>` echoes, bare
  slash commands), one‑word filler and long pastes are folded behind a "显示全部" toggle; search
  always sees everything.
- **Actions**: copy; **launch a new session** in Terminal with the prompt (Claude and Codex only —
  it runs `claude '<prompt>'` in the original working directory, so the agent starts working right
  away); **graduate** a prompt into a skill (`SKILL.md`, any source) or into a persistent
  instruction — a section appended, with a backup, to the file the agent loads every session:
  `~/.claude/CLAUDE.md` for Claude, `~/.codex/AGENTS.md` (or `AGENTS.override.md` when that exists)
  for Codex; jump back to the exact message in its session.
- **Evaluation by consequences**: each prompt is graded on what happened afterwards, not on its
  wording — the tool trajectory of the turn it triggered (explore‑heavy, re‑reads, rework, retries,
  file churn, clarification questions), whether your *next* prompt was a correction ("不对 / 重来 /
  revert…") or a struggling reformulation, and whether the turn ended in an API error. No composite
  score: three tiers with the evidence and a concrete suggestion — a dot on the row only when
  flagged, an "实际效果" card in the detail page, a "最费劲" sort, and "N 次费劲" badges on
  repeated asks. Depth degrades per source: full diagnostics for Claude / Codex / Qoder, step
  counts for the other transcript sources, follow‑up signals only for Gemini / Grok.
- Prompts also show up in the ⌘K palette and in the weekly report (提问 count, most‑reused prompts).

**Limits** — subscription rate‑limit gauges:
- **Codex** and **Grok** read a local snapshot (Codex from the newest rollout's `rate_limits`; Grok
  from `~/.grok/logs/unified.jsonl` billing entries) — **zero network**, hidden when unavailable.
- **Antigravity** shows the weekly / 5-hour quotas per model group by running `agy`'s own `/usage`
  (~5 s, no model turn; agy fetches them online and never writes them to disk); **OpenCode Go**
  shows its allowance by asking an already-running opencode service (`opencode api`; the daemon is
  never started for it). Both run only when the Limits page opens or is refreshed, never on a timer.
  The Antigravity card is **off by default**: Google's FAQ says wrapping `agy -p` in third-party
  apps is not supported on consumer plans and its Terms allow suspending the account, so you turn it
  on yourself on the Limits page (the "Account risk" badge explains why).
  WorkBuddy shows the per-model quota its server writes into transcripts (free models only).
- **Claude** is opt‑in (off by default) and uses an unofficial endpoint; any failure hides the whole
  block. Enabling it prompts a one‑time Keychain authorization (choose "Always Allow").

**Audit** — an append‑only trail of agent tool calls (full commands / file paths, no output bodies),
with risk flagging in three levels. Rules read the parsed command rather than its raw text: reading
a private key, a `.env` file, cloud or agent credentials, the keychain or the environment is
**critical**; deleting outside the project, running a downloaded script, a credential written out in
a command, destructive SQL, changing startup items or an agent's own configuration are **high**
(both raise an island card and, if enabled, a system notification with credentials masked);
pushes to main, merges, cluster and cloud changes, uploads and message-sending MCP tools are
**notices**. Every rule can be switched off or moved to another level, you can add your own rules
and an allow list (the rules panel, or `audit-rules.json` by hand), and stored history is
re-evaluated when the rules change. Hits can be marked as dealt with (the sidebar counts the
high-risk and critical ones still waiting). An **Analytics** view groups the log by model, source, project or session — the mix
of commands, edits, reads and MCP calls, rule hits and failures per group — with a daily chart and
rankings of commands, MCP tools, hosts and directories. Covers Claude Code and Trae (hook channel), Codex (rollout scanner), CodeBuddy,
WorkBuddy, Qoder, Grok and Qwen (transcript scanners) and Cursor (SQLite scanner).

**Backup** — optional cloud backup of your local data to an S3‑compatible bucket (SigV4 signed).
Optionally also archives the audit trail as daily **Parquet** files
(`<prefix>/<host>/eureka/audit/dt=YYYY-MM-DD/`), with credentials redacted before upload, so it can be
queried with Athena / Trino / DuckDB (templates in `Scripts/analytics/`). With archiving on, local
retention only deletes days that have been confirmed uploaded.

**Signed in-app updates** — checks once per installed-app launch by default, then lets you explicitly
approve download/install in Sparkle's standard UI. Automatic download and unattended installation stay off.

**Health & wellness** — a data‑health dashboard shows heartbeat / output / failure status of every
data source (a stalled poller turns red), plus gentle wellness cards after long continuous activity,
many concurrent sessions, or late‑night runs.

## Supported agents

| Agent | Live tasks | Usage/tokens | Rate limits | Sessions | Skills / Memory / Agents |
|---|---|---|---|---|---|
| **Claude Code** | ✅ | ✅ | ✅ (opt‑in) | ✅ | ✅ |
| **Codex CLI** | ✅ | ✅ | ✅ (local) | ✅ | ✅ |
| **opencode** | ✅ | ✅ | ✅ (OpenCode Go) | ✅ | ✅ |
| **Grok** | ✅ | ✅ (self‑reported cost)¹ | ✅ (local) | ✅ | ✅ |
| **Antigravity** | ✅ | ✅ (experimental)¹ | ✅ (via `agy`) | ✅¹ | ✅ |
| **Kimi Code** | ✅ | ✅ | — | ✅ | ✅ (skills) |
| **Gemini CLI** | ✅ | ✅ | — | ✅ | ✅ (skills/memory) |
| **Qwen Code** | ✅ | ✅ | — | ✅ | ✅ (skills/memory) |
| **Hermes Agent** | ✅² | ✅ | — | ✅ | ✅ (skills/memory/plans) |
| **CodeBuddy** | ✅ | ✅ | — | ✅ | ✅ (memory) |
| **WorkBuddy** | ✅⁷ | ✅⁷ | ✅ (local, free models)⁷ | ✅⁷ | ✅ (skills/memory/rules/agents/plans)⁷ |
| **Qoder** | ✅ | —³ | — | ✅ | ✅ (memory/plans) |
| **Cursor** | ✅⁴ | ✅ (no cost)⁴ | — | ✅ | ✅ |
| **Trae** | hooks only⁵ | —⁵ | — | ✅ (from memory)⁵ | ✅ (skills/memory/rules/plans) |
| **ZCode** | ✅⁶ | ✅⁶ | — | ✅⁶ | ✅ (skills)⁶ |

¹ Grok (1.0.4x+) writes each turn's per-model usage to `updates.jsonl` (`turn_completed`), including
its own cost in `costUsdTicks`; that self-reported cost is used as-is, because Grok's `*-build` models
have no entry in the public price catalogs. Antigravity's conversation databases are undocumented
protobuf; an opt-in experimental toggle (Limits panel) decodes per-call token usage from each `agy`
conversation database's `gen_metadata` table. Off by default; anything that fails to decode is simply
hidden. Its readable text comes from elsewhere: `agy` writes a per-step transcript to
`brain/<id>/.system_generated/logs/transcript_full.jsonl` (prompts, replies, tool calls, errors), and
both `agy` and the Antigravity IDE keep a `conversation_summaries.db` with every conversation's title
and a search index of its text. IDE conversations (`~/.gemini/antigravity/conversations/*.pb`) are
encrypted and get no transcript, so they show prompts and replies only (no tool activity or times)
and have no usage. `~/.gemini/antigravity-ide` and `~/.gemini/antigravity-backup` are older copies of
the IDE directory and are not read. Antigravity's weekly / 5-hour quotas are not on disk at all;
the rate-limit card runs `agy`'s `/usage` to get them, once you turn it on.
Kimi Code has no local rate‑limit snapshot and no global memory / on‑disk agent-definition
convention, so those columns are skipped for it. Gemini CLI has no local rate-limit snapshot
or agent-definition convention either; its `~/.gemini/skills` directory is shared with
Antigravity and is attributed to Gemini.

² Hermes Agent keeps sessions, messages, tokens and cost in a single SQLite database
(`~/.hermes/state.db`) rather than per-session transcript files, so it is read through a
read-only SQLite reader. Live island cards come from polling that database — its shell hooks
run synchronously on the agent's own thread and need interactive consent, so they are not
installed. One consequence: Hermes cannot report "waiting for permission". A session that was
already running when the app launches produces no card at launch, and none at all for as long as
it makes no progress; if it is genuinely still working, it surfaces on its next progress tick.
Hermes only writes `ended_at` on a clean exit, so pre-existing open rows are treated as closed at
first scan instead of being replayed as a wall of phantom cards.
Full-text search and session deletion are skipped for the same reason as opencode: every
session shares one database file. Hermes has no named subagent definitions, so the Agents page
is empty for it.

³ Qoder's CN backend reports zero token usage in its local logs, so no usage ledger is
surfaced for it — sessions, live tasks, plans and memory work normally. CodeBuddy carries
per-request tokens on its transcript `function_call` lines, which the usage scanner tails. The
CodeBuddy row is the standalone CodeBuddy Code CLI (`~/.codebuddy/projects`); WorkBuddy runs the same
engine with `~/.workbuddy` as its home, so WorkBuddy's turns are counted under WorkBuddy, and a Mac
that only uses WorkBuddy has no CodeBuddy usage or sessions (its `~/.codebuddy/logs` memory-watch
files come from WorkBuddy's embedded engine).

⁴ Cursor is an IDE, not a CLI: it has no hooks and no transcript files. Everything —
sessions, messages, tool calls, context% and tokens — lives in one SQLite database
(`~/Library/Application Support/Cursor/User/globalStorage/state.vscdb`), read read-only and
polled every 2s for live cards. Since 3.13.10 Cursor *also* writes a Claude-style JSONL per turn
under `~/.cursor/projects/<slug>/agent-transcripts/`, which is tailed as a second channel purely
for its explicit `turn_ended` marker; it has no tokens/ctx%/todos and no historical coverage, so
the database stays authoritative. Which channel owns a turn's start/finish events is decided at
turn start and never revisited, so a turn is never reported twice or left hanging. Working directories are resolved through
`workspaceStorage/<id>/workspace.json`; conversations whose workspace no longer exists list
without one. Cursor records only `{inputTokens, outputTokens}` per turn with **no cache
breakdown**, and `inputTokens` is the whole re-sent context, so the scanner attributes it by
adjacent difference (the same approach as the Codex scanner) — fresh input per session then
sums to the final context size instead of ~5× it. Cursor bills per request on a subscription
and reports `default` as the model for many turns, so every `cursor/*` model is marked
`unknown` in the price table: **tokens are counted, cost is always $0**. No local rate-limit
snapshot (quota is only visible on the website and in-IDE).

Cursor's knowledge surfaces do not live where the other agents' do, so they are worth spelling
out (conventions taken from Cursor's own built-in `create-skill` / `create-rule` /
`create-subagent` skills):
- **Skills** — `~/.cursor/skills/<name>/SKILL.md` and `<repo>/.cursor/skills/…`, same layout as
  Claude. `~/.cursor/skills-cursor/` is Cursor's own bundled set and is indexed read-only
  (its `create-skill` skill explicitly forbids writing there).
- **Memory** — Cursor has no global memory *file*; the server-side "Memories" feature only
  leaves a toggle on disk. Its local equivalent is project rules,
  `<repo>/.cursor/rules/*.mdc`, which are indexed as project-scoped memory.
- **Agents** — `~/.cursor/agents/*.md` and `<repo>/.cursor/agents/*.md`, YAML frontmatter plus
  a system-prompt body, structurally identical to Claude's.
- **Plans** — no `plans/` directory; the plan is the `todos` array inside each conversation,
  written by the `todo_write` tool, materialized into markdown checklists exactly like Codex's
  `update_plan` calls. Full-text search and session deletion are skipped for the
same reason as opencode/Hermes: every session shares one database file. That database also
holds `cursorAuth/*` tokens, so it is **never** included in backup — only `~/.cursor/skills` is.

⁵ Trae is an IDE too, and it ships as **two independent installs** that Eureka merges into one
source: Trae CN (`~/.trae-cn` + `~/Library/Application Support/Trae CN`) and international Trae
(`~/.trae` + `.../Trae`). They are not symmetric — only CN has hooks and a memory library.

Its session database (`ModularData/ai-agent/database.db`) is **SQLCipher-encrypted** (16-byte
random salt header; `sqlite3` refuses it), and Trae writes no plaintext transcript anywhere. So:
**no message bodies, no token accounting, no cost, no rate limits** — those columns are blank on
purpose, not pending. Two consequences worth knowing before you enable it:

- **Live cards need hooks, and Trae gates hooks per account.** Trae CN implements a
  Claude-Code-compatible hook runtime (same `hook_event_name` / `session_id` / `cwd` /
  `tool_input` stdin payload, same `hookSpecificOutput` / `permissionDecision` output contract),
  so Eureka installs `eureka-relay trae-hook` into `~/.trae-cn/hooks.json` from
  Settings → Integrations — opt-in, marker-scoped, and backed up first like every other hook
  edit. **But whether hooks run at all is a server-side flag**
  (`dynamicConfig.iCubeApp.hooks.enable`, or a ByteDance-scope account): with it off, Trae never
  even reads the config file, so the integration is inert. If Trae's own Settings shows a
  **Hooks** page, the feature is open for your account; if it doesn't, installing this does
  nothing. Without working hooks Trae still shows up in the knowledge surfaces and the session
  browser, but **never on the island** — it is the one agent with no transcript fallback. Trae
  has no permission-request hook event either, so "waiting for permission" is never reported
  for it.
- **Sessions come from the memory library.** `memory/projects/<encoded>/<YYYYMMDD>/topics.md`
  carries a per-session narrative summary with its session id and timestamp, which is where the
  session list's titles and times come from. That summary is generated **asynchronously**, so it
  lags, and it is empty entirely if you turned Trae's memory feature off.

Knowledge surfaces: skills at `<dataFolder>/{skills,builtin_skills,builtin/global/skills}` and
`<repo>/.trae/skills` (standard `SKILL.md` frontmatter); memory at `~/.trae-cn/memory/`
(`user_profile.md`, per-project `project_memory.md`, per-day `topics.md`); user-written rules —
`user_rules.md`, `user_rules/*.md` and `<repo>/.trae/rules/*.md` — indexed as **instructions**,
never mixed into the memory count; plans at `<repo>/.trae/documents/plan_*.md`, indexed in place
like Hermes rather than materialized. Backup is a strict whitelist of exactly those three kinds of
markdown: `~/.trae-cn` itself is never walked, because `trae-jwt-token` is a JWT and `mcp.json`
can hold API keys. Slash commands (`<dataFolder>/commands`) are not indexed — no agent's are.

⁶ ZCode (Z.ai's coding agent) ships as a desktop app whose CLI keeps everything under
`~/.zcode/cli`: sessions and messages in one SQLite database (`db/db.sqlite`, same schema family
as opencode, read-only), and a per-session append-only model-IO stream
(`rollout/model-io-sess_<id>.jsonl`) that carries per-request usage — that stream is tailed for
live cards and token accounting, subagent streams included. Costs are the API-equivalent price of
the GLM model from the public catalogs (ZCode itself is plan-based, so this is not what you are billed).
Sessions live in the shared database, so per-session deletion and full-text search are skipped
like opencode. Context-window percentages use the per-model `limit.context` from `~/.zcode/v2/config.json`
(ZCode's own model catalog). Skills live in the shared `~/.agents/skills` (SKILL.md, same
layout as Claude).
Backup is a strict whitelist of `cli/rollout`, `cli/agents` and `~/.agents/skills`:
`~/.zcode/v2` (credentials) and the session database itself are **never** included.

⁷ WorkBuddy (Tencent's desktop agent) runs the CodeBuddy Code engine inside the app and keeps
everything under `~/.workbuddy`, so it is read like CodeBuddy with its own rules for where a turn
ends and which lines are prompts. **No hooks are installed**: WorkBuddy blocks a tool call when a
hook command is missing or fails, so a leftover entry could break it. Live cards come from the
transcripts, its audit log (permission prompts) and its own database (titles, context window).
**Scheduled automation runs are not shown anywhere** — not on the island, in history, sessions,
search, audit or plans — but their tokens are counted. Rate limits show the per-model quota
WorkBuddy's server writes into transcripts (free models only); the credit balance stays in the
app. The open-session button uses WorkBuddy's own `workbuddy://chat/<id>` link; sessions can't be
deleted from here. Backup uploads transcripts only after scrubbing them (WorkBuddy stores detected
secrets in plain text there), plus memory, persona, rules and skills; the rest of `~/.workbuddy`
holds credentials and is never included.

## Quick start

```bash
make install                 # build release + install to /Applications/lulu-lumei-dock.app
open /Applications/lulu-lumei-dock.app
```

On first launch the Settings tab opens. Go to **Settings → 集成 (Integrations)** and turn on the
integrations you want: each one names the file it will rewrite, backs it up as `*.bak.eureka.*`
first, and only ever adds or removes its own entries — hooks belonging to other tools are left
untouched. Turning a switch off uninstalls just our entries. After that, any `claude` / `codex`
task shows up on the island. Consider enabling "Launch at login".

Nothing is installed without you asking. The app also works with no integrations at all: it reads
local transcripts / rollouts / databases directly, you just get events on the next scan instead of
in real time, and terminal attribution falls back to matching running processes.

## Interaction cheatsheet

| Action | Effect |
|---|---|
| Click the capsule | Expand the running‑task list (incl. idle sessions), or reopen a folded question |
| Click a card | Advance to the next notification / dismiss |
| Click outside a question card | Fold it into the capsule (`?` mark) — nothing is answered; Claude keeps waiting |
| Hover a card | Pause auto‑dismiss |
| Drag the island | Move anywhere (incl. external displays); drop near top‑center to snap back |
| ⏱ in the task list | Toggle elapsed ↔ start time |
| Menu‑bar ✦ left‑click | Open the panel (history / sessions / usage / limits / settings …) |
| Menu‑bar ✦ right‑click | Quit |

## Configuration & data

All data lives in `~/Library/Application Support/Eureka/`:

| Path | Purpose |
|---|---|
| `eureka.sqlite` | history / usage / sessions / audit (inspect directly with `sqlite3`) |
| `events/` | event spool (hooks → relay writes here atomically, app consumes) |
| `bin/lululumei-relay` | the stable path referenced by hooks/notify (re‑synced by hash on launch); `bin/eureka-relay` is kept as a symlink to it for configs written before 0.36 |
| `pricing.json` (optional) | highest-priority price overrides (USD / million tokens, prefix match) plus optional `providers` aliases, e.g. `{"providers": {"my-proxy": {"vendor": "openai"}}}` |
| `audit-rules.json` (optional) | changes to the audit risk rules: `overrides` (switch a built-in rule off or change its level), `rules` (your own) and `allow` (silence a rule for a directory or a pattern); written by the rules panel, editable by hand |
| `pricing-catalog-cache.json` | last successfully fetched LiteLLM + models.dev price catalog (kept indefinitely) |
| `context-windows.json` (optional) | override per‑model context window size, e.g. `{"claude-opus": 1000000}` |

**Privacy:** automatic update checks contact this repository's GitHub Releases feed and can be disabled.
The model price catalogs are fetched once a day from `raw.githubusercontent.com` (jsDelivr as mirror) and
`models.dev` — plain GETs of public files, no user data — and can be turned off in Settings → Advanced → 模型价格.
The opt-in "Claude subscription limits" feature sends a Keychain OAuth token to Anthropic. The
Antigravity (opt-in, off by default) and OpenCode Go quota cards run `agy` / `opencode` themselves when you open or refresh the
Limits page; those tools sign in with their own credentials, which Eureka never reads. The MCP tab
reads what a server offers — its own description plus the *names, descriptions and parameter names* of its
tools/prompts/resources, never their bodies — when you click "重新检测", or once when you open that
server's detail page and nothing fresh is cached (never in the background, never for the whole list). A
probe only contacts the server URL configured for that entry (with its own configured headers). Every
published protocol revision is supported: stateless `server/discover` for MCP 2026-07-28, the `initialize`
handshake for 2025-11-25 and earlier (with version negotiation either way), and the deprecated HTTP+SSE
transport of 2024-11-05, whose message endpoint must be on the configured URL's origin. For stdio servers
the probe briefly launches the configured command (the same one your CLIs run every session) with your
shell's `PATH` to read those lists over stdin/stdout, then terminates it. Per-tool "allowed / asks /
denied" labels are read from Claude Code's and Codex's own settings and are never written back. The MCP tab's browser OAuth flow is also click-only:
it contacts the authorization server that the MCP server itself advertises (OAuth AS metadata or OIDC
discovery), and the resulting token is stored only in the macOS Keychain (used solely for Eureka's own
probing — it never logs in any CLI). Core activity, session and usage data stays local unless you
explicitly configure cloud backup.

## CLI

```bash
eureka --install-claude-hooks      # install/update Claude hooks (backs up first)
eureka --uninstall-claude-hooks
eureka --install-codex-notify      # install Codex notify
eureka --uninstall-codex-notify
eureka --hooks-status              # install state for both sides
eureka --usage-snapshot            # full scan → today's usage JSON (used by the ccusage diff)
eureka --limits-snapshot [--claude] [--antigravity] [--opencode]  # rate-limit snapshot (Codex + Grok local; --claude hits the unofficial API; --antigravity runs agy /usage; --opencode asks opencode's running service)
eureka --audit-snapshot            # dump the agent tool-call audit trail (--risk-only / --limit N)
eureka --audit-analytics           # audit operations grouped by model / source / project / session (--by <dimension>)
eureka --audit-reevaluate          # re-apply the current risk rules to the stored audit trail (--dry-run / --diff <rule>)
eureka --render-previews [dir]     # offscreen-render every island state to PNG
eureka --render-shell [dir]        # offscreen-render the sidebar + audit page (light/dark)
eureka --render-lineage [dir]      # offscreen-render the turn lineage graph (golden + live)
eureka --render-pages [dir]        # offscreen-render history / sessions / usage / limits / prompts / settings / ⌘K
eureka --mcp-inspect <name>        # probe one MCP server (every protocol revision, HTTP or stdio)
eureka-relay inject --event stop --session demo   # inject a test event into the spool
```

## Development

```bash
make build      # debug build (Command Line Tools is enough — no full Xcode)
make test       # runs the full hand-rolled test suite (1,200+ tests; CLT has no XCTest)
make run        # run the GUI in dev mode
make demo       # inject fake events to show every island state
make app        # release build → dist/lulu-lumei-dock.app (ad-hoc signed)
make package-release # verified ZIP + appcast containing its EdDSA signature
make install    # app + install to /Applications/lulu-lumei-dock.app
make lint-comments # fail on CJK text in code comments
make clean      # rm -rf .build dist
Scripts/check-usage-against-ccusage.sh   # diff usage totals vs. ccusage (expect 0.00%)
```

There is no test filter — the runner (`Tests/EurekaTestsRunner/main.swift`) calls each suite
sequentially. To run a subset, comment out suite calls in `main.swift`.

Contributing: read [CONTRIBUTING.md](CONTRIBUTING.md) (issues, proposals, draft and ready PRs,
the PR template) and [docs/DEVELOPMENT_WORKFLOW.md](docs/DEVELOPMENT_WORKFLOW.md) (branching,
verification gates, definition of done) before opening a pull request.

## Architecture

Data flows one direction: **external agents → relay → spool → app state machine → SQLite + UI
projections.**

```
Claude Code hooks ──┐                                   ┌─ Dynamic Island NSPanel (compact/expanded)
Codex notify ───────┤→ eureka-relay → events/ spool ────│
                    │   (atomic JSON write)    ↓         ├─ NSStatusItem + NSPopover
Codex rollout tail ─┘                    SpoolConsumer   │   (history / sessions / skills / usage / limits / …)
Claude transcript watch ──────────────→ TaskStore (state machine)
usage scanners (12, covering every agent except Qoder/Trae) ─→ SQLite (history / usage / tool_calls / audit)
```

- **`eureka-relay`** is a tiny, fully independent binary: it always `exit 0`, keeps stdout silent,
  runs in <50ms, and writes to `tmp/` then atomically `rename`s into the spool. Hooks/notify configs
  only ever reference the stable path `~/Library/Application Support/Eureka/bin/lululumei-relay`, which
  the app re‑syncs by hash on launch so upgrades never break the link. Codex allows a single
  top‑level `notify`; when another program already holds it, installing *chains* instead of
  refusing — the relay hands the payload to the original command first, then records the event,
  and uninstalling restores the original line.
- **Module dependency graph** (SwiftPM targets, strictly one‑directional):
  `app → {EurekaIngest, EurekaUsage, EurekaInstall, EurekaSync, EurekaSummary} → EurekaStore →
  EurekaKit`. `eureka-relay` and `eureka-ask` are dependency‑free.
- **SQLite** uses the system `libsqlite3` so the DB stays `sqlite3`‑inspectable. The usage ledger
  is a *fact* table like `task_history` / `audit_events` / the sync tables: agents compress or delete
  their transcripts, so it is never rebuilt by rescanning. Every record has one identity (a unique
  key plus near-copy matching), so re-reading a transcript — say, a Codex rollout that came back as
  `.jsonl.zst` — never counts it twice.

Full design doc: [docs/design.md](docs/design.md).

## Known limitations

- Codex's "waiting for approval" state now requires the **Codex hooks** integration
  (Settings → Integrations). Its rollout files never persisted approval events, so without hooks
  that state stays invisible — same as before.
- Gemini gets no tool-call audit: its chat jsonl does not persist tool calls at all (verified).
  Kimi's `toolCalls` field exists but no non-empty sample was available to pin its shape, so it
  is deferred rather than guessed.
- Qoder has no `ctx%`: its transcripts carry no token counts whatsoever (the same reason it has
  no usage ledger), and a context percentage needs a numerator.
- Claude subscription limits rely on an unofficial endpoint and may break with official changes
  (it hides itself when it does).
- Per‑skill invocation data (count / tokens / trend) is **Claude‑only**: no other agent tags skill
  invocations in its logs. Hermes is the partial exception: its own `skills/.usage.json` counters
  feed the all‑time hit count, but carry no tokens or per‑day trend.
- The Prompts tab has nothing for Trae (encrypted database), and Antigravity IDE conversations
  contribute prompts but no tool trajectory (their only readable text is Antigravity's search
  index). "Launch in Terminal" is offered for Claude and Codex only — the other CLIs were not verified
  to accept a positional prompt. Prompt evaluation needs the turn's tool trajectory, so it is
  shallower for sources whose transcripts record fewer steps (see the tiers above).
- `ctx%` for Claude is an estimate (window size from a per‑model table; overridable). Cursor is the
  opposite case: it persists its own `contextUsagePercent`, which is used as-is.
- Cursor tokens carry no cache split and its per-turn model is often just `default`, so its usage is
  reported as **tokens only, cost $0** (see footnote ⁴ under Supported agents).
- Costs are local estimates against public price lists and may differ from your bill. For Hermes
  this gap is wider: its model names mostly match no price entry (tokens shown, no cost), and a name
  that happens to share a prefix with a known model is priced at that provider's public API rate
  even when Hermes routed the call through a subscription at zero marginal cost.
- Terminal attribution needs either an installed hook (exact) or a still-running agent process
  whose working directory matches the session (approximate, drawn with a dashed border). When two
  sessions of the same agent share a working directory it gives up rather than guess, so neither
  gets a terminal. Jumping only raises the terminal **application** — it cannot select the tab.
- "No completion card while you're looking at that terminal" is app-level: with several tabs open
  in one terminal, any of them being frontmost counts as "looking". Permission cards are never
  suppressed for exactly this reason.
- Installing the Claude integration adds `PreToolUse`, which runs before **every** tool call.
  Claude waits for hooks, so this adds a few milliseconds per tool call. (`PostToolUse` already
  ran once per tool call before this release, so this doubles that count rather than introducing
  it.) While "auto-update installed hooks" is on, hand-removing one of our individual hook
  events won't stick — it is treated as an out-of-date install and restored on the next launch.
  Turn the switch off in Settings → 集成, or uninstall the integration entirely.
- Skills / memory / agents / plans are scanned at launch and on demand — nothing watches the
  filesystem, so anything added outside the app appears only after you click 刷新 (each page header
  shows when it was last scanned).

## Uninstall

Use Settings → "Uninstall all" to remove hooks/notify (restoring backups), then delete
`/Applications/lulu-lumei-dock.app` and `~/Library/Application Support/Eureka/`. Nothing is left behind.

## License

[MIT](LICENSE) © 2026 vinlee19
