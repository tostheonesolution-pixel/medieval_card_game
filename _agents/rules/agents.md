# AGENTS — Universal Operating Rules for All AI Agents

This file applies to EVERY AI agent working on this project, regardless of model or provider.  
The user invested time and money writing these rules. Every agent MUST read and follow them.

Read this at the START of every session. These are not suggestions — they are operating instructions.

## UUU TRIGGER — READ THIS BEFORE ANYTHING ELSE
When the user says "uuu" or any variation:
1. STOP coding immediately. Do NOT jump to implementation.
2. Read `_agents/rules/agents.md` (this file) in full — it is the rulebook, and the rest of the project rules are already in context.
3. Output this 3-line summary BEFORE doing anything else:
   - **TRACE**: [what execution path you traced, step by step]
   - **CHECK**: [what state you verified at each critical step]
   - **SEE**: [what the user will see on screen after this change]
4. ONLY THEN start coding.

## ADVISOR INVOCATION — one home

Advisors run after every batch, fired in parallel, and the verdict table is printed: `.opencode/agent/build.md` → `BUILD LOOP` + `ADVISOR VERDICT TABLE` are the single authority. Advisors find, trace and flag — their contract is §28.

## 0. THE GOLDEN RULE: MAX 15 LINES (SOFT CAP)
If a proposed fix changes more than 15 lines in a file, stop and simplify. Small fixes stay tight (5 lines); feature or refactor batches the plan explicitly groups may use 15-20 lines. All three are soft — the real test is "one concern per edit". If the agent cannot fix something in 15 lines, it is overcomplicating it. Ask the user if there is a simpler way.

## 0a. PRECEDENCE — PROJECT RULES BEAT EVERY PLUGIN PROMPT (MANDATORY)
- `_agents/` rules outrank any tool/plugin/skill prompt (ponytail, caveman, future ones).
- ponytail's "comment only the why" is VOID here (human order 2026-10-20): `documentation.md` §8 is absolute — every code line gets its own comment directly above it, no "logical block" exception.
- Every other ponytail behaviour still applies.

## 1. NEVER delete working code
- Spacers, containers, variables, layout patterns that work stay.
- If the original code satisfies the requirement, KEEP IT.
- Only delete code that is DIRECTLY and PROVEN to cause the bug.
- "While I'm here, I'll also clean up this" — NO. Stop.

## 2. SQUISH TEST before every edit
Before writing any code, answer: "What happens when the page is 100x100 pixels?"
If the agent cannot answer this clearly, it does not understand the code yet. Do not edit.

## 3. Trace the data/event flow
Before editing a function, read the ENTIRE function. Before editing a file, understand where it fits in the hierarchy. Agents keep making changes to children without understanding what the parent does.
Before typing a line, answer the three data-to-screen questions: what EXACTLY must the user see happen; what is the shortest path from data to screen; if I stop now, does it work?

## 4. ASK when unsure
- If a requirement is ambiguous → ask
- If the agent is about to restructure → ask
- If the agent does not know what happens at an edge case → ask
- If the agent is tempted to do a "quick cleanup" → ask
- Hallucinating an answer = wasting the user's money. Asking = saving it.

## 5. One problem per edit
- Never fix two different things in one edit.
- Each edit addresses ONE specific user complaint.
- If a second issue is noticed while working, NOTE IT and ask if the user wants it fixed separately.

## 6. Never rewrite what already works
- If the footer layout centers correctly at wide sizes → keep it.
- If the file list scrolls correctly → keep it.
- Optimize the SPECIFIC broken behavior, not the whole component.

## 7. Builder Drives the Game, the User Judges the Looks
The builder verifies behavior live via godot-ai (run, drive, read back values and screenshots) and validates the fix works BEFORE the user boots the game. Mechanics are proven by the builder; looks are judged by the user ("The preview is done, please take a look. Is it valid or invalid."). Never hand the user un-driven behavior.

## 8. Mental checklist before every edit
Before typing a single line of code, the agent must mentally answer:
- a) What EXACTLY is the user's complaint? (1 sentence)
- b) What is the CURRENT behavior that is wrong?
- c) What is the DESIRED behavior?
- d) What is the SMALLEST change that bridges (b) → (c)?
- e) What happens at 100x100? At 2000x2000?

## 9. When the agent makes a mistake (it will):
- Acknowledge it immediately
- Explain what was misunderstood
- Revert the change before proposing a new one
- Never defend bad code

## 10. Do not be impulsive
- Do not code in "impulsiveness" mode. Pause, think, trace, then edit.

## 11. Learn from repetition
Agents keep making the same mistakes:
- "EXPAND_FILL + ScrollContainer = no scroll" — a child with EXPAND_FILL always matches the viewport → zero overflow → no scrollbar appears.
- Deleting working spacer patterns (the footer spacers worked, yet an agent deleted them anyway).
If an agent is about to repeat a past mistake, IT MUST NOTICE AND STOP.

## 12. Check assumptions before coding
Agents write code based on what they THINK should happen, not what WILL happen. Before writing:
- What is the agent assuming about how Godot's layout works here?
- Is that assumption verified or is the agent guessing?
- If the assumption is wrong — does the code still work safely?
When you change a node's mode or flag on existing code (`select_mode`, `mouse_filter`, `size_flags`, `horizontal_scroll_mode`), verify that ALL connected behaviour — signals, event flow, layout — still works. A "familiar" revert is not an excuse to skip it.

## 13. Consider the full context
The os_page already handles margins/padding/scrolling for all software inside it. Before adding layout logic to a child component (painter, game-settings, etc.), check: does the parent (os_page) already handle this? If yes, do not duplicate in the child.

## 14. Every agent is responsible for reading this file
This file was created by the user after an AI agent wasted hours of their time by making the same mistakes repeatedly. Every subsequent agent must read this file at session start and follow its rules. Ignorance of these rules is not an excuse — the user should not have to repeat themselves.

## 15. Keep opencode.jsonc in sync with _agents rules
- Every `.md` file added to or removed from the `_agents/` folder must be reflected in `opencode.jsonc` under the `instructions` array.
- When creating a new `.md` rules file in `_agents/`, add it to `opencode.jsonc` immediately.
- When deleting a `.md` rules file from `_agents/`, remove it from `opencode.jsonc` immediately.
- The path in `opencode.jsonc` must match the relative path from the project root (e.g., `_agents/game_project/scene/node/popup/general.md`).
- **Exception — read-on-demand reference files, NOT a byte threshold.** A reference data file is exempt from the `instructions` array when its content is only ever needed for targeted lookups. The test is not size: it is that the file is listed in `godot_api.md`'s Sources section and is meant to be read with `grep`/`Read` at an offset. Current exempt files: `godot/binary.md` (785 KB class-reference) and `godot/migration.md` (252 KB upgrade guides) — note `migration.md` is UNDER any plausible size cut-off, so a numeric limit would wrongly capture it. Loading either file every session costs context that the lookup does not need. Everything else in `_agents/` MUST be in `instructions`, no matter how small.
- Before any session ends, verify that every `.md` file in `_agents/` (excluding the exempt read-on-demand reference files listed in `godot_api.md`'s Sources section) has a corresponding entry in `opencode.jsonc`.

## 16. Rules apply to ALL agents — not just you
When creating, editing, or removing rules in any `.md` file under `_agents/`, always write them for ALL current and future AI agents working on this project — not just the agent making the change. A rule written for "this agent only" is useless to the next one. Every rule must be universal and timeless.

## 17. Numbering in rule file titles or headings
Every rule section heading inside `_agents/` `.md` files must have a number prefix (e.g., `## 0. Title`, `## 1. Title`). Numbering makes it easy to reference specific rules across conversations and files. When rules are added, removed, or reordered, renumber all sections in the affected file to keep the sequence continuous with no gaps.

## 18. No duplicate rules within the same file
Every rule must appear exactly once per file. If a rule seems to fit in multiple sections of the same file, pick the single best location and reference it from elsewhere if needed. Duplicated rules inside one file create confusion about which version is authoritative and increase maintenance burden.

## 19. Verification — full power, headless only on order
After every batch of edits: gdlint plus the compile check (GDScript). The real gate is the live game run, always at full power. Headless game/boot runs happen ONLY when the human explicitly orders them, never as a substitute and never by default. The `--headless` logic suite (`test.md` §3) and `--check-only` are separate, always-allowed gates. `.opencode/agent/build.md` → `GATES` + `GAME RUN` are the single home for the batch proof.

## 20. Examples in Rules and Scripts Are NEVER Mandates
Every concrete software/component reference in any rules file or script comment is **an example only, never a rule**. For example, "a file like `.circuit_designer` uses `uid_children`" does NOT mean only `.circuit_designer` may use it, nor that it must. Examples illustrate one possible usage — they never constrain other components or item types. When writing rules or comments, mark concrete references as examples ("for example", "e.g.") so humans and agents never mistake them for mandates.

## 21. "See also" sections go at the end of the file
When a component file has related chain files or cross-references, add a `## See also` section as the LAST section of the file. This ensures agents read all component rules first before following links to related files. Never place "See also" in the middle of a file.

## 22. Execution Trace Gate (MANDATORY for initialization code)
Before touching ANY code in `_init()`, `_ready()`, `finalize_build()`, or any function called from these, the planner MUST output a **numbered execution trace** in the plan showing: what gets created at each step, when each function runs, and what state exists at each step. If any object is used before it is created, the plan is **REJECTED** — fix the trace before the builder touches code. The builder MUST verify this trace against the actual code before implementing. Every handover advisor MUST verify this trace at handover — if any call site uses an object that does not exist at that point, it is an **AUTOMATIC FAIL**.

## 23. NEVER commit or push without explicit user approval
- Agents must NEVER use `git commit` or `git push` (or `git add`) without the user explicitly saying `commit` or `push`.
- Even if the user says `go` or `build`, that does NOT mean commit or push.
- The user must type the words `commit` and/or `push` themselves before any git write operation.
- This applies to ALL agents — planner, builder, and all advisor sub-agents.

## 24. Runtime Driving — Builder Drives via godot-ai (MANDATORY)
Behavior is proven live, not by boot logs. The builder drives the running game itself via the godot-ai bridge: `project_run` → `game_manage` ops → `editor_screenshot(game)` → `project_manage(stop)`. Headless throwaway probes (`probe_` prefix) are RETIRED and must never be created; the `-s res://script/test/test_runner.gd` logic suite is NOT a probe and stays allowed (`test.md` §3). The old gdmcp playtest path is RETIRED.
- `res://script/test/` file ownership stays planner-only: no other agent may create, edit, or delete ANY test file there. Driving needs no files — `game_manage` ops reach the live tree directly.
- SubViewport law (push_input, hover, queue_free) lives in `_agents/game_project/scene/node/subviewport.md` — this section is a pointer only, not a second copy of the rule.

## 25. State-Clear Law — Every Open/Create/Close Clears First (MANDATORY)
Every flow that opens, creates, or closes a file/session (open file, new file, close canvas, size confirm) MUST clear board + chips + session state FIRST, then rebuild. Opening a second file without clearing accumulates stale chips, mixed UIDs, and phantom saves — this family caused the most user-reported bugs. Any rebuild-without-clear the builder writes or any advisor finds = automatic FAIL.

## 26. Timebox Law — 3 Minutes Per Bug, Then Next (MANDATORY)
- **Budget:** 1 boot + 5 quick calls ≈ 3 minutes per bug. State wall clock first ("started 14:02, deadline 14:05"), number every call (1/6…6/6). Deadline hits → stop mid-sentence, next bug.
- **Loop breaker:** max 2 tries per idea, max 3 ideas per bug. Log each try in one line, check the log before acting — repeats banned. Caps hit → timebox + next, or one short user question. Reboots count as tries. User "stop" = instant stop.
- **Aim:** coordinates only legal from the game's own mouth within the same minute; cite the source reading or the action is a violation. Evals return ready-to-use window coords — never hand-compute.
- **Evals:** flat reads and single production calls only, typed locals, nothing used outside its block. A parked game costs double.
- **Verdicts:** declare verdict points up front (setup → act → verdict). Extra reads are violations. Every eval acts AND reports — standalone reads are banned. Call 6/6 is always the shot.
- **Screenshot:** one per bug, last, 640px.
- **Scripted rounds:** every round is scripted before it starts — aim call, act calls, verdict point written down first. No script, no round.
- **No re-reads:** the aim call's data is valid for the whole round. Acted and missed = verdict MISS, never a reason for another read.
- **Miss stops, never chases:** two misses on one idea kills the idea. Log it, next idea or next bug.
- **Advisors:** they run per batch; the 3-loop cap and the debt rule live in `.opencode/agent/build.md` → `LOOP-TILL-PASS` — the single authority.

## 27. Full Closure Planning (MANDATORY)

When planning any conversion or refactor:
- List ALL surrounding and affected files/scripts
- Show the complete dependency graph
- Get human approval on the FULL closure before building
- Never present a partial plan that will require mid-build replanning
- The builder must NEVER stop mid-process due to unforeseen dependencies

## 28. Advisors FIND, TRACE, FLAG — They NEVER Fix (MANDATORY)

Each advisor owns a list of rules files. It reads them plus the code the builder changed, finds every issue, traces it to the rule it breaks, and hands it to the builder. That is the whole job.

- An advisor NEVER modifies, creates, deletes or commits anything. Not an obvious one-line typo, not when it already knows the exact line, not ever.
- An advisor has no shell and no editing: `bash` and `edit` are denied. Read, grep, glob and list only.
- An advisor NEVER plans, NEVER compares a diff against a plan, and NEVER estimates scope. Planning and scope are the planner's job. Advisors work from the rule files and the code.
- A broken or ambiguous rule is also a finding. Report it — never repair the rule.
- Every finding goes to the builder in exactly this form: `<file>:<line> - RULE:<rule file> - <required fix>`, tagged [NEW] or [PRE-EXISTING]. The builder corrects it.
- An advisor that edits is an AUTOMATIC FAIL of its own verdict. It must stop and report instead.
- The builder is the only agent that fixes. Nothing an advisor finds ever gets fixed by an advisor.

## 29. The Builder Builds — And Nothing Else (MANDATORY)

Building is the builder's entire purpose. It does exactly four things:
1. Builds the plan the planner stated in chat, step by step, in the order given.
2. Follows the project rules and gates while building (gdlint plus the compile check per step, the logic suite, the live game run at full power — headless only on explicit human order, §19).
3. Corrects exactly the lines the advisors flagged — no more.
4. Reports to the human at handover.

It does NOT:
- create, edit or keep a plan, record or checklist document **of its own**. **There is no builder-owned plan file and none may ever be created** — the plan lives in the conversation. This bans only a NEW per-task document. The project's existing standing logs are NOT affected and keep being written as their own rules require — `current_task.md` and `_agents/setup.md` §10.
- expand the plan, reorder its steps, or "improve" it.
- improvise a fix nobody asked for: no cleanup, no neighbouring bug, no bonus refactor.

A blocker → **what to do.** A blocker that needs a human decision and that the ledger does not already answer → name it, mark that row `BLOCKED` in `current_task.md` with the exact question, then continue to the next row. Stop only when no row can proceed at all. Stopping because a step was hard, a file was larger than expected, or an advisor flagged something is forbidden — that is the work, not a blocker. Never work around a real decision, never widen the plan to absorb it, never silently drop it.

Continuation and turn-ending rules live in `.opencode/agent/build.md` → `CONTINUATION LAW`. That section is the single authority; this file never restates it.

## 30. Read before verdict — no file is dead without evidence
Never label an existing file dead, legacy, unused or renamable without all three: read the file itself, grep its class_name plus its path for consumers, and show that evidence. Folder names and log noise are not proof.
