# Changelog

All notable changes to lulu-lumei-dock are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
this project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Fixed

- **Antigravity subagent conversations no longer flood the session list.**
  Antigravity stores every spawned subagent (`browser`, `research`,
  `image-generator`, …) as its own `<uuid>.db` file under `conversations/`, so
  dozens of untitled child sessions appeared alongside (and above) top-level
  conversations. `AntigravityConversationCatalog` now reads
  `parent_conversation_id`, `nesting_depth`, `agent_name`, and
  `conversation_parents`, and both `AntigravitySessionIndexer` and
  `AntigravityActivityTailer` skip child subagent sessions (matching OpenCode,
  Hermes, and ZCode). `AntigravityPaths.newestMtime` also ignores empty 0-byte
  `-wal` files so checkpointed historical conversations keep their true last
  active time.

## [0.47.0] - 2026-11-28

### Added

- **Audit hits can be dealt with.** Mark a risk hit as dealt with from its
  context menu, or everything in the current filter at once; such rows step
  back with a check mark. The sidebar shows how many high-risk and critical
  hits are still waiting, and a "To look at" filter lists them. The log can
  also be narrowed to one rule, a minimum level or a range of days, a row can
  open its session, and "stop flagging this rule in this project" adds the
  allow-list entry for you.
- **Audit rules can be configured.** A rules panel on the Audit page lists every
  rule with a switch, its level and how often it has fired. Switch a rule off,
  move it between notice, high risk and critical, or write your own: pick what
  it looks at (each command, the whole text, paths read or written, a tool
  name), command names, a pattern and an exception, try it on a sample, and
  count how many past operations it would have matched before saving. An allow
  list silences a rule for a project directory or for operations matching a
  pattern. Everything is stored in `audit-rules.json` in the app's data
  directory, which can also be edited by hand; an entry that cannot be used is
  skipped and shown, and never takes the other rules down with it. Stored
  history is evaluated again after every change.
- **Audit analytics.** The Audit page has a second view next to the log:
  operations grouped by model, source, project or session, each with its mix of
  commands, edits, reads, web and MCP calls, its share of rule hits, high-risk
  count and failure rate. Below it, a day-by-day chart, the rules that fired,
  which kind of rule each model trips, and rankings of the most run commands,
  MCP tools, contacted hosts and edited directories. Pick 7, 30 or 90 days, all
  time, or your own range; click a row to see those operations in the log.
- **Each audited operation shows its model.** The model is looked up from the
  usage ledger (the model call just before the operation in the same session),
  so it appears a minute or two after the operation. About 96% of a real log is
  attributed; operations of sessions with no recorded usage stay unattributed.
- **Reading a secret is a critical audit alert.** A new top level, above high
  risk, for an agent getting hold of a secret: reading a private key, a `.env`
  file, cloud credentials (`~/.aws/credentials`, gcloud, kubeconfig, docker), an
  agent's own stored credentials, a keychain password, or printing the
  environment or a secret variable. The command has to actually read the file
  (`cat`, `grep`, `source`, an upload, a file tool); listing it, excluding it
  from a search or reading `.env.example` raises nothing. A critical alert stays
  on the island longer and repeats after a minute instead of ten.
- **Failed Claude tool calls are in the audit log.** Claude reports a failed
  call through a separate hook that Eureka did not install, so every recorded
  Claude operation looked successful. The hook is now installed with the others
  (existing installs pick it up at the next launch), and a failed command,
  edit or MCP call shows its "Failed" tag. Only the fact that it failed is kept,
  not the error text.
- **Many more operations are recognised.** High risk: a credential written out
  in a command (a literal bearer token, API key or JWT), an access token printed
  to the screen, destructive SQL run through a database client, `kubectl delete`,
  `terraform apply` / `helm upgrade`, publishing a package, force-pushing to
  main, editing a shell startup file, the crontab or an agent's own
  configuration, starting an agent with approvals bypassed, and MCP tools that
  delete. Notices: pushing to main, merging a pull request or cutting a
  release, other cluster and cloud changes, global installs, uploads, remote
  copies, tunnels, and MCP tools that send messages, deploy or approve.

### Fixed

- **The security audit no longer re-reads every compressed Codex session
  forever.** It compared how far it had read (a position in the decompressed
  text) with the compressed file's size on disk, so each fully read
  `.jsonl.zst` session looked cut short and was read again from the start
  every 2 seconds. On a machine with about 400 compressed sessions that kept
  the app at roughly 40% of a CPU core and kept the audit page waiting behind
  the scan.
- **High-risk audit alerts are far less noisy.** Rules used to match anywhere in
  the command text, so `curl … | python3 -c '…'` (parsing a response) raised the
  same red card as `curl … | sh`, `cat /etc/hosts` counted as writing to `/etc`,
  and a command that merely excluded `.env` counted as reading it. Rules now
  look at each command of a pipeline, tell reads from writes, skip heredoc
  bodies and quoted text, and know where a path lies: a recursive delete inside
  the session's project is a notice, one in a temporary directory is nothing,
  one anywhere else is high risk. On a real log of 100,000 operations this took
  high-risk hits from 488 to 65.
- **Three ways a risky command could slip past the rules are closed.** A script
  fed to a shell through a heredoc or here-string (`bash <<EOF`, `cat <<EOF | sh`)
  is now read as commands, a command of any length is read to the end, and
  `$TMPDIR/../…` is no longer taken for a temporary path. The text of a heredoc
  given to another program (the SQL of `psql <<SQL`) is checked by the rules for
  that program.
- **A path written through a variable is placed correctly.** `D=/tmp/x; rm -rf
  "$D"` used to count as a delete of unknown location (a notice every time);
  a variable assigned in the same command is now followed to its value. On a
  real log this removed 232 of 356 such notices and correctly raised 6 deletes
  outside the project to high risk.
- **The audit rules cannot be switched off behind your back.** An agent writing
  to `audit-rules.json`, the app's database or its relay directory is a critical
  alert from a rule that the rules file itself cannot disable, re-level or
  allow-list. A rules file changed outside the app still takes effect (hand
  editing is supported), but the Audit page now says so, with how many rules it
  switches off and how many allow entries it holds, and a system notification is
  sent when audit notifications are on. An allow entry for every rule whose
  pattern matches everything is rejected.
- **"Stop flagging this rule in this project" is only offered for a project.**
  For a session started in the home directory or `/` the entry would have
  silenced the rule everywhere; the action is not offered there, the rules
  panel refuses such a directory, and the menu shows the full path it applies
  to.
- **An allow-list pattern only excuses what it matches.** It was tried against
  the whole command, so an entry written for `make clean` also silenced
  whatever was chained after it.
- **Alerts no longer show credentials.** The command text on the island card, in
  the system notification (visible on the lock screen) and in the app log is
  masked first. The audit log itself still keeps the full command.
- **Commands from tools with unfamiliar names are audited.** About 1,700 stored
  operations (terminal commands and file reads reported under other agents'
  tool names, and Codex commands whose text was built from a variable) were
  filed as "Tool" and skipped by every rule.

### Changed

- **The Antigravity quota card is off by default.** Google's Antigravity FAQ
  says wrapping `agy -p` inside third-party applications is not supported on
  consumer plans, and its Terms allow suspending the account. Eureka no longer
  runs `agy /usage` until you turn the quota on in the Antigravity card on the
  Limits page; a small "Account risk" badge beside the switch explains why and
  links to the FAQ and Terms.
- **The security audit reads old history a little at a time.** On first launch
  (or when a new agent appears) it used to read every past session in one
  pass, which on a large Codex history took close to a minute and kept the
  audit page and live alerts waiting. Each source now gets a quarter of a
  second per 2-second round, newest Codex sessions first, and the audit page
  says it is still catching up and fills in as rows arrive.
- **The audit CSV export masks credentials.** Commands in the exported file have
  tokens and keys replaced, as in the archive; the unmasked export is a separate,
  explicit choice. The file also gains the model, working directory and
  dealt-with time of each operation.
- **Stored audit history follows the current rules.** When the rules change, the
  whole log is evaluated again in the background, so an old false alarm goes
  away and a new rule also covers the past. Loading a launchd job
  (`launchctl load` / `bootstrap`) is now a rule of its own.

## [0.46.0] - 2026-11-26

### Added

- **Antigravity conversations can be read.** Opening one shows its prompts,
  replies, tool activity and errors, read from the transcript Antigravity keeps
  next to each conversation, or from its own search index when there is no
  transcript. Conversations from the Antigravity IDE are listed too, and every
  conversation is titled with Antigravity's own title or its first prompt.
  Antigravity conversations are now part of full-text search.

### Changed

- **Empty sessions are left out of the session list.** A session where nothing
  was asked and nothing was answered (opened and closed without a word) no
  longer takes a row, for every agent. Sessions with only a prompt (an
  interrupted turn) or only replies (a subagent) still show.

### Fixed

- **Codex sessions closed since mid-2026 show up again.** Codex compresses a
  session's history to `.jsonl.zst` when the session closes, and Eureka only
  read uncompressed files, so the session list showed just the one or two
  sessions still open (398 locally, 2 listed). Compressed sessions now appear
  in the session list, details, search, plans and backups, and their usage is
  read too; history already counted before compression is not counted twice.
- **Codex sessions are titled again.** Codex rewrote its rollouts into a newer
  format that no longer has the line the title was taken from, so every
  session without a name showed as "Session <id>" (only 57 of 398 had a title
  locally; now 385 do, the rest being empty sessions). Titles come from the first prompt again, with attached-file
  wrappers removed, and subagent sessions are named after the agent (for
  example "Erdos · bind_outcome_audit") instead of a prompt copied from the
  parent session.

## [0.45.0] - 2026-11-25

### Added

- **The MCP page says what each server is for.** A server's detail now opens
  with its own description (the `instructions` it sends to every agent), or an
  overview built from its tool list when it sends none, followed by the full
  tool list: complete descriptions, parameters with types, and what Claude
  Code and Codex are set to do with each tool (allowed, asks, denied, off —
  read from their settings, never changed). Opening a server reads this once
  when nothing fresh is cached; a failure is explained where the tools would
  be, with the command's last output for stdio servers.
- **Servers added with `claude mcp add` are listed.** Claude Code's per-project
  (local scope) servers in `~/.claude.json` appear alongside global and
  `.mcp.json` ones. They can be checked but not edited here.
- **Every MCP protocol revision is spoken.** Stateless servers (2026-07-28,
  `server/discover`), handshake servers (2025-11-25 back to 2024-11-05, with
  version negotiation) and the old HTTP+SSE transport are all probed.

### Changed

- **The sidebar's library is named after what's in it.** The two entries in
  the former "Agent" group are now **Extensions** (Skills, MCP, Subagents)
  and **Knowledge** (Memory, Instructions, Plans, Prompts), under a group
  called Library. Plans and Prompts moved out of Activity into Knowledge.
  The type names stay in English in the Chinese interface too, matching the
  words the agents use; sentences keep their Chinese wording.
- **An MCP server's "Installed in" is a plain list.** Each config location is
  one row with its status, an Edit button, a ⋯ menu (show in Finder, copy the
  path, remove) and, where the agent's config supports it, an on/off switch;
  the columns line up from row to row. Copying the server to another agent or
  a project moved into one "Install to other tools" pull-down that lists only
  the agents that can take it, replacing the grid of one tile per agent. The
  skill detail uses the same pull-down.
- **Repo-supplied MCP servers are not started just by opening their page.** A
  server from a repo's `.mcp.json` is probed automatically only once you've
  approved it in `~/.claude/settings.json`; the button still reads it on
  demand. Stored OAuth tokens are now sent only to the origin they were
  issued for.

### Fixed

- **Checking a stdio MCP server from the app works.** The app looked for
  `npx` / `uvx` on its own bare PATH and reported "Command missing"; it now
  uses your shell's PATH and runs project servers in their project folder.
- An MCP server that connected but failed to list its tools no longer shows
  "Connected" with an empty list or "no tools": the reason is shown and the
  last good list is kept. Check results written by `--mcp-inspect` appear
  without a relaunch, and status labels follow a language change.
- The list / cards / relations switch drops to icons in the narrowest window
  instead of clipping its labels to one character.

## [0.44.0] - 2026-11-21

### Added

- **WorkBuddy is supported.** Tencent's WorkBuddy desktop app appears on the
  island, in history, sessions, usage, audit, plans, skills, memory,
  instructions, MCP and agents, with its own logo. Its turns, tool calls,
  questions waiting for an answer and permission prompts show up live; titles
  and context use come from WorkBuddy's own records; its todo lists appear on
  the Plans page; the open-session button jumps straight into the
  conversation in WorkBuddy. Nothing is installed into WorkBuddy: it blocks a
  tool call when a hook command is missing or fails, so Eureka only reads the
  files WorkBuddy already writes.
- **WorkBuddy's scheduled tasks stay out of the way.** Automation runs never
  pop a card and are left out of history, sessions, search, audit and plans;
  their tokens still count in usage.
- **WorkBuddy's free-model quota on the limits page**, read from its session
  logs when one is active. The credit balance stays in the app.
- **Backup covers WorkBuddy** — memory, persona, rules, skills and session
  logs. Session logs are scrubbed before upload: WorkBuddy stores the secrets
  it detects in plain text there, so those lines are dropped and keys,
  tokens and passwords elsewhere are masked.

### Changed

- **Island cards hide after 5 seconds by default, waiting cards included.** A
  "waiting for input" card used to stay 4 seconds longer than the Auto-hide
  setting (10 seconds by default) and sat over the top of the screen long
  after it was read; it now hides with the setting, like a finished card. The
  default setting goes from 6 to 5 seconds; a value you picked yourself is
  kept, and hovering still holds a card open.

### Fixed

- **The desktop companion can be dragged.** Pressing on the character went to
  its click reaction, so the window only moved from the empty edge around it,
  if at all. Dragging anywhere on the companion now moves it and the spot is
  remembered; a click still pokes it and the right-click menu still opens.
- **"Launch at login" says why it won't turn on.** When the item is switched
  off under System Settings > General > Login Items, macOS accepts the
  request but keeps it off, so the switch flipped back without a word. It now
  says so, with a button that opens Login Items, and picks up the change when
  you come back.

## [0.43.0] - 2026-11-09

### Added

- **More detail on the limits cards.** Claude shows its plan (for example
  `Team · Max 5x`), each per-model weekly window the account has (such as
  Fable, with its share of the weekly allowance), and whether extra usage is
  on, how much of the monthly cap it has used, or why it is off. Codex shows
  its credit balance and Grok its pay-as-you-go spend and prepaid balance when
  there is any.
- **Antigravity and OpenCode Go quotas on the limits page.** Antigravity shows
  the weekly and 5-hour quota of each model group (Gemini, Claude and GPT,
  Argon), read from agy's own `/usage` command; OpenCode Go shows its rolling,
  weekly and monthly allowance from opencode's own server, or says that the
  account has no Go plan or is not signed in to OpenCode Console. Both run
  only when you open the page or press the new refresh button, at most every
  two minutes, and never read either app's login.
- **Each limits card says how fresh it is** ("Updated just now", "Updated 3
  min. ago"), and reset times follow the interface language instead of the
  system's.

### Fixed

- **Claude limits show the real percentage.** The Claude card read the usage
  API's 0–100 percentage as a 0–1 fraction whenever it was 1 or less, so a
  window at 1% showed as 100% (in red, on the menu bar too) and then jumped
  back to 2% as usage grew. Values are now taken as percentages throughout.
- **Claude limits back off when the API rate-limits them.** Opening the limits
  page repeatedly sent a request each time, and once the endpoint answered 429
  the 5-minute refresh and every relaunch kept it rate-limited, so the Claude
  card vanished for good. Requests are now at least a minute apart, a 429
  waits for the server's `Retry-After` (or 5, 10, 20… up to 60 minutes) without
  sending anything, the hint says when the next try is, and the last numbers
  stay on screen, marked with their time, even across a restart. Claude
  Code's own cached copy of the same numbers is read first, so while Claude
  Code is running the app usually needs no request at all.
- **A question card gets out of the way when you click elsewhere.** Clicking
  outside the island while Claude's question is up folds the card into the
  capsule, which keeps a `? N` mark; click the capsule to bring it back right
  where you left off, partly answered questions included. Nothing is answered
  for you, so Claude's own dialog still works too. Before, the card stayed
  open at the top of the screen until you answered it or gave it up.
- **The capsule no longer covers menu bar items next to the notch.** On a
  notched screen each side of the capsule is now only as wide as what it shows,
  up to the old fixed width, and a side with nothing to show stays at the
  notch. With only an unread mark left, the parts beside the notch shrink
  from 92 pt each to a 12 pt lip on the left and about 60 pt on the right, so
  the status items there can be seen and clicked again.

## [0.42.1] - 2026-11-02

### Changed

- **Custom usage ranges come from a calendar, not two date fields.** Choosing
  Custom opens a picker with quick ranges (yesterday, last 7 / 30 / 90 days,
  last week, last month, this year) and a start and an end calendar; the
  dashboard reloads once when you apply, not on every keystroke. The button
  shows the days ("Last 7 days · 10/27 – 11/2"), so does the headline, and the
  delta names the range it compares with. The period and range are remembered
  across tabs and launches, and a quick range keeps rolling with the calendar.

### Fixed

- **Usage totals no longer count the same request two or three times.** When a
  scanner lost track of a file (an agent rewrote it, Codex compressed a rollout
  and unpacked it again on resume, a dedup key aged out) it read the file from
  the start and recorded its whole history again. All-time and past-period
  totals were inflated, Codex most of all (about 2.7x on one machine); today's
  numbers were unaffected, which is why the ccusage check never caught it. On
  first launch the ledger is repaired in place: copies are removed (every row
  involved is kept in the `usage_records_dedup_backup` table), and later
  re-reads are recognised as the same requests. **Expect All-time, past custom
  ranges and past weekly reports to drop** (about a third on that machine);
  the current month and budget alerts were already right.
- **A custom range that includes today is compared fairly.** It used to be
  measured to the end of today against a whole previous span, so the delta
  read low all day; it now compares the same elapsed time. The last second of
  the end day is no longer dropped.
- The hourly trend over two days labels the date, not just the hour; the
  period switch no longer overflows in English; the cost legend follows a
  language or style change without a relaunch.

## [0.42.0] - 2026-11-01

### Added

- **Sound alerts.** Island cards now play a macOS alert sound, one per type:
  finished (Glass), failed (Basso), interrupted (Funk), waiting for
  permission (Ping), waiting for input (Pop) and island questions (Purr).
  Settings → General → Sound alerts has an on/off switch (on by default), a
  volume slider, and a per-type picker with preview; any sound in
  `~/Library/Sounds`, `/Library/Sounds` or `/System/Library/Sounds` can be
  chosen, or "None" to mute one type. Sounds follow the card rules: no card,
  no sound (including the "don't show a finished card while that terminal is
  frontmost" setting), and waiting-for-permission always rings. Several
  events within 1.5s ring once; a more urgent one cuts in. When system
  notifications are on, an event that already rang posts its banner without
  the default sound.

### Changed

- **The island stays up while sessions are open.** The capsule used to hide
  as soon as nothing was running and nothing finished was unread, so with
  every session waiting for your next prompt the notch looked empty even
  though the app was running. It now stays as long as any session is open:
  sources with a running session light up, sources with only idle sessions
  show dimmed, and the island hides only when no session is open and nothing
  is unread. Idle sessions still leave the island when they exit or after an
  hour without activity.

## [0.41.0] - 2026-10-27

### Added

- **Capabilities and Knowledge** (@vinlee19). The seven knowledge tabs leave
  the sidebar for two entries under an "Agent" group: Capabilities (Skills,
  MCP, Subagents: what an agent can do) and Knowledge (Memory, Instructions:
  what it reads into every session). A type switcher at the top of each page
  moves between them, and each entry returns to the type you last opened.
  Plans and Prompts are what sessions produced, so they move to the Activity
  group next to History and Sessions. Every existing link and ⌘K result still
  lands on the same page.
- **A list + detail layout for Skills.** One row per skill, folded across every
  tool that has a copy ("Claude Code + 3 more tools", n/m enabled), grouped
  into Frequent, Enabled and Disabled. The detail pane puts the on/off switch
  in its header and keeps three plainly named actions (Edit instructions, Open
  in editor, More), then the description, the SKILL.md text (collapsed past
  300pt, editable in place), usage with a 30-day chart and the sessions that
  used it, where it is installed, and its files. Narrow windows push the detail
  over the list.
- **Overview pages for Skills and MCP.** Before you pick an item, the right
  pane shows the module at a glance: a row of numbers, calls per day over the
  last 30 days, what needs attention, and the 30-day top 10. For Skills, the
  attention list offers to copy over skills a tool is missing and lists
  enabled skills nobody has called. For MCP, it lists config locations whose
  last check failed (with a re-check), enabled servers unused for 30 days and
  the tokens of tool definitions they still add to every turn, and servers
  never checked. MCP also gets the list + detail layout when the window is
  wide.
- **Prompts by project.** A "Project: All ▾" filter sits beside the source
  filter and narrows favorites, recent prompts and the repeated-prompt groups.
  A worktree counts as its main repository, and a plain folder inside a
  workspace folder that is itself a git repository counts as its own project
  instead of disappearing into "workspace". The Sessions page groups projects
  the same way. The usage ledger keeps its existing project names.

### Changed

- **Every pop-up and dialog follows the selected style.** Pull-downs (source
  filters, New skill, More, Install, the session source picker, and the summary
  executor, model and template lists) open a panel drawn from the theme instead
  of a system menu or popover. Confirmations and name prompts — all 22 of them,
  from "New Claude Agent" to clearing the search index — are in-window dialogs
  with the theme's surface, border and buttons; Return confirms, Esc cancels,
  and destructive actions use a red button.
- Search sits in the same place on every Capabilities and Knowledge page: first
  in the page's toolbar row at one width, with the page's own buttons on the
  right and no repeated page title.
- The layout switch always shows words and reads List / Cards / Relations
  (formerly an unlabeled Icons / Graph), with a tooltip saying what each shows.
- Knowledge pages use one color budget: the brand color marks only selection,
  primary actions and progress; green only marks enabled switches; gold only
  warnings. Tiles, tags and scope badges are neutral, and every font on these
  pages comes from the theme, so all nine styles render them consistently.

## [0.40.0] - 2026-10-23

### Added

- **Open the session from the island**
  ([#24](https://github.com/vinlee19/lulu-lumei-dock/pull/24), @MT2-0901). Finished and waiting cards carry an
  "Open in …" / "Switch to …" button with the target app's icon. Claude
  Desktop and Codex Desktop sessions open directly at that session; terminal
  and IDE sessions bring the host app to the front. The card only grows a
  button when there is somewhere to go, and clicking it dismisses the card
  (a finished card counts as read). The task list's trailing jump badge uses
  the same targets, so desktop-app sessions open directly from there too.
- **Session reviews instead of summaries** (@vinlee19). The AI Summary tab
  now writes a review from your side of the collaboration with the default
  "My collaboration review" template: a short TL;DR, what you learned, the
  design calls you made and why, every choice you made on the AI's proposals
  (accepted / rejected / changed, and the reason — or plainly "not stated",
  never an invented one), how the approach evolved, and open risks. The page
  lays these out as cards and a timeline; how the summary was made moved
  behind an info button.
- **Keep what you learned, one item at a time.** A review ends with "worth
  keeping" candidates (project knowledge, or rules for how the AI should work
  with you). Edit, save, copy or dismiss each one in place; saved items go into
  the project's Claude memory library (in Claude's own format, linked back to
  the session, indexed in MEMORY.md), so Claude reads them the next time you
  work in that project. Nothing is written without a click.
- **Selectable, editable summary templates.** Built-ins: My collaboration
  review, Handoff (the previous layout) and Brief. Copy one to make your own:
  rename it, reorder or rewrite its sections and add focus instructions. The
  safety rules (the conversation is data, citations must exist, nothing is
  made up) always apply. Each saved summary records which template made it.
- **Model suggestions for summary executors.** The model field lists the
  names each CLI offers — Claude Code's aliases, Codex's own model cache with
  its configured default marked, and `opencode models` — and still takes any
  name.

### Changed

- The summary executor picker, the first-use button and "Use another CLI" open
  a themed panel instead of a system menu, showing each CLI's version and why
  an unavailable one can't run; executor versions are shown as small text.
- The summary prompt carries the session's prompts, tokens, cost and duration,
  so statements about effort rest on numbers.
- The Sessions tab opens on the most recent session instead of an empty
  detail pane; with no sessions at all the list takes the whole width.

### Fixed

- **No finished card while a Claude session waits on background agents**
  ([#23](https://github.com/vinlee19/lulu-lumei-dock/pull/23), @MT2-0901). When
  the main agent launched background agents or workflows and ended its turn,
  Claude's `Stop` looked like a finished task and the island showed a finished
  card, then another one after every agent reported back. The session now
  stays running with "Waiting for N background tasks", and one finished card
  appears when the turn after the last report ends. Background agents shown
  under a session no longer count as completed the moment they launch.
  Background shell commands are not waited on: they include long-running
  servers that never report back.

## [0.39.0] - 2026-10-22

### Added

- **Usage forecasts and spending insight.** A this-month card (all sources)
  shows what has been spent, a month-end projection from the trailing 7-day
  rate and the daily average, and leads with subscription payback per source
  (API-equivalent cost ÷ plan price). An optional monthly budget draws the
  projection on its progress bar and raises an island card (plus a system
  notification when enabled) at 80% and 100%, once per threshold per month.
  New cards: cost structure by token type, turns (cost / tokens / requests
  per asked prompt, median and P90 duration, error and rework rates) and
  session concentration (share held by the top 10 sessions). The daily trend
  marks spike days at 2x or more of the recent median.
- **Requests as a first-class metric.** The hero card shows tokens, requests
  and cost side by side, each with a change against the same elapsed span
  one period earlier; the trend chart gains a Requests metric and the
  project table a request column; new tiles show tokens and cost per
  request, and the cache card reports the USD saved by cache reads.
- **Desktop companion editor.** Settings → Desktop companion is split into
  Look / States / Behavior / Advanced. A state table covers all ten states:
  when each shows, where its art comes from, and a Preview that plays in
  place. Import a whole pet folder (images named after states, frame
  subfolders, or a `manifest.json`) with a report of what was bound; every
  state accepts one image, a GIF / APNG or a still-frame sequence with its
  own frame rate. New options: idle minutes before sleep (default 5),
  late-night mode, speech bubbles, size and reset position. A pack that
  fails to load shows why instead of silently falling back.
- **Open a session from Task history.** History and running rows highlight
  on hover and open their session on the Sessions tab.
- **⌘K has a visible entry.** The top of the sidebar is now a search field
  that opens the command palette.

### Changed

- **Knowledge pages are calmer and easier to scan.** Skills, Memory,
  Instructions, Plans, Agents and MCP rows lead with the item's initials and
  show the CLI as a corner badge, instead of the same CLI logo on every row.
  Counts, times and switches sit in aligned columns, and usage bars share one
  color. Same-name copies fold into one row with a "2 copies ▾" pill, combined
  hits and an "x/y on" summary; each copy is still toggled on its own after
  expanding. Source filters scroll on one line. Memory libraries show their
  type make-up instead of an encoded path, and instruction files read
  "project / FILE.md", naming their worktree when there is one.
- **Session details give the transcript more room.** In wide windows the
  title and every action share one row with the actions on the trailing
  edge; the separate resume-command strip is gone (the copy button and the
  list row offer it) and the stats sit inline.
- **Faster, lighter first launch.** The first full usage scan reads
  transcripts in 16 MB slices (peak memory 928 MB → 540 MB here, identical
  ledger), the dashboard reads beside the scanner and shows partial numbers
  while the first pass runs, warm-ups and full-text indexing are spread out,
  idle Cursor databases and out-of-window session files are skipped, Codex
  plan extraction streams without quadratic copies, and session details stop
  re-parsing Markdown on every render.
- Cache hit rate now divides by prompt-side tokens only, since output is
  never cached.
- The command palette highlights rows on hover and uses the hard offset
  shadow in Neo-Brutalism.

### Fixed

- **Claude Desktop sessions show their real title again**
  ([#21](https://github.com/vinlee19/lulu-lumei-dock/pull/21), @MT2-0901). Claude Code 2.1.27x
  stopped writing `ai-title` lines and now records the session name as
  `custom-title` lines plus a `custom-title.json` sidecar; the island, the
  session browser and the finish cards read both (old `ai-title` transcripts
  still work). The project name no longer goes missing either: a Desktop
  session's first turn can push the prompt and every `cwd`-bearing line out
  of the transcript tail within 300ms, so `cwd` is now backfilled from the
  next event instead of staying empty.
- **Sessions with a huge first message get their name and project back**
  ([#22](https://github.com/vinlee19/lulu-lumei-dock/pull/22), @vinlee19).
  The session list reads the first 64KB of each Claude transcript; when the
  first lines are huge (an automated review whose first prompt carries a
  whole diff), that window held only half a line, so the session showed as
  a bare id with no project. When the head yields neither a working
  directory nor any name, the last 64KB is read as well.
- **Archived or closed Claude sessions leave the island right away**
  ([#21](https://github.com/vinlee19/lulu-lumei-dock/pull/21), @MT2-0901). Without
  hooks, a session whose Claude process had exited (archived in Desktop,
  swept by Desktop's idle reaper, or a scheduled task that finished) stayed in
  the idle list for an hour, or as a running ghost for four. The transcript
  watcher now recognises the trailing `cost-state` line Claude writes on
  exit, checks that no live process still carries the session id (resumed
  processes write that line at startup too), finishes a just-completed turn
  normally before ending the session, and polls every 2s instead of 5s. A
  session archived mid-turn shows an interrupted card.
- **A fresh database survives several services opening it at once.**
  Concurrent migrations could drop each other's tables ("no such table:
  usage_records") and switching to WAL could fail with SQLITE_BUSY.
- Skill descriptions written as a YAML `|` / `>` block show their text
  instead of a lone "|"; plan summaries no longer stop at a lead-in that ends
  in a colon.

## [0.38.0] - 2026-10-19

### Added

- **AI summaries of past sessions with your own CLI.** Session details have an
  AI Summary split button and tab: pick Claude Code, Codex or OpenCode (any
  of them can summarize any readable session, whatever tool recorded it; the
  last choice is remembered). The summary covers the whole conversation,
  splitting long sessions into turn-aware parts plus a merge pass, and lays
  out the goal, how requirements changed, decisions, completed work and
  verification, open items and handoff notes. Progress shows the stage,
  elapsed time and part k of n; runs keep going while you navigate and can
  be cancelled, retried or regenerated. Results are saved with what they
  covered and which CLI produced them, `[#n]` citations jump to the message,
  an outdated summary is flagged when the session grows, and copy / Markdown
  export are built in. Runs are isolated: Claude Code and Codex save no
  session, OpenCode runs in an app-managed folder that stays out of the
  session list, history, prompts and island, and their usage is not added
  to the ledger. Trae and Antigravity explain why they can't be summarized.
- **Answer Claude's questions on the island.** When Claude Code asks an
  AskUserQuestion, the island shows the options alongside Claude's own
  dialog (single and multi select, a free-text "Other…", several questions
  in turn); whichever side answers first wins, and answering in Claude
  withdraws the island card. A separate zero-dependency `lululumei-ask` hook
  does the answering, so the relay stays silent; Settings → General can
  turn it off.
- **Unread mark on the island.** A finished card that collapses on its timer
  leaves a ✓N mark on the pill until you open it or that session starts a
  new turn, so the island no longer disappears with the news. The pill and
  task list are restyled: per-source icons lit while running, an alert slot
  by priority, and separate running / idle sections.
- **Custom desktop companion.** Settings → General → Desktop companion now
  shows a picker with thumbnails instead of a pack drop-down. Upload one
  image (PNG / JPG / HEIC / WebP, or an animated GIF / APNG, up to 20 MB) and
  it replaces Lulu & Lumei in every state, with the existing breathing / hop /
  sway motions telling the states apart. Each uploaded companion can be
  renamed, can get its own image for working / waiting / done / error /
  sleeping (states without one reuse the fallback chain), and can be deleted
  (it is moved to the Trash). An optional toggle removes a solid background
  on upload. Static images are downscaled to 512 px and stored as PNG; source
  files are never modified.
- **Preset companions.** Packs placed under
  `Sources/EurekaApp/Resources/mascots/presets/<id>/manifest.json` ship with
  the app and appear under "Presets", after the built-in Lulu & Lumei. They
  use the same manifest format as user packs and are read-only in the UI.

### Changed

- **Usage opens on an Overview tab.** The detail tabs sit right under the
  shared filters, charts live on Overview, and Models, Projects and the other
  tabs show their table straight under the headline total.
- **Session page fits narrow windows.** The title has its own row; the
  actions collapse to Resume plus a More menu when space runs out, the
  outline hides itself below 640pt, and the stats wrap. Injected turns (task
  notifications, messages relayed from another session, command output) fold
  to one muted line and no longer appear in the outline or the prompt count.
- **Same-name skills and MCP servers expand per copy**, each with its own
  toggle, edit and delete, and knowledge card grids adapt their column count
  to the window.
- **Settings are grouped by purpose** (task notifications, display and
  limits) with every switch aligned in one trailing column and capped slider
  widths. About and Advanced settings get framed cards and themed buttons in
  Neo-Brutalism.
- Agents that can't be toggled (built-in, plugin-provided, file-less) show a
  Read-only label instead of a switch, with plugin and project scope chips;
  prompt rows no longer re-truncate when hover actions appear; the command
  palette ranks harness background calls last and marks the selection
  clearly.

### Fixed

- Clicking outside the island closes the click-opened task list.
- The AskUserQuestion hook no longer hides Claude's own question dialog
  (it runs under PermissionRequest; earlier PreToolUse installs migrate on
  launch).
- Packs without gaze frames (any custom pack) no longer freeze their caption
  and motion while the pointer is near the companion.

## [0.37.0] - 2026-10-19

### Added

- **Interface language, English by default.** Settings → General → Language
  switches between English and Simplified Chinese immediately. The choice is
  stored on this Mac. A fresh install, and any install that has never chosen
  a language, comes up in English. Health-registry names stay stable keys and
  are translated only where they are shown.
- **opencode 2.x sessions, including OpenChamber's bundled `opencode serve`.**
  opencode 2.x writes only `session_v2` + `session_message`, so live cards,
  usage and the session list missed every 2.x session. Those tables are now
  tailed with their own watermark (no hooks needed), their usage and tool
  calls are counted, and their messages open in the session viewer. Rows
  copied over from 1.x during the upgrade are not counted twice.
- **Harness background calls fold into one row.** Memory compaction,
  branch-name generation and similar headless prompts used to appear as
  sessions of their own. History now shows one "N background calls" row per
  day, the session list one per group (everything stays visible while
  searching), and the day counts, header total and sidebar badge count only
  sessions you started. The prompt library treats them as noise.
- **Same-name skills take one list row.** A skill installed for several CLIs
  is listed once, with the install sources as a row of logos.

### Changed

- **Session page redesign.** The transcript has role avatars (your initial
  for the user, the agent's logo and product name for replies), message
  cards with clear separation between consecutive replies, and stats laid out
  label over value. Artifacts produced by the session are chips, the resume
  command sits in its own strip with a copy button, the session list is
  narrower with a two-row toolbar, and the transcript search is wider.
- **Neo-Brutalism reaches every page.** Buttons, menus, round toolbar
  glyphs, switches, segmented pickers, filter chips, count chips and pane
  headers now have a hard-edged form (ink outline, flat fill, offset shadow)
  instead of falling back to system controls. Usage and Limits cards get the
  ink frame and shadow, progress bars are flat, and main-window text uses
  Space Grotesk / Space Mono throughout. The classic style is unchanged.
- Costs use one format everywhere on the usage page, token counts gain a
  billions tier, Neo-Brutalism's gold no longer sits next to the failure red,
  and the session header shows its start time without year and seconds.
- Code comments are English only, enforced by `make lint-comments`; the
  repository gains bilingual contributing and workflow guides.

### Fixed

- **Claude Code desktop sessions finish.** Desktop transcripts never write
  `turn_duration`, so hook-less sessions looked like they ran forever and were
  reaped as interrupted after 4 hours. A main-chain `end_turn` reply and the
  user-interrupt line now end the turn, short turns between two polls get
  both a start and a finish, and hooks plus transcript no longer produce two
  cards for the same turn.
- **The context gauge no longer runs past 100%.** Models missing from the 1M
  table (opus-4-7, sonnet-5-5) were measured against the 200K default, so a
  211.8K session read 105.9% and its bar spilled out of the card. Both are
  now listed as 1M, and usage past the listed window steps the window up
  instead of overflowing, both on the session card and in the island's ctx%.
- Relative times and session dates follow the interface language, English
  sort tabs no longer truncate in the session list, and a scan finished a
  moment ago reads "just now" instead of "in 0 sec".

## [0.36.0] - 2026-10-16

### Added

- **Codex notify no longer refuses an occupied slot — it chains.** Codex
  allows a single top-level `notify`. When another program already holds it
  and its value is a plain single-line string array, installing rewrites it
  to `["<relay>", "codex-notify", "--chain", <original argv…>]`: the relay
  hands the payload to the original program first (without waiting for it),
  then records the event. Uninstalling restores the original line. A value
  that cannot be parsed with certainty is still left untouched.
- **Parquet reader and `eureka --parquet-inspect <file>…`** to decode the
  audit archive locally and print rows and schema per file; the archive is
  now verified round-trip in the test suite.

### Changed

- **The relay is installed as `bin/lululumei-relay`.** The stable path that
  hooks and notify configs reference is now
  `~/Library/Application Support/Eureka/bin/lululumei-relay`, a
  product-prefixed name nothing else on the machine is likely to share. The
  old `bin/eureka-relay` is kept as a symlink to it, so configs written by
  earlier versions keep working; the Integrations page shows them as
  "legacy name" and switches them to the new name on update (or on the
  automatic post-upgrade refresh). Any other path mismatch is still never
  rewritten without asking.
- **Audit archive files are named after their day**:
  `dt=YYYY-MM-DD/audit-events-YYYY-MM-DD.parquet` (chunks past the row cap
  get `-2`, `-3`, …) instead of `part-NNNN.parquet`, so a file downloaded on
  its own still says what it holds. Files written by 0.35.0 are renamed in
  place; a stale legacy duplicate never overwrites a newer file.

### Fixed

- **Usage trend chart fits its data on the "All" period.** The axis domain
  started at 1970, crushing every bar against the right edge under thousands
  of overlapping ticks. The domain now starts at the first day with data,
  ticks are spaced to at most eight labels, and spans longer than a year are
  labelled by month and year.

## [0.35.2] - 2026-10-16

### Fixed

- **Dynamic Island pill never wraps its text again.** A two-digit task count
  used to render as a vertical "3/0", a cross-day start time such as
  `10/10 13:49` broke onto a second line, and in the waiting state the count
  could be pushed out of the pill entirely. Each wing now drops its least
  important piece (the "claude" word label, then the subagent marker) before
  anything wraps.
- **Usage page: the source filter now applies to 项目统计.** Picking a source
  chip left the project table on all-source numbers while the chip stayed
  highlighted. The weekly report keeps its own per-source breakdown and says
  so in its header instead of silently ignoring the chip.
- **Weekly report weeks start on Monday**, matching the "本周" period above
  it. On a Sunday-first calendar the report covered a different seven days
  than the dashboard period on the same page.
- **Expired rate-limit snapshots are no longer shown as live.** A week-old
  Codex snapshot drew 9% / 26% bars with past-tense reset labels and pinned
  the same dead 9% on the sidebar badge and menu bar. Windows whose reset
  time has passed are dimmed and marked "已重置，快照过期", and the badge
  skips them.
- **Backup "test connection" shows running, success and failure as distinct
  states** (spinner / green / red) instead of one grey line; a keychain write
  failure is reported inside the configuration sheet.
- **Clearing the full-text search index asks for confirmation**, like the
  audit page's clear does.
- **Disabled Skills / MCP / Agents cards no longer ghost their text** in the
  Neo-Brutalism style. The hard shadow was cast by the whole card including
  its text; it is now a plain shape behind the card. The classic style is
  pixel-identical.
- **Settings → 通用 no longer shifts off the window** on narrower windows: the
  interface-style picker wraps instead of forcing a single ~900pt row.

## [0.35.1] - 2026-10-14

### Fixed

- **Codex session transcripts show user and assistant messages again.**
  Current Codex (Desktop, the TUI, and the Chrome extension) writes those
  turns as `item_completed` records (`UserMessage` / `AgentMessage`). The
  reader still looked only for the older `user_message` / `agent_message`
  strings, so the session page kept tool trails and the User / Assistant
  filters rendered blank. Chrome-extension tab boilerplate is folded down to
  the actual request, attached images are noted by filename, and imported
  external-agent tool protocol lines are not shown as replies. Older
  rollouts that still use the string fields keep working.
- Release packaging accepts the Swift 6.4 resource bundle layout, where
  `pricing.json`, fonts and mascots live under `Contents/Resources`.

## [0.35.0] - 2026-09-24

### Added

- **Audit trail archive to S3 as Parquet** (off by default — Settings →
  Backup → Configure). Audit records are written as one Parquet file per UTC
  day and uploaded with your regular backup to
  `<prefix>/<host>/eureka/audit/dt=YYYY-MM-DD/`, ready to query with Athena,
  Trino or DuckDB (templates in `Scripts/analytics/`).
  - *Redacted before upload*: authorization headers, secret-looking
    environment variables, password flags, credentials in URLs, common API key
    formats and anything typed into a process's stdin are replaced with
    `[REDACTED]`. Commands and paths otherwise stay intact. The local database
    is not modified.
  - *No more silent history loss*: with archiving on, local retention only
    deletes whole days that are confirmed uploaded. If uploads keep failing,
    records are kept past the retention window instead of being dropped.
  - Only days that actually changed are rewritten (for example when Codex
    fills in an exit code afterwards), so each backup round uploads little.
  - The Parquet writer is built in (no new dependencies) and was checked
    against Apache's reference reader on 54,000 real records.

### Fixed

- README: Codex audit records come from its rollout files, not the hook
  channel.

## [0.34.1] - 2026-09-24

### Fixed

- **Removed the experimental Antigravity quota card — its numbers were
  wrong.** Antigravity's real quotas are a weekly and a 5-hour limit per model
  group (Gemini / Claude + GPT), which `agy` fetches online and never writes
  to disk. The IDE cache the card read holds an older per-model value that
  doesn't match them: it showed 0% used while `agy` reported 27% of the weekly
  Gemini quota gone. The app also no longer opens that IDE database at all.
  Experimental Antigravity **usage** statistics are unaffected.

## [0.34.0] - 2026-09-24

### Added

- **Experimental Antigravity usage and quota** (off by default — turn it on
  in the Limits panel). Antigravity keeps everything in undocumented
  protobuf, so both readers decode it by structure and hide themselves when
  anything doesn't parse:
  - *Usage*: per-call input / output / cache-read tokens from each
    conversation database, priced from the public catalogs (e.g.
    `gemini-3.8-flash`). The field mapping was checked against local data:
    thinking + response tokens equal output tokens on every one of 1,248
    calls. Databases are read from a temporary copy, never opened in place.
  - *Quota*: the per-model remaining quota and plan that the Antigravity IDE
    caches locally, shown as a Gemini gauge and a Claude / GPT-OSS gauge.
    Only the quota fields are decoded — the account name and email stored
    next to them are never read into the app. The cache only refreshes while
    the IDE is running, so the card is often marked stale.

## [0.33.0] - 2026-09-24

### Added

- **Grok usage and cost.** Grok 1.0.4x records each turn's per-model token
  usage in `updates.jsonl`; those turns now land in the usage ledger, and
  Grok appears in the dashboard's source filter. Cost is Grok's own
  self-reported figure (`costUsdTicks`), because its `*-build` models have no
  entry in the public price catalogs — pricing them as plain `grok-4.7` would
  overstate the cost by about 2.5×. Checked against Grok's per-session
  `usage.json`: 12 of 13 sessions match exactly; the 13th differs only by a
  final turn that `usage.json` had not recorded yet.

### Fixed

- The request log priced rows without their provider, so a model used
  through a subscription plan could show a different per-row cost than the
  same row in the model table.

## [0.32.0] - 2026-09-24

### Added

- **Model prices now come from live public catalogs instead of a hardcoded
  table.** Costs are resolved from [LiteLLM](https://github.com/BerriAI/litellm)
  and [models.dev](https://models.dev), fetched once a day (plain GETs of
  public files, no user data; jsDelivr mirror when GitHub raw is blocked).
  New models like `gpt-6-sol` / `gpt-6-astra` are priced the day the catalogs
  list them — no app release needed.
  - *Offline-safe*: a failed or invalid fetch keeps the last good catalog
    (disk cache → bundled release-day snapshot → handwritten table). Remote
    data is size-capped and validated; a catalog that shrinks by half is
    rejected.
  - *Matching*: model names are normalized (date / `-thinking` / `-256k`
    suffixes, `glm-5-2` ↔ `glm-5.2`, `k3` → `kimi-k3`) and looked up by the
    provider you actually used, then by the model's vendor. Reseller prices
    (OpenRouter, Poe…) are only used when you route through that reseller.
  - *Subscription plans* (Kimi Code, GLM / Volcengine coding plans) show the
    vendor's pay-as-you-go **API-equivalent** cost, like Claude Max already did.
  - *Settings → Advanced → 模型价格*: fetch toggle, catalog status, "update
    now", and a list of unpriced / estimated models with a copyable override
    template. Hovering a cost in the model table shows where the price came
    from. `pricing.json` is now a top-priority override layer (no longer a
    full replacement) and accepts `providers` aliases for custom proxies.
- Usage records now keep the billing **provider** (OpenCode history is
  backfilled; Codex, Hermes and ZCode record it going forward), so the same
  model via a coding plan and via pay-as-you-go are priced — and listed —
  separately.

### Fixed

- **Several prices were silently wrong because unknown models fell back to a
  family prefix.** Historic costs are re-priced automatically:
  `claude-opus-5` drops to about a third ($15/$75 → $5/$25), `claude-opus-5-5`
  is $4/$20, `claude-fable-5*` doubles ($5/$25 → $10/$50), `claude-sonnet-5`
  is $2/$10, and `gpt-5.6-sol` rises from gpt-5's $1.25/$10 to $4/$20.
- A data race where the dashboard read the price table on the main thread
  while the usage queue replaced it.

## [0.31.1] - 2026-09-24

### Fixed

- **The usage page no longer shows a stale "扫描失败: database is locked"
  forever.** The scan error was only ever set, never cleared, so a single
  transient lock timeout (another connection's write transaction outliving
  the 5s busy timeout, e.g. during warm-up or a large full-text index run)
  stayed on screen until the app restarted. A successful scan now clears it,
  so a one-off contention disappears on the next tick.

## [0.31.0] - 2026-09-05

### Added

- **Prompt library is now reuse-first, not a raw log.** Field data (2,395 local
  prompts) showed ~30% pure noise (`<command-name>` echoes, "继续"-style
  filler) and zero use of the passive annotations — so the surface was
  rebuilt around a reuse loop:
  - *Noise control*: extraction now strips injected blocks
    (`TurnSlicer.realPrompt`), drops pseudo-user messages and bare slash
    commands, and truncates >64K pastes; existing noisy rows are never
    deleted, just classified and hidden (in-memory `PromptClassifier`:
    noise/trivial/followup/instruction/paste — no schema change).
  - *Three-section list*: 收藏 (user assets) → 高频重复 (fingerprint clusters
    with ×N / cross-project badges, expandable — prime skill candidates) →
    最近, with trivial/paste/noise folded behind a "显示全部" toggle
    (search always sees everything). Weekly-report asked counts exclude
    legacy noise via a matching SQL predicate.
  - *Reuse actions*: launch a new session in Terminal with the prompt
    (claude/codex, POSIX-safe quoting incl. multi-line via `$'\n'`),
    and **graduate a prompt** into a skill (full SKILL.md, any of the 14
    sources) or into a persistent **instruction**: a section appended, with
    a backup, to the file the agent actually loads every session —
    `~/.claude/CLAUDE.md` for Claude, `~/.codex/AGENTS.md` for Codex (or
    `AGENTS.override.md` when that exists, because Codex only loads the first
    of the two) — landing on the Instructions page where those files are
    indexed. An earlier cut wrote Claude's into `~/.claude/memories/`, a
    directory Claude Code never reads (the official `.claude` directory
    reference lists no such folder). The document bodies (SKILL.md
    frontmatter escaping, the append) are built by
    `EurekaInstall.PromptGraduationDocument`, pure text with unit tests.
- **Weekly report gains a 提问 line.** How many prompts you asked this week
  (legacy noise rows excluded) and the prompts you reused most (by copy or
  launch), in both the dashboard card and the exported Markdown.
- **Claude's `.claude/rules/` directories are indexed as instructions.**
  Claude Code loads `~/.claude/rules/**/*.md` (user level) and
  `<repo>/.claude/rules/**/*.md` (project level) every session — path-scoped
  rules with `paths:` frontmatter on demand — but the Instructions tab only
  knew about `CLAUDE.md`. Both directories now appear there, following the
  official semantics: `.md` files discovered recursively, symlinked shared
  rule directories followed, cycles guarded by real-path tracking, dangling
  links skipped. Each rule shows as its path inside `rules/` (e.g.
  `frontend/style`), global or attributed to its repository.
- **Prompts are now evaluated by their actual consequences.** Every prompt's
  full aftermath lives in the transcript, so evaluation is behavioral, not
  textual: (1) the existing per-turn `TurnDiagnostics` engine (7 rules —
  explore-heavy, reread, rework, retry, file churn, clarification — each with
  an actionable advice string) grades the turn the prompt triggered; (2) a new
  post-turn layer detects **corrective follow-ups** (a tightened lexicon:
  "不对/重来/理解错/revert…") and **reformulations**, disambiguated
  Hassan-style into struggle (re-asking the same thing in different words —
  counts against) vs. exploration (expanding the ask — doesn't), using an
  overlap coefficient over CJK-bigram/word tokens; (3) static structure hints
  (acceptance criteria / named file paths / deictic openers / sectioning) as
  advisory-only. No mystery composite score: three severity tiers with
  evidence and advice. Escalation: corrective or struggle → at least notice;
  corrective + struggle, or corrective + error ending → bad. Results are
  computed in the extraction pipeline (single shared transcript parse) and
  stored in a rebuildable derived table (`prompt_eval`, schema v24), so
  browsing costs nothing. Per-source capability tiers degrade gracefully:
  full diagnostics (claude/codex/qoder) → step counts only (toolNote
  sources) → follow-up signals only (gemini/grok) → excluded
  (antigravity/trae). Surfaced where reuse decisions happen: severity dots
  with the primary issue on rows (only when flagged), an "实际效果" evidence
  card in the detail page, a "最费劲" sort, and "N 次费劲" badges on
  high-frequency groups. Field-validated on 1,061 local prompts: 15% flagged,
  file-churn and struggle-reformulation the top signals.
- **"Load all" for extra-long sessions.** The transcript budget was 2,000
  entries with tool steps counted in, so a 13k-line session silently stopped
  at message 1,241 — the TOC listed 430 prompts while the session actually
  had 663. The default budget is now 20,000 (parsing already reads the whole
  file; the cap only guards pathological files), and when a session still
  exceeds it the orange "仅显示前 N 条" badge gains a "加载全部" button that
  reloads without any cap. Full-text indexing and prompt extraction inherit
  the raised budget, so their tails are no longer silently missing either.
- **One-click repair for memory-index drift.** The library detail's drift
  notice ("索引与目录不一致") gains a repair button: entries missing from
  `MEMORY.md` are appended as standard `- [title](file.md) — hook` lines and
  index lines pointing at deleted files are removed. The rewrite reads the
  full index file (the scanner's 64KB head cap must not truncate a rewrite),
  is conservative (only list lines whose links are all dangling are dropped),
  backs up `MEMORY.md` first, and is idempotent.
- **Skill propagation can now overwrite-update.** The cross-tool matrix on
  the skill detail page previously refused same-name targets, so versions
  could never be re-aligned across agents. Tiles whose target has a same-name
  *user* skill now offer "覆盖更新": the new version is staged in a hidden
  directory, the old version goes to the Trash (recoverable), and a target
  living in the disabled area is updated in place without silently
  re-enabling it. Bundled skills are never touched.
- **Hermes per-skill usage counts.** Hermes' message stream carries no skill
  events, so its skills always showed zero hits. Its own
  `skills/.usage.json` counter file (verified shape, 6-digit-microsecond
  timestamps) now feeds the all-time skill stats; audit-derived rows still
  win when both exist.

### Fixed

- **The island can no longer be pinned open by a flood of finished cards.**
  One failed `MAX(rowid)` read on opencode's event table (a transient I/O or
  lock hiccup) was interpreted as "the table shrank", the tailer reset its
  watermark to zero and replayed all 25,571 historical events as live: hundreds
  of finished cards queued up (the badge read "还有 100+ 条通知"), each held the
  island open for its full dismiss window, and 22 sessions from July/August
  were resurrected as running only to be reaped as "interrupted" a minute
  later. Three layers now stand in the way: a failed watermark query keeps the
  watermark and retries next tick, a genuine rowid regression re-baselines
  without replaying, and opencode events are stale-checked against their own
  timestamps like every other source (historical completions go to history and
  usage only). Independently, the card queue caps pending finished / notice
  cards at 5 (oldest dropped, history keeps everything); waiting and alert
  cards are exempt.
- **Removing a prompt from the library now sticks.** "移除" deleted the row,
  and the next incremental extraction of a still-active session re-inserted
  it, so removed prompts came back as soon as you kept chatting. Removal is
  now a soft delete (`hidden_at` on the `prompts` row, an idempotent column
  add with no schema bump and no derived-table rebuild): the row stays to
  block the re-insert, and every read path — list, favorites count, detail
  lookup, weekly report — filters it out. Removing also updates the in-memory
  state right away (group ×N counts, favorite / folded counts, evaluation
  cache) instead of waiting for the next scan.
- **TOC ordinals were truncated for long sessions.** The entry number sat in
  a fixed 16pt circle, so three-digit ordinals rendered as "4…". The badge is
  now a capsule that grows with the digit count.
- **Session titles reveal their full text on hover** in both the list rows
  and the detail header, and the session-list / TOC split dividers gained
  real travel (list pane up to 620pt, TOC up to 560pt) — the previous ranges
  were so narrow that dragging felt inert on wide windows.

### Performance

- **Full-corpus rescans no longer balloon memory to gigabytes.** After the
  v24 migration wiped derived tables, the app re-parsed every transcript in
  one background block — and every `JSONSerialization` line parse leaves
  autoreleased bridged objects that only drain when the block ends, which
  pushed the process to an observed 5.5GB. `autoreleasepool` drains are now
  in place at every accumulation point: per line in the shared JSONL reader,
  per session in the prompt extraction/evaluation loop and the full-text
  indexer, and per file/scanner across all eleven usage scanners. Measured:
  parsing 162MB of transcripts plus 1,600 turn evaluations now peaks at
  ~440MB RSS (including runtime overhead) instead of accumulating without
  bound.
- **The Prompts tab no longer builds every row eagerly.** The list was a
  plain `VStack` — with thousands of extracted prompts, opening the tab
  constructed them all on the main thread. It is now a `LazyVStack`, and the
  per-render O(N) source-count dictionaries are computed once per body
  evaluation instead of once per filter chip.
- **Prompt search is debounced (250ms) and filtered off the main thread**,
  with a generation guard so stale results are dropped; the full-text
  lowercased scan grows with the library and was previously run per
  keystroke on the main thread. Extraction moved from `.userInitiated` to
  `.utility` so the first full-library scan doesn't compete with the UI
  during launch warm-up.
- **In-session search no longer rescans the transcript per visible row.**
  Match ids were a computed property re-evaluated inside every row closure;
  they are now state computed once per query change (debounced, off-main)
  with an O(1) set lookup for row highlighting — noticeable on "load all"
  sessions with tens of thousands of messages.

## [0.30.0] - 2026-08-23

### Added

- **Prompt library: every question you've ever asked, in one place.** A new
  "Prompts" tab in the knowledge section extracts user prompts from session
  transcripts across all 12 readable sources (Claude, Codex, OpenCode, Grok,
  Kimi, Gemini, Qwen, Hermes, CodeBuddy, Qoder, Cursor, ZCode) and turns them
  into a browsable, searchable, reusable library. Extraction is incremental
  (only sessions with new messages are re-parsed), favorites and tags are
  user-owned facts that re-extraction never overwrites, and copying a prompt
  tracks its reuse count. Each entry links back to its originating session at
  the exact message position. The ⌘K command palette gains a "Prompt"
  category (metadata + full-text hits), and prompt bodies feed the unified
  knowledge search index.

## [0.29.0] - 2026-08-22

### Changed

- **Session chat records now read as a natural transcript.** User messages
  previously sat in right-aligned iMessage-style bubbles with a tail corner
  and a visible border around every message, while assistant replies floated
  borderless - the contrast made the conversation feel like a chat widget
  rather than a document. Both roles now flow left-aligned in a single
  column, each introduced by a compact role header (icon + label + timestamp
  that is always visible + a copy button that fades in on hover). User
  messages get a very subtle brand-tinted background with no border in
  normal state; assistant messages remain as flowing text. All corner radii
  now use the theme system (`Theme.radius.container`), so the neo-brutalism
  style renders with its hard 5pt edges and the classic style with 10pt
  rounded corners. The floating timestamp capsule overlay is gone.

## [0.28.0] - 2026-08-22

### Added

- **Remote MCP servers can now be installed into Codex.** The remote TOML shape
  is verified on a real machine (a bare `url` key enables the server), so the
  install matrix no longer blocks remote definitions for Codex: the
  `Authorization` header maps to the official `bearer_token` field (reads back
  as a complete header so probing keeps HTTP semantics). Other headers still
  refuse — their TOML shape is unverified — and grok stays blocked pending
  evidence.
- **Project-level `.mcp.json` installs.** Project-scoped configs were read-only;
  the new-server form now has a project chip (repo picker fed by the same
  discovery roots the scanner uses, plus a browse fallback) and the detail-page
  matrix has a project tile. Claude's `.mcp.json` and Cursor's
  `.cursor/mcp.json` are both supported; both are dedicated small files and are
  created when missing, with parent directories as needed.
- **Batch probing with progress.** The MCP list gains a "检测全部 / 检测当前源"
  bar that walks the filtered entries serially with live progress and a cancel
  button; issuing a new probe cancels the old batch. Probe snapshots older than
  7 days now read as stale — gray health dot in the list, explicit marker in
  detail views.
- **Per-server call drill-down and idle cleanup.** The MCP detail page has a new
  activity card: a 30-day mini bar chart, the recent/total call counts, and the
  top tools by invocation. The 30-day idle hint now has a matching "从所有源移除"
  action that removes the server from every configured place (backup first,
  per-place results).

### Fixed

- **Multi-line TOML `args` arrays are parsed.** Grok writes `args` across
  multiple lines, which the line-level parser silently dropped — the list showed
  the bare command without arguments and drift checks skewed. The indexer and
  the edit-form reader now accumulate lines until the array closes (quote-aware
  bracket matching, whole-line comments skipped, malformed values abandoned on
  EOF or a section header).
- **The session TOC is resizable and reads naturally.** The conversation
  directory pane had a hard-coded 190pt width in a plain HStack — it now lives
  in an HSplitView (160–360pt) matching the list-pane interaction, wraps entries
  up to three lines with tail truncation, and rows gain hover feedback plus a
  count in the header.
- **Session refreshes are no longer dropped mid-scan.** A refresh request
  arriving while the 14-source index scan was running was silently discarded, so
  switching to "全部时间" during a scan left the tab showing the 30-day window
  with no way to re-trigger. Refreshes now coalesce and re-run when the scan
  finishes; the header shows a live indexing indicator so re-scans are visible
  even with data on screen.

### Changed

- The connection probe now declares MCP `2026-07-28` (the finalized
  specification) instead of `2025-11-25`; servers answering with an older
  version still connect and the negotiated version is used for subsequent
  requests, as before.

## [0.27.1] - 2026-08-20

### Fixed

- **Sessions silently disappeared from the session manager.** The per-source
  index kept only the 300 most recently modified sessions (2,000 in the
  all-time range), so long-running conversations got pushed off the tail of
  the list by newer sessions — a 300+ turn session could vanish even though
  its `.jsonl` was still on disk. The caps are gone: the 30-day view now
  lists every session in the window and the all-time view lists everything
  (session cost/prompt lookups were already chunked and the list renders
  lazily, so large lists stay smooth).

## [0.27.0] - 2026-08-20

### Added

- **MCP tab: every CLI's MCP servers in one place.** A new knowledge tab indexes
  the MCP configuration of all supported agents side by side — one row per
  definition; the same server name across sources folds into a detail page with a
  cross-source install matrix. Create servers via quick-install (paste a command,
  a URL, or a whole `mcpServers` JSON blob), edit definitions in place, toggle or
  remove them per source, and copy a server to other agents in one click. Every
  write keeps a `.bak.eureka` backup; the UI shows only key *names* — secret
  values never leave the local config files.
- **Click-only capability probing and authorization.** "重新检测" speaks MCP
  2025-11-25 (remote handshake or a brief stdio launch that exits after reading
  the lists) and persists the tools / prompts / resources inventory with its
  per-round schema-token cost; servers that are never called for 30 days get an
  uninstall hint. The auth router tells you whether a server needs browser OAuth
  (with dynamic client registration and a pre-registered `client_id` fallback),
  a static header key, or environment variables — tokens live in a dedicated
  macOS Keychain service used only by the app's own probing. Same-name servers
  with conflicting definitions surface as drift in the audit page's consistency
  card.
- **One-click skill propagation across agents.** The skill detail matrix and the
  consistency card's gap rows can now copy a skill to other agents' skill roots —
  user directories only, no config files touched, existing skills are never
  overwritten.
- **Analytics snapshot rides along with cloud backup.** Each sync materializes a
  compact SQLite snapshot of the three fact tables (`usage_records` /
  `task_history` / `tool_calls`) and uploads it under `eureka/db/`, rebuilt only
  when the tables actually change. Example DuckDB queries ship in
  `Scripts/analytics/`.

### Changed

- The context breakdown's MCP share now uses the schema tokens measured by the
  probe instead of a flat per-server constant (unprobed servers fall back to the
  constant), and TOML config parsing no longer double-counts `.env` /
  `.tools.*` sub-sections as extra servers.

## [0.26.2] - 2026-08-15

### Fixed

- **Large blank gaps inside the history day groups.** A running session's merged
  history row shares its identity (`source:sessionId`) with the pinned running row,
  and duplicate identities inside one `LazyVStack` make SwiftUI render the later
  occurrence as an invisible placeholder — a big stretch of empty space in the
  middle of the group. Day groups now exclude sessions that are currently running
  (they are already pinned on top); their history rows return once the session
  stops.

## [0.26.1] - 2026-08-15

### Fixed

- **ZCode session detail card still showed the character estimate after 0.26.0.**
  The last-turn reader assumed rollout lines fit in a 64KB tail window, but every
  zcode line embeds the full request conversation (250–470KB measured locally), so
  no complete line ever surfaced and the card silently fell back to estimation with
  the built-in window denominator. The reader now walks back from the end of file in
  growing chunks (256KB → 16MB cap) and locates the last structural
  `"usage":{"inputTokens":…}` snippet byte-wise — quotes inside JSON strings are
  always escaped, so the bare pattern can only be real structure, never conversation
  text. The model id rides along for the window lookup, so the card shows the real
  23.4% · 1.00M immediately, even before the usage ledger row lands.

## [0.26.0] - 2026-08-15

### Added

- **ZCode plans and subagent profiles now show up in the knowledge panels.** Plan-mode
  documents (`<repo>/.zcode/plans/plan-sess_<id>.md`) are indexed in place like Hermes
  plans — no materialization — with the owning session linked straight from the filename.
  The Agents tab lists the subagent profiles actually observed in ZCode's run records
  (`~/.zcode/cli/agents/<sess>/agent_*/metadata.json` `profileSnapshot`, deduplicated by
  profile id, latest snapshot wins) since the built-in profiles never hit disk as files.
  Project-level skill roots `<repo>/.zcode/skills` and `<repo>/.agents/skills` are now
  scanned alongside the shared user-level skills.

### Fixed

- **ZCode token accounting and context usage misread the usage semantics, roughly
  doubling both.** ZCode's rollout reports OpenAI-style usage — `inputTokens` already
  includes cache reads (`cacheReadTokens ⊆ inputTokens`, `totalTokens = input + output`)
  — but was booked Claude-style. The usage ledger now subtracts cache reads before
  insert (verified 7.15M real vs 14.14M previously booked locally; schema v22 forces a
  full rescan on upgrade so historic rows self-correct). Live island ctx% uses
  `input + output` as the numerator instead of summing all four counters, and the
  session detail card reads the real last-turn total from the per-session rollout
  instead of falling back to a character-count estimate (23.4% actual vs 2.5%
  estimated on a live 1M-window session), resolving the model for the window
  denominator from the rollout when the ledger row hasn't landed yet.

## [0.25.1] - 2026-08-15

### Fixed

- **ZCode context-window percentages now use the app's own model catalog.** The ctx%
  denominator reads the per-model `limit.context` from `~/.zcode/v2/config.json`
  (e.g. GLM-5.3/5.2 = 1M, GLM-5-Turbo = 200K) — the value ZCode itself maintains —
  instead of the conservative 128K placeholder shipped in 0.25.0, which understated
  ctx% by up to 8x. Applies to both live island context updates and the session
  detail card; if a model has no configured limit, no percentage is shown rather
  than guessing a denominator.

## [0.25.0] - 2026-08-15

### Added

- **ZCode support as the 14th agent source.** Live island cards, token accounting and
  session browsing for Z.ai's coding agent, whose CLI keeps everything under `~/.zcode/cli`:
  the shared session database (`db/db.sqlite`, read-only) drives the session browser, and the
  per-session append-only model-IO stream (`rollout/model-io-sess_<id>.jsonl`) is tailed for
  live lifecycle events and per-request usage (subagent streams included; `glm-` models are
  token-counted at $0 like other plan-based sources). Subagent snapshots come from
  `agents/<sess>/agent_*/metadata.json`. Skills live in the shared `~/.agents/skills`.
  Cloud backup adds a strict whitelist of `cli/rollout`, `cli/agents` and `~/.agents/skills`
  — `~/.zcode/v2` (credentials) and the session database itself are never included. The
  CLI-tools page reports the version from `/Applications/ZCode.app`. Branding ships the
  official Z.ai mark in light/dark variants.

## [0.24.1] - 2026-08-15

### Fixed

- **Context-window percentages now use the session's own window where the data carries it.**
  Codex sessions read `model_context_window` from the last `token_count` rollout event, and
  Kimi sessions read the per-model `max_context_size` from `~/.kimi-code/config.toml` — the
  user-configured value that already follows the subscription tier. Sources without a
  session-side window keep falling back to the builtin table.
- **The builtin context-window table learns the models that were silently mis-measured.**
  Kimi K3 (1M, plus its 256K `k3-256k` tier variant), the Kimi K2 family (256K), and the
  enterprise-unlocked 1M Opus models (`claude-opus-5`, `claude-opus-4-8`) previously fell
  through to the 200K default, overstating ctx% by up to 5x.

## [0.24.0] - 2026-08-15

### Added

- **Context usage card on the session detail page.** Below the overview card, a large
  percentage shows how full the session's context window is, with `X / Y tokens used` and a
  five-segment stacked bar (system prompt / tools & subagents / messages / connectors & MCP /
  skills). The card is collapsed by default and expands to a per-category legend; when the
  total is not a real measured value it carries a gold "estimated" badge, and when no data is
  available the card simply does not appear. Real last-turn totals are read from the tail of
  the transcript for Claude, Qoder, Kimi, Codex, Gemini, Qwen and CodeBuddy; category sizes
  are estimated per source (skills count only SKILL.md frontmatter, MCP counts servers,
  memory files count in full) and reconciled so the segments sum exactly to the real total.
  The window denominator comes from the existing per-model context-window table, keyed by the
  model with the most tokens in the session.
- **Redesigned History page.** A stacked bar chart on top shows task volume over the last 14
  days by outcome (success / failure / interrupted, with per-outcome totals in the legend);
  the timeline groups into Today / Yesterday / Earlier this week / Earlier; the window grows
  from the latest 50 entries to the last 14 days capped at 200; and a new header button
  exports the 14-day history to CSV in `~/Downloads` (per-turn, matching the weekly report).
- **Running group pinned on top of History.** Live tasks appear above the timeline with a
  spinning arrow in the brand color, elapsed runtime, and the session's start time.

### Changed

- **History entries are merged per session.** Turns of the same session no longer flood the
  list as look-alike duplicates: one row per session shows the session start time (emphasised
  in a right-hand stats column), the summed duration across turns, total tokens, and an "N
  turns" badge for multi-turn sessions. The outcome icon gained a text label. Merging is a
  presentation-layer change only — the database, CSV export and weekly report keep their
  per-turn semantics. The header count now reads "across N sources · M sessions".
- The sidebar History tab carries a count badge (hidden at zero).

### Fixed

- Grok ingest tests no longer depend on the wall clock: the fixture's fixed `last_active_at`
  used to fall out of the default 30-day indexing window as time passed.

## [0.23.0] - 2026-08-08

### Added

- **Trae is the thirteenth supported agent.** Both installs are covered as one source: Trae CN
  (`~/.trae-cn` + `~/Library/Application Support/Trae CN`) and international Trae (`~/.trae` +
  `.../Trae`). Skills (user, both `builtin_skills` and `builtin/global/skills`, and
  `<repo>/.trae/skills`), memory, instructions, plans, sessions, project-scoped discovery, the
  audit trail, cloud backup and the About page's CLI card all cover it, with its own brand mark
  in TRAE mint (`#32F08C`).
- **Trae hooks integration** (Settings → Integrations, opt-in, off by default). Trae CN ships a
  Claude-Code-compatible hook runtime — same `hook_event_name` / `session_id` / `cwd` /
  `tool_input` stdin payload and the same `hookSpecificOutput` / `permissionDecision` /
  `additionalContext` / `stopReason` output contract — so `eureka-relay` gained a `trae-hook`
  subcommand that is byte-for-byte the `claude-hook` path, and `ClaudeHookDecoder` /
  `ClaudeAuditDecoder` are now parameterised by source instead of duplicated. Managed events:
  `UserPromptSubmit`, `Stop`, `PreToolUse`, `PostToolUse`, `PreCompact` and `PostCompact` (the
  last is Trae-only; it maps to a tool-less heartbeat so the island's "compacting" state clears).
  The installer follows the same rules as the Claude and Codex ones: only entries carrying the
  `eureka-relay` marker are added or removed, a shape we cannot parse aborts the write instead of
  overwriting it, and the original file is backed up to `*.bak.eureka.*` first.
- **Trae sessions are reconstructed from its plaintext memory library.** Titles and timestamps
  come from `memory/projects/<encoded>/<YYYYMMDD>/topics.md`, whose blocks are delimited by the
  next block header rather than by newlines (the real file is a single line with no trailing
  newline, and consecutive blocks can be adjacent). A session spanning several day directories is
  merged into one entry, and the summary from the latest `topic_summary_time` wins — not the
  first directory the filesystem happens to return.
- `--hooks-status` now also reports Codex hooks and Trae hooks (Codex hooks were missing from
  this output before), and prints the Trae config path.

### Notes

- **Trae has no token accounting, cost, rate limits or message bodies, by construction.** Its
  session database (`ModularData/ai-agent/database.db`) is SQLCipher-encrypted — a 16-byte random
  salt header that `sqlite3` refuses — and Trae writes no plaintext transcript anywhere. It is
  therefore excluded from the usage chips (like Grok / Antigravity / Qoder) and the session detail
  page says so rather than showing a blank body. It is also **the only source with no
  transcript fallback**: without hooks installed, Trae appears in the knowledge surfaces and the
  session browser but never on the island. Trae has no permission-request hook event either, so
  "waiting for permission" is never reported for it.
- **Trae gates hooks per account, so the integration can be inert through no fault of ours.**
  Whether Trae runs hooks at all is decided by a server-side flag —
  `dynamicConfig.iCubeApp.hooks.enable === true`, or a ByteDance-scope account — which is the same
  condition that makes Trae's own **Hooks** settings page visible. With it off, Trae never reads
  `~/.trae-cn/hooks.json`: the log shows `resolve_hooks_config is_ok=true` followed directly by
  `UserPromptSubmit hook completed`, with no `Triggering hook: id=` and no
  `[parse_hooks_config] skipping config file` — our path never appears at all. This was measured on
  the development machine (scope `marscode`, no `hooks` key in the fetched config) across two real
  turns, so **the hook path has not been verified end to end**. The two config *paths* are taken
  from Trae's own code and are certain; the *schema inside the file* is a reasoned guess (Trae's
  payload and output contract are Claude's, and it can `import_claude_folders`), and the binary also
  carries `id` / `if_expr` / `exec_env` / `version` / `matcher` field names that Claude has no
  equivalent for. Getting it wrong is harmless — Trae simply ignores the file — and the settings row
  says up front that Trae must have hooks open for your account. To verify once the flag flips:
  install the integration, run one turn, then
  `grep -E "Triggering hook: id=|Hook execution finished: id=|parse_hooks_config" <ai-agent stdout log>`.
- **Trae backup is a strict whitelist.** Only skills, `user_rules`(`.md`) and the memory library
  are enumerated. `~/.trae-cn` itself is never walked, because `trae-jwt-token` is a JWT and
  `mcp.json` can hold API keys; the Application Support directory is never walked either
  (Cookies plus that encrypted database). Same rule, same reason as Cursor's `state.vscdb`.
- The two Trae installs are **not symmetric**: only CN has hooks and a memory library. The
  international build's `libai_agent.dylib` contains no hooks module at all.
- Trae's memory directory names carry a `--p<N>-<hash>` suffix on top of Claude's lossy path
  encoding. The suffix is stripped and the remainder matched by encoding known repo roots
  *forward*, never by splitting on `-` — adding Trae also caught a real leak in the process, where
  `ProjectRoots.recentCwds` read the real `~/.trae-cn` during tests.

## [0.22.0] - 2026-08-06

### Added

- **⌘K global search** — one palette searches every knowledge surface at once: sessions,
  skills, memories, instructions, and plans. Press ⌘K in the main window, type at least two
  characters, and results arrive grouped by type, matched on both metadata and document
  bodies. ↑↓ moves, Enter jumps straight to the target page with the item already open, Esc
  closes. A session hit from transcript text lands on the exact message. Knowledge bodies
  live in a new FTS5 trigram index that is rebuilt incrementally whenever a knowledge scan
  finishes, so search freshness always matches what the lists show.
- **Recent invoking sessions on skill detail** — the stats section now lists which sessions
  triggered a skill, with call counts and relative times; clicking one opens that session.
  Sessions that no longer exist are greyed out instead of offering a dead jump. Call records
  now carry a session dimension (`tool_calls` gained `session_id`), backfilled automatically
  on upgrade. Per-skill data remains Claude-only.
- **Session artifacts on session detail** — a session now shows what it produced: memories
  written during it and plans materialized from it, each linking to its own detail page.
  Long lists collapse after five entries.

### Fixed

- **Tool and skill call counts were undercounted** — three separate defects: calls sharing
  one message id overwrote each other (Claude Code writes one line per content block, so a
  Skill call followed by a Bash call in the same message lost the Skill), calls seen after
  their message had already been deduplicated were never counted at all, and subagent
  transcripts attributed calls to a synthetic `agent-<hash>` id that resolves to no real
  session. Counting now dedupes per tool-use id independently of usage dedup, and subagent
  calls attribute to their parent session. Locally this corrected skill calls from 68 to 78
  — an exact match against the transcripts — with similar corrections for agent, MCP, and
  tool counts. The derived tables rebuild on upgrade, so historical counts are corrected too.

## [0.21.1] - 2026-08-05

### Fixed

- **Hard-to-read accent text in the Neo-Brutalism style's light mode** — the fluorescent
  cyan/pink block colors were also used for fine text, icons, and badges, where they read
  at only 1.8–2.4:1 against cream/white. Accents now have a darker text tier (≥4.5:1 WCAG
  contrast), the semantic status colors (green/red/warn) are deepened to match, the shared
  neutral grays are warmed so they no longer look dirty on the cream background, and cost
  figures use a flat cobalt instead of the system blue. Fills, chips, and the dark mode
  keep the original fluorescent palette; the classic style stays pixel-identical.

## [0.21.0] - 2026-08-04

### Added

- **Seven selectable color themes** for the main window — Catppuccin, Gruvbox, Nord,
  Solarized, Rosé Pine, One Dark, and Kanagawa — joining 经典 and Neo-Brutalism in
  设置 → 通用 → 界面风格. Palette themes use each ecosystem's official MIT/Apache-licensed
  colors with matching light/dark flavors, keep the classic layout (radii, soft shadows,
  thin borders), and only swap colors. Switching applies instantly.

### Changed

- **The neo-brutalist interface style is now named Neo-Brutalism.** The style is a public
  design language, so the short-lived "Raft" label (another product's name) was renamed;
  existing selections migrate automatically.

## [0.20.1] - 2026-08-04

### Fixed

- **Doubled glyphs on selected chips and tiles in the Raft interface style** — the zero-blur
  hard shadows were painted on views containing text, so every glyph was ghosted at the
  shadow offset (most visible on the selected 全部 filter chip, stat tiles, and the search
  field). Shadows are now painted on the pure shape layers only.

## [0.20.0] - 2026-08-03

### Added

- **Optional Raft interface style** — a second, opt-in visual theme for the main window,
  inspired by [raft.build](https://raft.build/)'s neo-brutalism: a cream `#FFFAEF` background,
  2px ink `#141111` borders, zero-blur offset hard shadows, flat cyan/pink accents with no
  gradients, small radii, and the original Space Grotesk / Space Mono typefaces bundled under
  the OFL license. Pick it in 设置 → 通用 → 界面风格; switching applies instantly with no
  restart. The classic indigo style stays the default and is pixel-identical to before, and
  the dark appearance gets its own warm-black variant with cream lines. The Dynamic Island,
  desktop companions, and per-agent vendor colors are intentionally not themed.
- `--render-shell` now accepts `--raft`, so both interface styles can be offscreen-rendered
  to PNG for visual walkthroughs.

## [0.19.0] - 2026-08-03

### Added

- **Richer Lulu and Lumei desktop-companion expressions** — 12 new four-frame animations add
  snack sharing, pair programming, a bright idea, a checklist reminder, a high five, mutual
  encouragement, a tea break, cozy sleep, bedtime, a gentle boop, and a morning stretch. The
  existing stickers and v2 directional atlas remain available, bringing the built-in pack to
  41 weighted behavior variants.
- A safe `--pack-mascot-v3` asset pipeline and expanded `--render-mascot` contact sheets make all
  states, variants, and frames reproducible and visually inspectable without launching the app UI.

### Changed

- Mascot sequences can now either loop or play once and hold their final frame. Success, error,
  poke, and wake reactions use the one-shot behavior, while everyday expressions keep looping.
- Animation refresh is capped at 20 FPS, pauses while the companion is hidden or the Mac is
  asleep, and restarts from the first frame when the companion returns.

### Fixed

- Repeating the same transient reaction — especially clicking the companion several times — now
  restarts its transition and frame sequence instead of being ignored as an unchanged state.

## [0.18.0] - 2026-07-31

### Changed

- **Waiting-for-permission cards now collapse on their own after ~10s** instead of sitting there until
  clicked. Nothing is lost when one collapses: the capsule stays amber, the task list still shows what
  the session is waiting for (along with the "jump to terminal" button, which only ever lived there),
  and the system notification remains in Notification Center. The delay is an offset on the existing
  auto-dismiss setting (default 6s + 4s), so the Settings slider still governs it — a hardcoded 10s
  would have made waiting cards dismiss *faster* than finished ones once the slider passed 10.

### Fixed

- **Auto-dismiss timers were being reset by unrelated state updates, so cards could hang around
  indefinitely.** `refresh()` re-armed the timer on every call, and it's called whenever active tasks
  change — which each source's tailer does every 2 seconds. A card's countdown was therefore pushed
  back to full before it could ever elapse. Measured: a waiting card survived 6 refreshes in 15s
  without dismissing. Finished cards (6s) sometimes slipped through between refreshes, and
  notices (11s) / alerts (12s) had it worse. Timers are now re-armed only when the card actually
  changes.
- Hovering a card and moving away re-armed its timer with the **base** delay, dropping the card's own
  offset — a notice or alert would collapse 5–6s early after any hover. Both the initial timer and the
  post-hover one now read the same per-card offset.

## [0.17.0] - 2026-07-30

### Added

- **Memory libraries** — each project's `memory/` directory folds into one row (entry count, size,
  latest change, how many origin sessions are still openable) and opens into its own page with a
  type-distribution card and type filters. Searching expands libraries so a query still reaches
  individual entries. Qwen's identically-shaped `projects/<encoded>/memory/` is covered too, and a
  library holding only an index is labeled as such instead of showing "0".
- **Memory graph** — a third layout beside list/icons, and a one-hop version on memory detail pages.
  Nodes are the index, type swimlanes, entries, and **the session each memory was written in**;
  edges are index→category, `[[wiki link]]` references (mutual ones merged into one bidirectional
  edge), and memory→session. Clicking a session node jumps to the session page over the same
  `eurekaRevealSession` channel the usage page uses; sessions whose transcript is gone
  are drawn dashed-grey and are deliberately not clickable. Links that resolve to nothing and deleted
  origin sessions are reported in the legend rather than silently omitted.
- Graph construction and layout live in `EurekaKit` as pure functions (following `TurnGraph`), so both
  are unit-testable and offscreen-renderable. The layout is a uniform grid — columns are type
  swimlanes plus a session lane, rows are index/headers/entries — and **no edge segment ever crosses a
  node** by construction: horizontal runs only travel row gutters, vertical runs only column gutters.
  When lanes don't fit the viewport the canvas grows and scrolls horizontally; only a node count over
  the limit degrades to "not drawn".
- **An "指令" tab**, split out of Memory. Persistent instructions (`CLAUDE.md`, `AGENTS.md` with
  `AGENTS.override.md` precedence, `GEMINI.md`, `QWEN.md`, `.cursor/rules/*.mdc`, Hermes `SOUL.md`) get
  their own page, count, and global-vs-project breakdown; Memory now counts only what agents wrote
  themselves. Locally that's 105 memories vs 19 instruction files — one number for both was
  meaningless. Creation entries follow their page: Codex/Kimi/Gemini's fixed-name instruction files
  moved to the new tab, per-CLI memory creation stayed on Memory.
- **Memory library index drift.** `MEMORY.md` is what an agent reads to decide what to load, so a
  memory file the index doesn't list is effectively dead — locally 2 of 72 in one library. Libraries now
  report both directions (unlisted files, and index entries pointing at nothing) on the library row, in
  a banner with a "show only unlisted" filter, and as dashed nodes in the graph.
- **Codex memories now link to their sessions too.** Codex has no frontmatter; its `MEMORY.md` records
  provenance in a `### rollout_summary_files` section, one `thread_id=` per line (15 locally, **15/15
  still resolvable** — compare Claude's 37/84). Memory entries carry a list of session refs now, so the
  row action and detail toolbar offer a single jump or a dropdown. `cwd=` is deliberately *not* used for
  project attribution: one entry points at a sandbox working directory, not a repo root.
- **A cross-source consistency card** on the audit page — the thing a "local agent CLI manager" should
  do and nothing else does: reconcile 12 CLIs' instruction files, skill distribution, and memory index
  health. Every threshold is *adaptive* (it checks conventions you already use, rather than an ideal
  checklist) because the real risk here is noise, not wrong math: instruction gaps only count files you
  use in ≥2 repos, and only for repos that actually have a memory library (`ProjectResolver` reports
  sandbox working directories as repo roots — 5 of 17 locally); skill gaps are aggregated per source and
  only reported when a skill is missing from exactly one comparable source. Locally that's 5 findings
  instead of 18. `ConsistencyChecker` lives in `EurekaIngest` as a pure function so those thresholds are
  pinned by tests.
- `--render-knowledge` now also renders the library page, the graph (light + dark), a memory detail
  page with its relation graph, and the instructions page; `--render-shell` renders the consistency card.

### Removed

- **The 诊断 (diagnostics) tab and its persistence layer.** Its value depended on someone reading the
  cross-session aggregates and changing their prompting habits; it wasn't earning the cost. Gone:
  `PromptDiagnosticsView` / `PromptDiagnosticsService`, `TurnMetricsIndexer`, `TurnMetricsRepo`, the
  `turn_metrics` / `turn_files` tables (dropped by schema v19), and `--diagnostics-snapshot` — about
  830 lines plus tests. The sidebar is back to 11 items.
- **The turn lineage graph stays**, reachable from the session page header. It computes on demand from
  `TurnSlicer.slice(transcript)` and never touched `turn_metrics`, so dropping the tables costs it
  nothing; `TurnDiagnostics` is kept because the graph's header strip shows its re-read / retry /
  rework counts. What's gone is only the cross-session aggregation and its persistent index —
  which is also what made this the cheaper half to remove.

### Fixed

- **A 72-second scan ran every 60 seconds.** `AgentSessionDiscovery.forIndexing()` measured **72.8s**
  and the usage timer called it on every tick, so the background queue was never idle — the app
  averaged **29.5% CPU** over an 11-hour run. Of those 72 seconds, **Codex alone accounted for 65**
  (121 sessions); Claude's 94 sessions took 0.41s. Three fixes, verified end to end:
  `AgentSessionDiscovery.forIndexing()` **72.8s → 1.9s**, `ProjectRoots.recentCwds()` **58.3s → 3.5s**.
  - **`CodexSessionIndexer.headInfo` read entire files.** Its stop condition required *both* an id and
    a name, but the name comes from the first `event_msg/user_message` — and sessions without any user
    message (subagent / automated / post-compact runs: **29 of 121** locally) never satisfied it, so it
    JSON-parsed every line of files up to **70 MB**. Now it reads a bounded head (64 KB probe, 1 MB
    cap), byte-scans for the two markers before paying for `JSONSerialization`, and walks lines with a
    cursor instead of `split`. Session names are byte-identical before and after.
  - **The same discovery ran four times during launch warm-up** (`SkillMemoryService` alone called it
    twice). `ProjectScopeDiscovery` now shares one result behind a 60s TTL, invalidated on manual refresh.
  - **Full-text indexing no longer shares the usage tick.** Search isn't real-time data and only pays
    the discovery cost again; it runs every 5 minutes while usage, limits, and history stay at 60s.
    (Per-turn indexing used to ride here too — it's gone entirely, see Removed.)
- **Codex session ids were silently wrong for 30 sessions.** Because `headInfo` scanned to end of file,
  a second `session_meta` — written when a rollout is resumed or forked, present in every file over
  5 MB locally — **overwrote the id with another session's**. 121 rollout files yielded only 91 unique
  ids, so those sessions collided in the session list and in `fts_docs`. Only the first `session_meta`
  counts now, and schema v18 forces a re-index (fingerprints alone wouldn't).
- Two per-frame hot paths: `sourcesByCount` called a full-table filter inside its sort comparator
  (~10k array walks per frame), and the memory graph re-ran layout for 126 nodes inside `GeometryReader`.
  Both are precomputed/cached now.

- **Codex "memory" counted 20 files where only 3 are memories.** `~/.codex/memories` is a git repo
  Codex maintains itself, and it mixes four unrelated things; the scan recursed through all of it. Only
  the three top-level files are memories (`raw_memories.md` → `MEMORY.md` → `memory_summary.md`, a
  pipeline). The rest were miscounted: 14 `rollout_summaries/*.md` are per-session summaries cited by
  `MEMORY.md`, `extensions/ad_hoc/instructions.md` is meta-instruction telling Codex how to maintain
  its own memory, and `skills/publish-draft-pr/SKILL.md` **is a skill** — it now shows up under Skills,
  where it belongs. Codex has **no per-project memory** at all: project attribution lives inside the
  content (`applies_to: cwd=…`), not in directories.
- **Hermes' three files were all filed as instructions.** `memories/MEMORY.md` and `memories/USER.md`
  are written *by the agent* (memories); only `SOUL.md` — its persona — is an instruction.
- **Sidebar dropped the "系统 / 设置" group at minimum window height** once a 12th tab existed. Row and
  group-label spacing each lost 1pt so everything fits the ~512pt content area again (the outer
  `ScrollView` was already a backstop, but the settings entry should not require scrolling to find).
  Removing the diagnostics tab later brought the count back to 11, leaving headroom.

- **Memory page counted the wrong thing.** Claude's real memories —
  `~/.claude/projects/<encoded>/memory/*.md`, agent-written, one `MEMORY.md` index plus one file per
  fact — were indexed and then dropped by a filter in `SkillMemoryService.rebuild()`, so the page
  total, source chips, scope breakdown, and size all excluded them (97 of 141 files on the author's
  machine). Nothing is discarded now: standalone files stay in the list, library entries fold into one
  row per library, and every statistic reads one shared set.
- **Project names were being reverse-engineered out of a lossy encoding.** Claude turns `/`, `.` *and*
  `_` into `-` when naming a project directory, so splitting on `-` gave `layer` for
  `aftership-semantic-layer`. Names now come from encoding each known repo root *forward* and matching,
  with a transcript-head `cwd` lookup as fallback.
- **Memory rows showed the project name as their title**, which made every entry in a library
  identically named. Titles come from frontmatter `name` (or the filename) now, with the project as a
  chip; the row's second line prefers `description` over the path.

## [0.16.0] - 2026-07-28

### Added

- **Turn lineage graph** — a real DAG of what an agent did in one turn: the
  prompt, its thinking, every tool call, spawned subagents, and the answer, with
  edges for causality *and* for the loops that matter. Nodes are deduplicated by
  operation identity (kind + tool + canonical target), so reading the same file
  eight times is one node badged `×8` rather than eight nodes — and the loops
  fall out of that for free: `Edit → build fails → Edit` becomes a genuine cycle
  instead of a synthesized edge. Back edges get their own lanes, data re-reads on
  the left and retries/rework on the right, so "context wasn't given up front"
  and "the change broke something" are distinguishable at a glance. Reachable
  from the session page header ("轮次血缘"), which also lists every turn with its
  step/re-read/retry counts. The layout engine lives in `EurekaKit` as pure
  functions (following `IslandGeometry`) and is covered by invariants —
  most valuably that **no edge segment ever crosses a node**, which holds by
  construction: horizontal runs only ever travel the mid-line of an inter-layer
  gutter, and edges spanning more than one layer reserve a column via dummies.
- **Prompt diagnostics tab** — cross-session answer to "which habits cost me the
  most, and am I improving". Ranks the rules actually hit (same rule table the
  per-turn view uses), each with the concrete prompt change it implies, plus a
  daily trend and a list of the worst turns that link straight to their graph.
  On the author's machine: 1979 turns across six CLIs, most common being
  "edited the same file repeatedly" (163 turns) and "asked you to clarify" (147).
- **Plaintext thinking for Codex, Kimi and Qwen** — the code previously asserted
  thinking was never available locally. That is true only for Claude, which
  strips the body and keeps an encrypted signature. Codex's plaintext lives on
  `event_msg/agent_reasoning` (the encrypted one is `response_item/reasoning`),
  Kimi's on `part.type == "think"`, Qwen's on `{text, thought: true}`. All three
  now render as collapsible thinking blocks in the session view and as thinking
  nodes in the graph; Claude's graph shows a dashed fork node instead and says
  why, rather than implying the model didn't think.
- **CLI**: `--render-lineage` (golden + live lineage renders) and
  `--diagnostics-snapshot` (scan and dump per-turn prompt-quality metrics).

### Fixed

- **Codex's main command channel was never parsed.** `custom_tool_call` carries
  `exec` and `apply_patch` today (1334 + 97 occurrences across the twelve largest
  local rollouts) and had no branch in either the transcript reader or the audit
  scanner — meaning session trails were incomplete *and the security audit was
  under-reporting Codex commands*. Its `input` is not JSON but JavaScript source
  (`await tools.exec_command({cmd: "…"})`) or raw patch text, in seven observed
  shapes; all now resolve, with a 3.8% fallthrough that is genuinely not a tool
  invocation. Note that historical rows are **not** backfilled: the watermark has
  already advanced past those files, so only new lines are captured.
- **Tool outcome detection for Codex.** `function_call_output.metadata.exit_code`
  no longer exists in current versions (0 of 2624 occurrences), so failures went
  unrecorded. Both formats are now recognised — old rollouts still on disk keep
  working — and an indeterminate result stays indeterminate instead of being
  reported as success.
- **An empty discovery result no longer wipes the index.** `prune(keeping:)` was
  called unconditionally, so a single empty session-discovery pass (transient IO
  error, unreadable root) deleted every row and forced a full re-scan. Observed
  destroying 1979 rows of turn metrics; the same flaw affected the full-text
  search index.
- **Session discovery ran twice per scan tick.** Discovery is the dominant cost
  (~60s for 267 sessions, since each file head is parsed), and the full-text and
  turn-metric indexers each ran their own pass. They now share one result.
- Slash-command echoes (`<command-name>`, `<local-command-stdout>`) and
  background task notifications are no longer counted as user prompts — half of
  the string-content user messages on the author's machine (240 of 483) are
  injected, which previously produced a turn list full of empty zero-step turns.
  Injected blocks are stripped rather than dropping the whole message, because a
  real prompt often follows them.

### Changed

- Schema v17 adds `turn_metrics` + `turn_files` (derived tables, rebuilt on
  upgrade). Only metrics are persisted — the graph itself is computed on open in
  under a millisecond, while cross-session aggregation would otherwise re-read
  ~2 GB on every page visit. First full index takes ~130s; afterwards a
  size+mtime fingerprint skips 263 of 267 files.
- The sidebar's navigation list scrolls. `hosting.sizingOptions = []` clips
  rather than grows the window, and `window.minSize` 540 is frame height (~512 of
  content), which left barely a dozen points of slack before the brand footer
  would have been cut off.

## [0.15.0] - 2026-07-27

### Added

- **Codex hooks integration** — `~/.codex/hooks.json` exposes four events
  (`UserPromptSubmit` / `Stop` / `SessionStart` / `PermissionRequest`), and the
  file has the same shape as Claude's `settings.json`, so the existing
  deep-merge installer applies. `PermissionRequest` is the point of it: Codex
  rollouts never recorded approval events, so "waiting for approval" was
  invisible for Codex until now. Installing also gives Codex *exact* terminal
  attribution, since relay envelopes carry the terminal. The merge only ever
  adds or removes entries carrying our own marker — verified against a real
  `hooks.json` already occupied by another app, including that uninstall
  restores the file byte-for-byte.
- **Tool-call audit for Grok and Qwen** — Grok's arguments live on
  `chat_history.jsonl`'s `assistant.tool_calls` (its `events.jsonl`
  `tool_started` lines carry only a tool name, which would produce audit rows
  with no detail and no risk-rule coverage). Qwen's are structured
  `functionCall.args`. Both vocabularies overlap Cursor's snake_case set, so
  the extractor is shared. Verified on real data: 1244 Grok rows and 28 Qwen
  rows, of which only 9 lack a detail string.
- **CodeBuddy and Qoder skills are indexed** — `~/.codebuddy/skills` holds 23
  real skills on the author's machine; the code previously asserted these two
  CLIs had no user-level skills directory and skipped them entirely. Project
  scoped roots (`<repo>/.codebuddy/skills`, `<repo>/.qoder/skills`) and the
  create-skill menu entries come with it. Qoder is unverified locally (not
  installed) and is noted as such in code.
- **Prompt counts for opencode, Hermes and Cursor** — the session list showed
  no conversation count for the three shared-database sources. Counted from
  `message.role`, `messages.role` and bubble type respectively, as absolute
  values so they cannot drift with the usage watermark.
- **Backup coverage for the last gaps** — `gemini/plans` and `qwen/plans` were
  being materialized and indexed but never backed up; Antigravity had no
  backup roots at all. Cursor's subagent definitions are included too.
- **Cursor subagent creation** — the indexer and list were wired in 0.14.0 but
  the create button was missing.
- **OpenCode memory creation** — the service already supported it and the
  index already read it; only the menu entry was absent.

### Changed

- **Backup page: composition is now two-level and no longer clipped** — it was
  a single-line horizontal scroller of twelve 9.5pt capsules, which overflows
  at the minimum window width with no visible indicator, and it only ever
  showed per-source totals, so it could not answer "which data does each CLI
  sync". `sync_state` gained a `category` column (idempotent migration), and
  legacy rows are decomposed from their remote key — safely, since a key with
  exactly four segments ends in a filename rather than a category. Real data
  now yields 27 buckets across 11 sources. The UI reuses the overview card and
  collapsible source headers the Skills/Memory/Plans/Agents pages already use.
- **Backup page: sync history is now a table** — added column headers and fixed
  column widths so fields line up across rows, a per-run source-composition
  bar so a run's contents are visible without expanding, grouping by the
  *full* category (`claude/skills`, not `claude`) with per-group collapse and a
  30-file cap instead of flattening up to 500, `LazyVStack`, a "N runs total"
  label, and theme tokens in place of raw greens and oranges.

### Fixed

- **Antigravity skills were written into Gemini's directory** —
  `AntigravityPaths.userSkillsRoot()` returned `~/.gemini/skills`, which is
  Gemini's. Antigravity's own root is `~/.gemini/antigravity/skills` (23 skills
  locally, a separate directory with separate inodes). Combined with the
  indexer being handed an empty root list, a skill created as "Antigravity"
  landed in Gemini's directory and then reappeared tagged gemini. The two are
  now fully disjoint (verified: zero path overlap).
- **Antigravity memory creation wrote into Gemini's directory too** — there is
  no Antigravity memory directory at all, so the entry point is gone rather
  than borrowing someone else's.
- **Backups over 1 GB displayed as megabytes** — the view used a formatter that
  stops at MB while the summary line used one with GB, so a 2.7 GB backup read
  as "2678.7 MB". Unified on the GB-aware formatter.
- **Sync history jumped back to page 1** after every cycle while the view still
  believed it was on the page the user had picked.
- Grok's MCP calls were classified as "other" instead of "mcp", and its
  `use_tool` bridge produced empty details because `tool_input` is an object
  rather than a string (all 40 rows). Empty-detail rows dropped from 47 to 9.

## [0.14.0] - 2026-07-27

### Added

- **Cursor is the twelfth supported agent** — live island cards, history,
  session browsing, ctx%, tool activity, subagents, tool-call audit,
  usage tokens, plans and `~/.cursor/skills` indexing. Cursor is an IDE with no
  hooks and no transcript files: everything lives in one SQLite database
  (`~/Library/Application Support/Cursor/User/globalStorage/state.vscdb`),
  read read-only (WAL-aware, never `immutable=1`) and polled every 2s.
  Working directories resolve through `workspaceStorage/<id>/workspace.json`.
- **Cursor usage: tokens counted, cost always $0** — Cursor stores only
  `{inputTokens, outputTokens}` per turn with no cache split, and
  `inputTokens` is the entire re-sent context. The scanner attributes it
  by adjacent difference (same approach as the Codex scanner), so fresh
  input per session sums to the final context size rather than ~5x it
  (verified on this machine: 7.1M fresh + 26.3M cache = 33.4M raw). Every
  `cursor/*` model is marked `unknown` in the price table because Cursor
  bills per request on a subscription and reports `default` as the model
  for many turns.
- **Second live channel for Cursor: `agent-transcripts`** — Cursor 3.13.10
  also writes a Claude-style JSONL per turn under
  `~/.cursor/projects/<slug>/agent-transcripts/<id>/<id>.jsonl`, with an
  explicit `turn_ended` marker and Claude-vocabulary tool names (`Read` /
  `Glob` / `Grep` / `Shell`, not the DB's `read_file` / `glob_file_search`).
  It carries no tokens, ctx%, todos or subagents, so it supplements the
  database rather than replacing it — the transcript only covers turns after
  the feature shipped, with zero historical coverage.
  Lifecycle ownership is pinned **at turn start**: if a transcript exists
  then, it owns the whole turn (explicit `turn_ended`, no close debounce
  needed) and the DB poller yields; otherwise the DB owns start *and*
  finish. Re-deciding mid-turn would strand the card forever — the DB would
  emit the start, then yield the finish to a tailer whose first sight of the
  file is already-closed and therefore silent. Both branches are pinned by
  tests.
- **Cursor's context% is reported, not estimated** — unlike Claude, Cursor
  persists its own `contextUsagePercent`, which the island uses as-is.

### Fixed

- **Crash on launch when a Cursor conversation had no working directory** —
  the transcript tailer wrote `contexts[path]?.cwd = entry.cwd ?? contexts[path]?.cwd`,
  where the left side takes exclusive modify access to the dictionary while
  the right side reads the same key. Swift aborts on that overlapping access
  (`Fatal access conflict detected`). `??` short-circuits whenever the cwd is
  non-nil, so only `empty-window` conversations (Cursor with no folder open)
  reached it — which is exactly why the first round of tests missed it. Now
  read-modify-write, with a regression test that uses a cwd-less conversation.
- **CodeBuddy, Qoder and Cursor brand marks now render** — their SVGs
  declared `width="1em" height="1em"`, which `NSImage` cannot resolve, so
  all three drew as flat gradient squares. They now carry explicit 24×24
  dimensions. Qoder additionally gained a white variant: its mark is
  `currentColor` (i.e. black), which was invisible on the always-dark
  island.

### Notes

- **Cursor plans come from `todos`, not a directory** — Cursor has no
  `plans/` folder (`composer.planMigrationToHomeDirCompleted` is true but
  the target never exists). Its plan lives as the `todos` array inside each
  conversation, written by the `todo_write` tool; those are materialized
  into markdown checklists exactly like Codex's `update_plan` calls
  (verified: 22 of 154 local conversations produce a checklist).
  `cancelled` steps get their own `[-]` box so an abandoned step does not
  read as merely unfinished.
- **Cursor skills, rules and subagents** — user skills
  (`~/.cursor/skills`), Cursor's own bundled set (`~/.cursor/skills-cursor`,
  indexed read-only), project skills (`<repo>/.cursor/skills`), project
  rules (`<repo>/.cursor/rules/*.mdc`, indexed as project-scoped memory —
  Cursor has no global memory file, the server-side feature only leaves a
  toggle on disk) and subagent definitions (`~/.cursor/agents/*.md` and
  `<repo>/.cursor/agents/*.md`). Conventions taken from Cursor's own
  built-in `create-skill` / `create-rule` / `create-subagent` skills.
- Cursor has **no** local rate-limit snapshot (quota is website/IDE only);
  that surface is marked N/A rather than faked. Reading `cursorAuth/*` tokens to call
  the official quota API is deliberately not done.
- Cursor's database is **never** backed up or synced: the same file holds
  `cursorAuth/accessToken`. Only `~/.cursor/skills` is eligible.
- Full-text search and session deletion are skipped for Cursor for the
  same reason as opencode/Hermes — every session shares one database file.

## [0.13.0] - 2026-07-26

### Added

- **Audit trail covers CodeBuddy and Qoder** — incremental transcript
  scanners feed the same risk-flagged tool-call ledger as Claude/Codex,
  including subagent transcripts (attributed to the parent session).
  Audit now covers 4 of 11 agents.
- **Subagent progress on the island for Kimi, CodeBuddy and Qoder** —
  spawned agents (type, task description, running/completed/failed,
  current tool) now surface from all three, reusing the Claude subagent
  model. Qoder reuses the Claude layout scanner; CodeBuddy derives from
  spawn calls in the parent transcript; Kimi gets a cheap snapshot
  (subagent wires are still never tailed).
- **ctx% for Gemini, Qwen and CodeBuddy** — their transcripts already
  carry per-request input/cached tokens; the island now shows context
  usage for them. The built-in context-window table learns
  `gemini-2.5`/`gemini-3` (1M) so Gemini ctx% is no longer overstated
  ~5x against the 200k default.
- **Qwen tool activity on the island** — function-call parts map to
  current-tool events, which also keeps long tool runs alive instead of
  being reaped as interrupted after 4h. (Verified: Gemini's chat jsonl
  does not persist tool calls, so there is nothing to map there.)
- **Project-level discovery from all 11 agents** — project skills,
  memory, agent definitions and plan documents are now discovered for
  repos only ever used with Kimi/Gemini/Qwen/Grok/CodeBuddy/Qoder/
  Antigravity, not just Claude/Codex/opencode/Hermes checkouts.

## [0.12.0] - 2026-07-26

### Added

- **Session list: time-range picker replaces the hidden count cap** — the
  session browser no longer truncates to 10 entries. It shows every
  session in the selected range — 近 30 天 (default) or 全部时间 — via
  capsule tabs matching the sort control (choice persists). Previously
  the truncation lived behind an unlabeled icon, so less-recently-active
  agents' sessions looked like scanning bugs.

### Fixed

- **Codex resumed sessions were invisible.** Rollout files live in
  `YYYY/MM/DD` directories by creation date, and resuming an old session
  appends in place — so old-created/recently-active sessions were missed
  by live island monitoring, the session browser, the usage ledger, the
  audit trail and the rate-limit gauge alike. All five now enumerate
  every date directory and select by mtime.

## [0.11.0] - 2026-07-25

### Added

- **CodeBuddy and Qoder support** — the island, session browser,
  transcript viewer/search, plans, memory and cloud backup now cover
  Tencent CodeBuddy (`~/.codebuddy`) and Alibaba Qoder CN (`~/.qoder-cn`),
  bringing the app to eleven monitored agents. CodeBuddy sessions also
  feed the usage ledger (tokens ride on its transcript `function_call`
  lines); Qoder's CN backend reports zero tokens, so it is intentionally
  excluded from the usage dashboard. Resume jumps via
  `codebuddy --resume` / `qoderclicn --resume`.
- **Optional system notifications for key events** — a new
  关键事件发送系统通知 toggle (off by default) mirrors
  task-finished / waiting-for-input / task-error island cards to macOS
  notifications, so they are visible over fullscreen terminals and on
  other Spaces. Respects the existing per-type island toggles.

### Fixed

- Usage dashboard source-filter chips no longer get clipped at the
  minimum window width — they wrap to a second row.

### Performance

- Codex session index is only re-parsed when the file actually changes
  (was: fully re-read every second).
- All polling timers now declare a leeway so macOS can coalesce wakeups
  (battery); Gemini/Qwen/CodeBuddy/Qoder tailers no longer read whole
  transcripts on first sight — a 64KB head + 256KB tail window is enough
  to restore context and last state.
- Gemini session indexer applies its recency window before reading
  files instead of after.

## [0.10.0] - 2026-07-25

### Added

- **Sessions now remember which terminal they ran in.** The session list,
  history and the island task list show it, and each offers a one-click
  jump that brings that terminal application to the front. A session that
  moves — resumed in a different terminal — keeps both bindings, and its
  detail page lists every terminal it has run in.
- **Two ways of finding that out, so it works without hooks.** With an
  integration installed, the relay reads it out of the environment it
  inherits: a hook is a child of the CLI, which is a child of the
  terminal. Without one, the app matches a running agent process by
  working directory and follows the parent chain to the hosting
  application. The second path is approximate and drawn with a dashed
  border to say so; when two sessions of the same agent share a working
  directory it declines to guess.
- **Settings → 集成:** every integration now has its own switch instead of
  one install-everything button. Each states the file it will rewrite,
  that a timestamped backup comes first, and that only its own entries are
  ever touched. Configuration problems are reported instead of all looking
  like "not installed": a hook path that no longer points at the stable
  relay, a missing relay binary (which silently drops every event), a
  `notify` key already taken by another tool, and a config file that can't
  be parsed. The last three are refused rather than guessed at. Hooks
  belonging to other tools are detected and named, so it's clear they
  aren't being touched.
- **The permission card says what is being requested** — "Bash: rm -rf
  node_modules/" instead of just the session name — and the task list
  shows the object a tool is working on rather than only the tool name.
  Context compaction is now shown as well; it used to look like a stall.
  These come from two newly managed hooks, `PreToolUse` and `PreCompact`.
- **Optional: no completion card while you're looking at that terminal.**
  Off by default. Permission cards are never suppressed.

### Changed

- The install-everything block in Settings → 高级 is gone; hooks are now
  managed per integration on the new Integrations page, and the first-run
  instructions point there.
- Automatic hook updates only ever refresh integrations already installed,
  skip anything that can't be rewritten safely, and say why in Settings.
- Installing the Claude integration now also registers `PreToolUse`, which
  runs before every tool call. Claude waits for its hooks, so this adds a
  few milliseconds to each one.

### Fixed

- A nullable column in the new session-terminal key made every upsert miss
  — `NULL` is not equal to `NULL` in SQLite — so a session running inside
  an IDE, which has neither `TERM_PROGRAM` nor a controlling terminal,
  accumulated a duplicate row per event.
- Reading a session's terminal device no longer goes through
  `ttyname("/dev/tty")`, which only ever reports the generic `/dev/tty`
  and so couldn't tell one terminal from another.

## [0.9.0] - 2026-07-25

### Added

- **Hermes Agent is the ninth supported agent.** Live island cards, session
  browsing, the usage ledger and the knowledge base (skills / memory / plans)
  all cover Hermes, with its own brand mark, and it appears automatically in
  every source filter.
- **Live cards for Hermes without installing anything.** Hermes' shell hooks run
  synchronously on the agent's own loop and need interactive consent, so instead
  the app polls `~/.hermes/state.db` read-only every 5 seconds: top-level,
  non-archived sessions started within the last 24 hours. Start, heartbeat and
  finish cards are derived from the session counters, and `end_reason` is mapped
  to completed / errored / interrupted. A session that stops progressing for 5
  minutes is closed as idle, because Hermes only writes `ended_at` on a clean
  exit. The first scan of each database records a watermark only, so launching
  the app never replays history as a wall of cards — a session that was already
  running still surfaces on its next progress tick.
- **Hermes sessions in the session browser.** A 30-day window merged across the
  default home and every `~/.hermes/profiles/*` home. Transcripts render straight
  from the `messages` table, and each row offers a copyable resume command.
- **Hermes usage in the ledger.** Input / output / cache-read / cache-write
  tokens come from `session_model_usage`. Because Hermes accumulates those rows
  in place, a per-session snapshot is kept so re-scans only ever record the
  delta; `reasoning_tokens` is excluded as a subset of output. Auxiliary models
  get their own rows, and gateway sessions that update only the `sessions` row
  have their tokens back-filled as a residual instead of disappearing. A new
  "用量扫描 Hermes" entry appears on the data-health dashboard.
- **Hermes skills, memory and plans.** `~/.hermes/skills` is scanned recursively
  so category, sub-category and un-categorised skills are all found, while
  support directories (`references`, `templates`, …) and Python tooling
  directories are pruned. Memory is the three global files `memories/MEMORY.md`,
  `memories/USER.md` and `SOUL.md`. Plans are indexed directly from
  `<repo>/.hermes/plans` and `~/.hermes/plans` — they are already Markdown, so no
  materialization step is needed.
- **Enable/disable Hermes skills from the app.** Toggling a Hermes skill edits
  `skills.disabled` in `~/.hermes/config.yaml` rather than moving its folder,
  because moving it would break Hermes' bundled-skill checksum accounting. The
  editor works line by line: comments, key order and both inline and block list
  styles survive, it is idempotent, it leaves `platform_disabled` alone, and it
  writes a timestamped `*.bak.eureka.*` backup first. Anything it cannot rewrite
  safely is left untouched rather than guessed at.
- **Cloud backup covers Hermes**: the skills tree, `memories/*.md`, `SOUL.md` and
  `~/.hermes/plans/*.md`. `state.db`, `config.yaml`, `.env` and `auth.json` are
  deliberately excluded.
- **Hermes in Settings**: the CLI tools list detects `hermes` and offers
  `hermes update`, and Settings → Advanced lists the `~/.hermes` path.
- **Knowledge pages are pre-scanned at launch.** Skills/Memory, Agents and Plans
  are scanned in the background shortly after startup, staggered by measured
  cost, so the first visit shows data instead of a spinner. Skill and agent stat
  cards, including this week's hit ranking, are warmed at the same time.
- **A scan-status label** next to the refresh button on Skills, Memory, Agents
  and Plans shows the current phase while scanning and "上次扫描 …" when idle.

### Changed

- **Opening Skills / Memory / Agents / Plans no longer rescans.** Refresh now
  means "scan only if never scanned", and the refresh button is an explicit
  force-rescan. Plans' old 30-second throttle is gone. Because nothing watches
  the filesystem, items added outside the app appear after a manual refresh.
- `eureka --usage-snapshot` now really is a full scan — it was missing the
  Gemini, Qwen and Hermes scanners, so their rows only landed in the ledger if
  the GUI happened to scan them first.
- The Limits panel names Hermes among the agents with no local rate-limit data.
- Source logos can be bitmaps: Hermes ships a PNG, everything else stays SVG.

### Fixed

- Sessions that live in a shared database (opencode and now Hermes) no longer
  offer a delete control that silently deletes nothing — the checkbox and delete
  button are disabled with an explanatory tooltip, and the session detail pane
  stops showing the shared database file as if it were that session's transcript.

## [0.8.0] - 2026-07-25

### Added

- **Plans now show real progress.** Plan bodies are parsed for checklist
  markers, so every plan carries step counts, a completion percentage and a
  derived status (完成 / 进行中 / 草稿 / 文档). The Plans overview card breaks the
  whole library down by status, and list rows show a progress bar with 步数.
- **Agents gain roles, models and call counts.** Each subagent is classified
  into one of seven roles (通用 / 探索 / 实现 / 审查 / 规划 / 建模 / 文档) shown as a
  glyph tile plus tag, its model string is normalized to a display label
  (Opus / Sonnet / Haiku / GPT-5-Codex / 继承 …), and Claude/Kimi subagent
  invocation counts are surfaced from the existing `tool_calls` rows via a new
  read-only query.
- **Memory lists project instruction files.** Per-project `CLAUDE.md`,
  `AGENTS.md` and `GEMINI.md` now appear next to the global ones, tagged 全局 or
  项目 with the owning project.
- `eureka --render-knowledge [dir]` renders every knowledge page (list and
  icon, light and dark) offscreen for visual review.

### Changed

- **Plans / Skills / Memory / Agents rebuilt around one layout.** Each page is
  now an overview card with a big count and distribution, a row of source
  filter chips, and a flat 列表 / 图标 pair — replacing the old stat-tile row and
  per-source collapsible sections. Skills rows carry usage bars and 命中次数,
  Memory rows a 全局/项目 scope badge.
- **The search field is far less timid:** capsule shape, brand-gradient
  magnifier tile, tinted fill that deepens on hover, a purple-gold focus ring
  with a glow, an indigo caret, and a live hit-count pill with a round clear
  button while searching. It no longer stretches across the whole header.
- All four pages share one leading tile — same rounded square, brand tint and
  hairline border — so Plans' progress ring and Agents' role-coloured squares
  no longer read as separate design languages. Plan cards state what a plan is
  rather than how far along it is; completion stays in the list view.
- Sidebar knowledge icons are monochrome grey; the selected indigo capsule
  carries the emphasis.

### Fixed

- **Home is no longer indexed as a project.** `ProjectResolver` stops its
  upward `.git` search at the home directory but previously fell back to
  returning the cwd, so any session run in `~` turned home into a project root.
  That rescanned `~/.claude/skills`, `~/.codex/skills`, `~/.gemini/skills` and
  `~/.grok/skills` as "project level", double-counting every system skill (188
  listed instead of 107), tagging global skills with the home directory name,
  and — because entries are identified by path — leaving empty cells in the
  icon grid where duplicate ids collided. Skills, memory and agent indexing now
  also dedupe by path, so overlapping roots can never duplicate again.
- **Plans no longer fall back to a meaningless title.** Codex sessions with no
  thread name and no usable first user message were all listed as
  「Codex 计划」(45 of 110 locally) despite carrying descriptive first steps;
  those steps are now used as the title. Overly long titles are cut at the
  nearest sentence or clause boundary instead of hard-truncating mid-word.

## [0.7.0] - 2026-07-24

### Added

- **Richer Lulu and Lumei companion animations.** The built-in mascot now ships
  with a dual-character v2 atlas containing nine animation families and 16
  clockwise look directions. While idle, both characters naturally follow the
  pointer; returning movement wakes them, and clicks trigger playful reactions.
- Five additional transparent scene stickers cover running in, bouncing back,
  waking up, resting and sleeping.

### Changed

- **High-frequency mascot states now have 18 weighted variants:** six each for
  idle, working and waiting. Variants rotate at state-specific intervals, with
  per-variant captions and motion profiles, instead of repeating one fixed
  sticker indefinitely.
- Custom mascot manifests may define multiple `variants` per state with their
  own frames, FPS, caption, motion profile and selection weight. Existing
  single-animation manifests remain compatible.
- Sprite-atlas frames are cached after their first decode so continuous pointer
  tracking does not repeatedly load the full image from disk.

## [0.6.2] - 2026-07-23

### Added

- **Project-scoped skills are now backed up.** Cloud backup previously covered
  only global skills (`~/.claude/skills` etc.); it now also uploads per-project
  skills (`<repo>/.claude/skills`, `.codex/skills`, …) discovered from recent
  sessions, under keys `<host>/<source>/skills/project/<project>/…`. The Skills
  page and the backup engine share one project-discovery path.
- **One-click CLI update.** Each installed tool in Settings → About shows an
  「更新」button — only when a newer version is available — that runs the tool's
  own updater in a visible Terminal (`claude update`, `opencode upgrade`,
  `grok update`, `agy update`, or `npm i -g <pkg>@latest` for the rest). The
  「可更新 / 已就绪」badge now uses a semver comparison and the latest version is
  checked automatically when the page opens.

### Changed

- **Brand logo shown in more places.** A shared purple-gold「Lu」mark now sits in
  the sidebar bottom-left next to the version, and replaces the generic icon on
  the Settings → About app card (the sidebar header reuses it too).
- **Settings sub-tabs are icon-led.** 通用 / 备份 / 审计 / 高级 / 关于 each gain a
  leading icon, matching the rest of the app's navigation.

## [0.6.1] - 2026-07-23

### Added

- **Manual refresh on every management pane.** Skills, Memory, Plans, Agents
  and the Usage dashboard now share one refresh control — a purple icon on a
  light brand-tinted disc — in the toolbar. Skills, Memory and Agents gain a
  manual refresh for the first time (previously they only re-scanned when the
  pane was opened).

### Changed

- Plans' plain gray refresh icon and the Usage dashboard's text button are
  unified to the shared `RefreshButton` so the refresh affordance looks the
  same everywhere; it sits after the layout toggle and before the "新建"
  action as a secondary control.

## [0.6.0] - 2026-07-23

### Added

- **Card / list toggle on every knowledge pane.** Skills, Memory, Plans and
  Agents now switch between a card grid and a full-width list from one control
  in the pane toolbar. The list rows mirror the Sessions row — source logo,
  two-line title/description, a hover-revealed edit / reveal / delete cluster
  and a left accent bar on hover. Plans and Agents gain a list view for the
  first time.
- **Design-token layer** in `Theme`: semantic status colors (enabled /
  disabled / failure / auto-clean), a visible card border, purple-gold and
  chart gradients, a radius scale (card 12 / container 10 / tile 8) and a font
  scale — every pane now pulls the same values instead of hand-rolling them.
- Skill detail shows the current **weekly call rank**.

### Changed

- **Knowledge-pane cards redesigned.** The left purple-gold spine and the
  permanent action toolbar are gone; cards are fewer-per-row and larger (bigger
  source logo, prominent title, up to three description lines), with edit /
  reveal / delete revealed on hover. Group-header counts are a neutral pill,
  and the card/list switch moved out of every group header into the toolbar.
  Shared `KnowledgeCard` / `KnowledgeRow` / `LayoutToggle` / `TagChip` /
  `StatusDot` / `EmptyStateView` / `SearchField` / `SourceSectionHeader` /
  `MarkdownDocumentCard` back all four panes.
- **Sidebar** groups now carry labels (活动 / 知识库 / 用量) with monochrome
  icons, and Settings is pinned to the bottom.
- **History** is a day-grouped timeline (today / earlier) with a per-row source
  badge and colored status circles (green ✓ / red ✕ / gray —).
- Sessions detail uses natural asymmetric chat bubbles; the turn-trail fold
  pill is recolored gold to separate it from the purple accent.

## [0.5.2] - 2026-07-22

### Changed

- **Sessions toolbar redesign.** The search field and source filter fuse into
  one rounded panel with an always-on purple-gold gradient border (brighter
  when focused, with a clear-text button); the source picker is now a custom
  popover — real CLI logos inside and out, per-source session counts, a
  brand-tinted selected row, and it no longer spills past the pane divider
  the way the old system menu did.
- **Colored control icons** in the sidebar-tile style: the sort tabs (active /
  disk / duration / project, renamed from 最近活跃/大小/时长) each get a
  colored icon tile, and the multi-select and refresh buttons become colored
  tile buttons (multi-select lights up with a brand ring when armed).
- The display-limit dropdown and the whole toolbar adopt the same rounded
  capsule language as the rest of the app.

## [0.5.1] - 2026-07-22

### Fixed

- Selecting a CLI in the sessions source dropdown flooded the whole left
  pane with a giant source logo: macOS re-hosts `Menu` label content, and
  shape/resizable-image views escape their frame constraints there. The
  dropdown label now uses text only (brand-tinted when a filter is active).

## [0.5.0] - 2026-07-22

### Changed

- **Unified page design.** Skills, Memory and Agents now share the Plans-style
  interaction language: equal-width stat tiles on top (click a CLI tile to
  filter), card grids per source, and inline detail pages (back bar,
  preview/edit toggle, document-card markdown rendering) replacing every
  modal sheet — including the Codex profile form. Skill and agent cards carry
  a green/grey status square that toggles enablement in place.
- **Skills list and analytics merged into one page.** The list/stats
  segmented tabs are gone; a "Top skills" ranking card (rank, source badge,
  proportion bar, last-active time, call count) sits above the card grid,
  with today / this week / this month / all-time / custom date ranges, and
  clicking a ranking row opens the inline skill detail.
- **Sessions pane redesign.** The left list is flat by default, sorted by
  recent activity, size or duration; a fourth "project" segment restores
  project grouping (expanded by default). Source filtering moved from a
  hidden icon menu to a visible dropdown listing every CLI with its session
  count.
- The usage dashboard gained an **all-time** period alongside
  today / week / month / custom.
- The Memory tab now shows only global and user-created memories;
  project-scoped files (repo-root `CLAUDE.md` / `GEMINI.md` / `QWEN.md`,
  per-project memory dirs) are no longer listed there. Indexing is
  unchanged, so cloud backup still covers them.
- Settings dropped the "usage stats" sub-tab — the top-level Usage module
  already covers it.

### Fixed

- Large blank gaps between rows in the session list: structural
  expand/collapse animation inside the lazy list left ghost space, and
  duplicate session ids could render as empty rows. The flat list removes
  the structure, project grouping no longer animates, and indexing dedupes
  by session id.

## [0.4.0] - 2026-07-21

### Added

- **Qwen Code CLI support** — the eighth agent source, covered across every
  module: session browsing with transcript rendering (thinking parts hidden,
  tool calls shown as notes), a per-request token ledger from the CLI's
  telemetry events (deduped by response id; cached input split out), live
  island tasks, skills / global and per-project memory including repo-root
  `QWEN.md`, cloud backup (which deliberately excludes `settings.json` since
  it holds an API key), full-text search, resume/delete, Qwen model pricing
  and the official logo.
- **Plans for Gemini and Qwen.** Neither CLI persists plan artifacts, so the
  plans tab now heuristically materializes the last assistant message that
  contains three or more task-list items as a read-only working checklist.

### Fixed

- Sessions with blank titles no longer render as empty rows in the session
  list — they fall back to a short session-id label.

## [0.3.0] - 2026-07-21

### Added

- **Gemini CLI support** — the seventh agent source, covered across every
  module: session browsing with transcript rendering and full-text search
  (chat files under `~/.gemini/tmp`, project attribution via
  `projects.json`), a per-message token usage ledger (cached input split out,
  thinking tokens billed as output; duplicate streamed lines and
  resume-rewritten files are deduped), live island tasks via a chat-file
  tailer, skills (`~/.gemini/skills`, now attributed to Gemini rather than
  Antigravity, which shares the same home) and global/per-project `GEMINI.md`
  memory, cloud backup, CLI tool card, and the official Gemini spark logo.
  No local rate-limit or plan-artifact conventions exist, so those two
  modules are intentionally skipped.

## [0.2.3] - 2026-07-21

### Added

- **Plans tab overhaul.** The row list becomes a card grid grouped into peer
  sections — repo-local **project plan documents** (scanned from each
  project's `plans/` and `docs/**/plans/` directories) on top, then each tool
  source. Stat tiles at the top (total count + size, per-category counts)
  double as filters, and clicking a card opens an **inline detail page**
  (back bar, preview/edit for real files, document-card layout) instead of a
  modal sheet.
- **Richer markdown rendering** everywhere the app renders markdown
  (plans, sessions, memory, skills): GFM task lists render as tri-state
  checkboxes (`[ ]` / `[~]` / `[x]`), headings get a real hierarchy with
  hairline underlines, inline code becomes chips, links are tinted and
  underlined.
- **Official source logos.** Claude, Codex (ChatGPT mark), Grok, Kimi and
  Antigravity badges now use the official vector logos across the island and
  every panel, with a white Grok variant for dark contexts. opencode is now
  written **OpenCode** throughout the UI and uses its official mark.

### Changed

- **Plans scanning is now incremental.** Codex rollouts are fingerprinted, so
  a steady-state refresh drops from minutes of full parsing to well under a
  second; the first scan shows a be-patient hint and refreshes are throttled.

## [0.2.2] - 2026-07-21

### Added

- **Weekly vibe-coding report.** A new "weekly" sub-tab in the usage dashboard
  summarizes any week at a glance: active hours, total tokens and estimated
  cost, per-source / model / project rankings, the three priciest sessions,
  task success/error/interrupted counts, a skill leaderboard, and late-night
  coding days. Flip between weeks and export the report as Markdown.

## [0.2.1] - 2026-07-21

### Added

- **Rate-limit exhaustion forecast.** Every limits refresh now records a local
  usage-percent sample; a least-squares fit over the current window's tail
  projects when the window will hit 100%. When that moment is actionable
  (≥50% used, rising, less than 90 minutes away) the island shows a one-time
  warning card per source and window cycle, and the limits panel displays the
  projected fill time next to each gauge. Toggle in general settings
  (default on). Zero network — samples come from the existing local snapshots.

## [0.2.0] - 2026-07-21

### Added

- **Cross-session full-text search.** The sessions tab search box now also
  searches the *content* of every conversation (Claude / Codex / Grok / Kimi):
  message-level hits appear below the session list with snippets, and clicking
  one opens the session and scrolls straight to the message. The index is a
  local SQLite FTS5 trigram index — CJK and English substring queries both
  work — built incrementally alongside the usage scan (a few minutes once,
  then near-zero cost). Advanced settings gain a toggle (default on) and a
  "clear index" button. opencode (shared database) and Antigravity (protobuf)
  transcripts are not indexed.

## [0.1.9] - 2026-07-21

### Changed

- **Richer sidebar, System Settings style.** Every nav entry now has its own
  colored rounded icon tile with neutral labels; entries are grouped
  (activity / knowledge / usage / settings) with inset dividers, topped by a
  header with a mini purple-gold "Lu" logo tile. The limits entry shows a live
  max-usage percent badge colored by the 60/85 thresholds. Selection keeps the
  brand capsule.
- **Bigger default window.** The main window now opens at 75% of the screen's
  visible area (capped at 1440×900) instead of a fixed 900×620. The frame
  autosave key was renamed to discard sizes polluted by the pre-0.1.8 shrink
  bug, so existing installs also get the new roomy default once; manual
  resizes are remembered from then on.

## [0.1.8] - 2026-07-21

### Changed

- **Sidebar navigation.** The eleven top capsule tabs are replaced by a fixed
  left sidebar with nine entries (brand-tinted selection, version footer).
  Backup and audit are no longer top-level tabs: both now live as sections
  inside Settings, and the audit config card moved from General to sit above
  the audit event list.
- **Chat-style session transcript.** User prompts render as right-aligned,
  content-hugging brand-tinted bubbles; assistant replies as plain flowing
  markdown. The persistent role/timestamp row is gone — hovering a message
  reveals a floating chip with the timestamp and a copy button. Markdown body
  scaled up to 13 pt with wider spacing, transcript margins narrowed to sit
  closer to the flanking panes, search hits highlighted in gold, and tool-trail
  rows recolored to the brand accent.
- **Purple-gold app icon.** The app icon is repainted as an indigo gradient
  plate with a gold-gradient "Lu" mark, using the same color values as
  `Theme.brand` / `Theme.gold`, replacing the old teal palette that no longer
  matched the panel theme.

### Fixed

- **Main window no longer opens squeezed.** The SwiftUI hosting controller
  used to drive the freshly opened window down to its minimum size, causing
  overlapping text until the user resized it manually. The window now opens at
  its intended 900×620 (or the saved frame, clamped to the new 840×540 floor).
- Long markdown paragraphs could truncate to a single line with an ellipsis in
  tight layouts; transcript, list, and quote text now always wraps.

## [0.1.7] - 2026-07-21

### Changed

- **Panel theme unified around a single brand accent.** The eleven tabs no longer
  each own a rainbow color; the whole main window now uses one brand indigo
  (auto-brightened in dark mode) with gold as a secondary accent drawn from the
  app icon. Status colors (success/error/threshold), cost blue, and chart source
  colors are unchanged.
- **Neutral surfaces.** Cards and containers moved from 7% tinted fills to a
  neutral `controlBackgroundColor` surface with a 0.5 pt hairline border, so color
  now only appears on data, not on chrome.
- **Codex-inspired spacing and radius scale.** New design tokens in `Theme.swift`:
  module 22 / page 16 / card 16 / row 9 for spacing and 14 / 10 for corner radius,
  applied consistently across all tabs.
- **Shared components.** New `SectionCard`, `CapsuleTabButton` and
  `CapsuleTabTray` in `Styles.swift` replace the per-view card helpers and tab
  bars (settings sections, usage dashboard sub-tabs, main tab bar).
- **Session list selection** now shows a brand-tinted row fill with a 3 pt leading
  indicator bar, Activity Monitor style.

## [0.1.6] - 2026-07-20

### Fixed

- Codex session titles are now named from thread metadata instead of opaque
  ids, resolved across the rollout history.
- Codex plan materialization reworked: plans are extracted per thread with
  stable naming and correct project attribution.
- Codex memory indexing now matches the CLI's actual on-disk conventions
  (global `AGENTS.md` plus per-project files discovered from the project
  scope).
- Expanded test coverage for Codex ingest, plan materialization, and
  skill/memory indexing.

## [0.1.5] - 2026-07-20

### Added

- Sparkle-based signed in-app updates: checks once per installed-app launch,
  explicit approval for download/install, automatic download stays off.
  Disable in Settings → About.

### Fixed

- Release pipeline verifies the EdDSA-signed ZIP and appcast before
  publishing; CI test execution is split from the build, and SwiftPM
  parallelism is capped to fit the runner's memory.

## [0.1.4] - 2026-07-20

### Fixed

- Launch crash affecting Homebrew and manually installed v0.1.3 builds: SwiftPM
  resources are now loaded from the signed macOS `Contents/Resources` layout.
- Packaging: strict code-signing verification plus a packaged-resource runtime
  smoke test.

## [0.1.3] - 2026-07-17

### Added

- Deeper Kimi Code coverage: manage Kimi's global and per-project `AGENTS.md`
  from the Memory tab; the Agents tab lists Kimi's four built-in subagent
  profiles (read-only); the Limits panel explains why opencode / Antigravity /
  Kimi show no gauge.
- Claude plans are editable in-app (preview/edit with atomic save + backup) and
  deletable; other agents' plans are labeled read-only materialized copies.
- Backup: per-source upload breakdown in sync history and a stats composition
  row; configurable per-file retry with exponential backoff; custom sync
  folders uploaded under `<prefix>/<host>/custom/<name>/…`.
- Status-bar right-click shortcut to reset the island position.

### Fixed

- Island position self-heal: a stale custom position saved on a disconnected
  display no longer leaves the island off-screen.
- opencode dead path where `memories/` files could be created but never indexed.

## [0.1.2] - 2026-07-17

### Added

- Full Kimi Code CLI support (6th agent source): sessions browsing and
  transcripts, live island lifecycle from wire-log tailing, per-request token
  records in the usage ledger, skills management and invocation analytics,
  plans indexing, cloud backup inclusion, and `kimi` binary detection.
- New Kimi source badge in Moonshot azure (#1783FF).
- Honors the `KIMI_CODE_HOME` environment variable for relocated data
  directories.

## [0.1.1] - 2026-07-16

### Changed

- App bundle renamed `Eureka.app` → `lulu-lumei-dock.app` (bundle id and data
  directory unchanged; settings and data carry over).

## [0.1.0] - 2026-07-16

### Added

- Initial release: menu-bar Dynamic Island for local AI coding agents with
  live task activity, a ccusage-accurate usage ledger, subscription rate-limit
  gauges, and session / skill / memory / agent management for Claude Code,
  Codex CLI, opencode, Grok, and Antigravity.

[Unreleased]: https://github.com/vinlee19/lulu-lumei-dock/compare/v0.47.0...HEAD
[0.47.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.47.0
[0.46.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.46.0
[0.45.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.45.0
[0.44.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.44.0
[0.43.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.43.0
[0.42.1]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.42.1
[0.42.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.42.0
[0.41.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.41.0
[0.40.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.40.0
[0.39.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.39.0
[0.38.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.38.0
[0.37.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.37.0
[0.36.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.36.0
[0.35.2]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.35.2
[0.35.1]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.35.1
[0.35.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.35.0
[0.34.1]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.34.1
[0.34.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.34.0
[0.33.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.33.0
[0.32.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.32.0
[0.31.1]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.31.1
[0.31.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.31.0
[0.30.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.30.0
[0.29.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.29.0
[0.28.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.28.0
[0.27.1]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.27.1
[0.27.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.27.0
[0.26.2]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.26.2
[0.26.1]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.26.1
[0.26.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.26.0
[0.25.1]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.25.1
[0.25.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.25.0
[0.24.1]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.24.1
[0.24.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.24.0
[0.23.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.23.0
[0.22.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.22.0
[0.21.1]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.21.1
[0.21.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.21.0
[0.20.1]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.20.1
[0.20.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.20.0
[0.19.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.19.0
[0.18.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.18.0
[0.17.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.17.0
[0.16.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.16.0
[0.15.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.15.0
[0.14.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.14.0
[0.13.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.13.0
[0.12.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.12.0
[0.11.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.11.0
[0.10.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.10.0
[0.9.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.9.0
[0.8.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.8.0
[0.7.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.7.0
[0.6.2]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.6.2
[0.6.1]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.6.1
[0.6.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.6.0
[0.5.2]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.5.2
[0.5.1]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.5.1
[0.5.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.5.0
[0.4.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.4.0
[0.3.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.3.0
[0.2.3]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.2.3
[0.2.2]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.2.2
[0.2.1]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.2.1
[0.2.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.2.0
[0.1.9]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.1.9
[0.1.8]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.1.8
[0.1.7]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.1.7
[0.1.6]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.1.6
[0.1.5]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.1.5
[0.1.4]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.1.4
[0.1.3]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.1.3
[0.1.2]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.1.2
[0.1.1]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.1.1
[0.1.0]: https://github.com/vinlee19/lulu-lumei-dock/releases/tag/v0.1.0
