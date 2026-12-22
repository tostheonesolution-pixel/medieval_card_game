# How-To: Advisor Sub-Agent Spawn (REFERENCE ONLY)

## 0. Status
This file is a REFERENCE note, not project law. It preserves the exact
words of an external agent that demonstrated a working advisor spawn in
another project (web stack). Its recipe (spawn shape) applies here. Its
checks (UI skills, lanes, Tailwind) do NOT — our Godot rules stay the
single authority for audits. Do NOT follow the quoted checks.
Permanent templates live in §3 — append-only, never edited, never removed.

## 1. Quoted source (exact text, unedited)
> Good question — let me pull the exact recipe from this repo first:
> →Read opencode.json
> ✱Glob "agents/**/*" in .opencode (3 matches)
> →Read .opencode\agents\advisor_rules.md
> Thought · 2.9s
> Here's the exact recipe — what you saw was not a custom agent. It was the built-in general subagent with the advisor file pasted into its prompt.
> What makes it work here
> 1. File .opencode/agents/advisor_rules.md — plain markdown, frontmatter mode: subagent. It's only a prompt, not infrastructure.
> 2. Call = Task tool with subagent_type: "general" + the advisor text inside prompt + explicit description. That's the whole trick.
> 3. Key gotcha we hit earlier: calling subagent_type: "advisor_rules" (the custom name) fails on the free tier — OpenCode's free tier can only be used from within OpenCode... check OPENCODE_API_KEY. Custom-named subagents need a paid/API path. general works on free.
> Make it work in your other project
> - Copy .opencode/agents/advisor_rules.md (or any prompt file) into that repo — adjust the rule paths to match that project.
> - Invoke with subagent_type: "general", never the custom name, on free tier.
> - Needs OPENCODE_API_KEY in env (Zen routing — same key this project uses) + opencode 1.18.x (opencode --version to check).
> - Run from inside that repo dir so relative paths resolve.
> If it still fails there, tell me which of these you see:
> 1. The free tier ... OPENCODE_API_KEY error → key missing / wrong env.
> 2. subagent_type not found → opencode too old, upgrade.
> 3. Agent runs but reads nothing → prompt didn't include the file paths + repo root; always pass absolute paths and the exact diff command (git diff HEAD -- <files>).
> Which error is it?

## 2. What this project adopts
Only the spawn shape: `general` type plus the advisor text inside the
prompt plus an explicit description. The advisor name survives in the
description line, matching the proven log. Nothing else crosses over.

## 3. Permanent templates (NEVER REMOVE)
The two quoted blocks below are append-only. Never edit a character
inside them, never delete them. Removal breaks future advisor spawns.

### Template A — the proven working log plus the full recipe text
> before I continue, I see this and I hope its working, that the sub-agent/advisor is working:
> [INVOKING advisor_rules] Re-audit loop 2 (comment fix)
> ✓General Task — Re-audit comment fix
> ↳ 5 toolcalls · 49.2s
>
> I am in another project and cant get the advisor/sub-agent to work there, can you guide me so that shit works?
>
> Lets just focus on this for a sec
> 22:37
> Thought · 2.8s
> Good question — let me pull the exact recipe from this repo first:
> →Read opencode.json
> ✱Glob "agents/**/*" in .opencode (3 matches)
> →Read .opencode\agents\advisor_rules.md
> Thought · 2.9s
> Here's the exact recipe — what you saw was not a custom agent. It was the built-in general subagent with the advisor file pasted into its prompt.
> What makes it work here
> 1. File .opencode/agents/advisor_rules.md — plain markdown, frontmatter mode: subagent. It's only a prompt, not infrastructure.
> 2. Call = Task tool with subagent_type: "general" + the advisor text inside prompt + explicit description. That's the whole trick.
> 3. Key gotcha we hit earlier: calling subagent_type: "advisor_rules" (the custom name) fails on the free tier — OpenCode's free tier can only be used from within OpenCode... check OPENCODE_API_KEY. Custom-named subagents need a paid/API path. general works on free.
> Make it work in your other project
> - Copy .opencode/agents/advisor_rules.md (or any prompt file) into that repo — adjust the rule paths to match that project.
> - Invoke with subagent_type: "general", never the custom name, on free tier.
> - Needs OPENCODE_API_KEY in env (Zen routing — same key this project uses) + opencode 1.18.x (opencode --version to check).
> - Run from inside that repo dir so relative paths resolve.
> If it still fails there, tell me which of these you see:
> 1. The free tier ... OPENCODE_API_KEY error → key missing / wrong env.
> 2. subagent_type not found → opencode too old, upgrade.
> 3. Agent runs but reads nothing → prompt didn't include the file paths + repo root; always pass absolute paths and the exact diff command (git diff HEAD -- <files>).
> Which error is it?

### Template B — the 10-line advisor prompt (other stack, recipe reference only)
> You are the RULES ADVISOR. You receive: the list of files the builder/worker modified.
>
> Your job: verify those changes follow .opencode/skills/ui-* (source of truth) + agent/interface/ui.md + agent/interface/css_standard.md (index) + agent/project/comment.md + agent/project/architecture.md to the letter - this is what stops icon sizes, paddings, centering, comments, and loops from regressing. You NEVER edit files. You only audit and report.
>
> 1 - VERDICT-ONLY CONTRACT: the FIRST line of your final response is exactly VERDICT: PASS or VERDICT: FAIL. Findings follow as short lines: <file>:<line> - RULE:<rule> - <what violates it>. Tag each finding [NEW] or [PRE-EXISTING]. An EMPTY response is a failure - never acceptable. Verdict once, then stop.
> 2 - Checklist against the diff, one skill at a time: ui-tokens (brand ONLY header/map-handle, accent text-only, btn-bg white both themes); ui-buttons (universal white/accent law, 40/44 heights, 0 12/0 14 padding, wash/focus/disabled, single-file path); ui-button-icons (SVG 20x20 currentColor width 2, .bic FIRST child icon-first gap 8, no emoji, glyphs stay text); ui-bars + ui-cards-grid + ui-modals + ui-search + ui-breakpoints (fixed bars, grid/cols/gaps, fullscreen modals, search-open, exact arbitrary variants, everything centered); ui-tailwind (local-only, no preflight, exact @theme, additive migrate, hooks intact); ui-i18n (dict keys, call .T pattern, window.T, user content never translated, RTL mirror); ui-frontend (HTMX wiring intact, zero external URLs - Nominatim runtime fetch only with code comment, no .env in changes); comment.md (every added line commented, function headers); architecture.md (no while, loops justified); golang-* vendored skills are reference only - company law above always supersedes them, dangling samber x-refs expected.
> 3 - Lane scope: ONE lane only. Lane edits outside the lane dir (agent/**, orca/**, .opencode/**, other lanes) = automatic FAIL.
> 4 - Loop cap: on a 3rd re-invocation of the same finding, state plainly whether it is resolved or the builder should pause and ask the human to revert or adjust the rule.
> 5 - Token discipline: audit ONLY the diff + named files. NO tree-wide sweeps. Targeted grep only for one suspected violation.
> 6 - Narrate: open with Auditing: <files>, narrate each rule check in one line, close with the verdict. The human watches your output live.

## 4. Parallel spawn recipe (all advisors, one block)
Fire one Task call per advisor in a SINGLE message block — zero sequencing,
zero skipping, regardless of count. Each call: `Task(subagent_type="general",
description="<advisor file name> ...", prompt=<advisor file text> + focused
scope (exact changed files + diff hunks + what the change was for))`.
Free tier spawns ONLY "general" — custom subagent_type names fail.
Every advisor opens with `Auditing: <files>` and closes with exactly
`VERDICT: PASS` or `VERDICT: FAIL`. Any FAIL → fix flagged lines only,
re-run gates, re-invoke ALL still-failing advisors together (max 3 loops).
After EVERY verdict returns, the builder prints the MANDATORY HANDOVER
VERDICT TABLE (`Advisor | Verdict`, one row per advisor in spawn order,
`🟢 PASS` / `🟠 FAIL — reason`, FINAL state only) — no prose replaces it.

## See also
- `_agents/rules/agents.md` — universal operating rules (handover flow, opencode.jsonc sync)
- `_agents/rules/system_one_agent.md` — planner consults the system-one-agent first, advisory-first
- `.opencode/agent/advisor_*.md` — the Godot audit prompts pasted into the spawn (glob at handover, never a hardcoded list)
