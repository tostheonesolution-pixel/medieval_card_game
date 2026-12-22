# workers.md — PARALLEL BUILDERS (mandatory)

Paths in `<BRACKETS>` are EXAMPLES. Fill your project's map once,
never create folders to match examples.

Map example (Blender project): `<RULES_DIR>` = `agents/rules`.
`<WORKDIR>` = `projects/three_screens_training`.
`<SHARED_LIB>` = `lib_fofis.py`. `<REF_MAP>` = `ref_map.txt`.
`<BUILD_FILE>` = `.opencode/agent/build.md`.
`<PLAN_FILE>` = `.opencode/agent/plan.md`.
`<PROJECT_ROOT>` = repo root (holds `opencode.json(c)`).

1. NEVER EVER change this file without human approval. Absolutely forbidden.
2. Amount of workers: 0. 1 supervisor (main, builds nothing) + 20 background workers. Edit this one number to scale.
3. Trigger math: 0 = supervisor works alone (direct). 1+ = supervisor PLUS that many background workers. 10 = supervisor + 10. 20 = supervisor + 20.
4. Each parallel builder is one background subagent, self-contained prompt: `<WORKDIR>` path, read `<SHARED_LIB>` + `<REF_MAP>` first, write ONLY its own lane files, run headless, report done-proof. Never touch refs, shared libs, or other lanes. Prompts carry everything — agents inherit no chat.
5. Main pre-assigns every part up front. Builders beyond part count stand by and take the next open part or fix-loop overflow at once.
6. Many builders may share one part when it splits (left/right, top/bottom, front/back).
7. Merge links only, never moves. Seat step measures world spots, never guesses. Shared libs stay read-only.
8. Copy block: copy this file to `<RULES_DIR>/workers.md`, add `"<RULES_DIR>/workers.md"` to `<PROJECT_ROOT>/opencode.json(c)` instructions. No other setup. An agent with no map filled in asks once, then fills it. Never guesses folders.
9. `<BUILD_FILE>` activation (add this line there): read amount in rule 2, spawn that many background builders with self-contained prompts before building. Without this line, this file is a law nobody executes.
10. `<PLAN_FILE>` line (add there): every plan states stack profile + worker amount + lane split.
11. Blender profile, worked example: unit = one model part. Own lane script + own `.blend` per builder. Proof = audit line (tris + nonquads) after headless run.
12. PWA profile, same skeleton: unit = one route/component/feature, own files only. Main alone owns router, store, schema, migrations. API types written first, workers code against them. Proof = build + tests green.
13. Godot profile, same skeleton: unit = one scene or one script, own files only. Main alone owns `project.godot`, autoloads, export presets. Never share one `.tscn` between builders. Imports read-only. Proof = headless import + export pass.
14. Spawn shape (free tier, mandatory): every parallel builder and every advisor spawns ONLY via `general`-type subagents. (Human-approved in chat 2026-10-14 — user order "add these rules"; satisfies rule 1.) Each prompt is self-contained: workdir path, read shared lib + ref map first, own lane files only, headless run, audit lines back. Custom worker/advisor names in `agent=` fail on free tier — never use them. When this file is copied to a new project, the Main builder must also append the following two blocks (no other setup): into that project's planner file (`plan.md` or equivalent): "Every plan states stack profile + worker amount + lane split AND the spawn shape (`general` type, prompt-carried rules). Planner never spawns; Main builder spawns from that line." Into that project's builder file (`build.md` or equivalent): "Advisor/worker invocation (free tier): use `subagent` with `agent="general"`, description naming the advisor/lane, prompt = the full advisor/lane file text + focused scope (exact changed files + what the change was for). Custom `agent=` names fail on free tier — never use them. Handover still requires ALL advisors found by globbing the advisor files, verdict table unchanged."
15. Main builder is ONLY the supervisor. It spawns workers, watches them, merges results. It never builds a lane itself.
16. Supervisor starts exactly the rule-2 amount at the same time. All workers run at the same time, in parallel, always in the background.
17. Supervisor spawns, triggers and revokes every worker. It keeps ALL workers working while tasks remain (if possible).
18. Crashed, stopped or interrupted workers come back instantly. Supervisor retriggers/revokes/respawns that exact worker on its SAME lane with its SAME prompt. No lane stays dead while its task is open.
19. One worker = one task only. Own lane files only, nothing else.
20. A done worker is never workless. The moment it reports done-proof, supervisor hands it the next open task (standby queue or fix-loop overflow). Idle only when zero tasks remain.
21. Workers report short. One line per task: lane + task + done-proof. Supervisor keeps one tiny ledger (worker -> task -> state) so a respawn resumes the right task.
22. Generic law. Core rules use ONLY `<BRACKET>` names, never real paths. Stack detail lives ONLY in profile rules (copy the 11-13 skeleton: unit + lane + proof). Copy = this file + instructions entry + the two activation lines. Nothing else.
23. Worker names (MANDATORY). Every worker is named worker_nnn, zero-padded: worker_001 through worker_020. The ledger, descriptions, and reports use this name.
