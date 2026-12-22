# System-One Agent Rules (system-one-agent guidance for ALL agents)

## 0. Purpose
The system-one-agent gives fast, structured pre-task guidance so every plan
starts from typed predictions instead of guesses. These rules bind ALL
agents: planner, builder, and every advisor read and follow them.

**THIS LAW NAMES NO AGENT, AND MUST NEVER BE EDITED TO NAME ONE.** The
installed agents, their folders, helpers, answer fields, confidence fields,
server requirements and measured behaviour all live in
`ai/system_one/REGISTRY.md`, and each agent folder ships a machine-readable
`capability.json`. Adding, removing or replacing an agent is a REGISTRY
change and never a law change. A law that hardcodes agent names rots the
moment the roster changes — that is the whole reason for the split.

Read the registry when you need to know *which* agents exist or *how* to call
one. Never guess a field name, a folder, or a helper — read them.

## 1. Planner always checks first
A planner ALWAYS consults the system-one-agent BEFORE drafting any task,
issue, or fix plan. The consultation happens first, never after the plan is
written. A plan with no system-one-agent check recorded is incomplete.

## 2. Ask ALL system-one-agents in parallel — never skip, never sequence
When more than one system-one-agent exists, the planner sends the SAME state
and the SAME standard question pack to EVERY installed agent in the SAME
turn (parallel, one message / one batch — not one after another). This holds
regardless of how many agents are installed (2 or 20, same rule). Asking one
agent is never an excuse to skip another — skipping any agent is FORBIDDEN.
Sequencing them (wait for A, then ask B) is FORBIDDEN. Rule §1 (always ask)
stands first; this rule stands second.

### 2a. Every agent votes on every row; agree = PASS, disagree = FAIL
After the parallel answers return:
- If EVERY agent answers all three rows (they always do — see §8c), and no
  cell is 🟠, and all agents agree on `affected_area` → framing **PASS** →
  **STOP IMMEDIATELY** (no further framings). The planner then presents the
  §11 table AND the plan to the human at once — stopping without presenting
  is FORBIDDEN.
- If ANY cell is 🟠, OR the agents disagree on `affected_area` → framing
  **FAIL** → present the §11 table to the human and ask the human.
- **There is no third state.** Every cell is 🟢 or 🟠. A row nobody may sit
  out, a probability nobody may skip, a "soft" verdict — none of these exist
  in this law. If an agent did not answer a row, that is a FAILED
  consultation and the invocation is wrong (§15), not a row to be waived.
- An unreachable agent is recorded in one line and does not invent a fake
  vote (see §9). That is the ONLY way an agent does not vote.

## 3. Tools ready with best predictions
A planner always has the tools ready and the best predictions in hand:
- the helper for EVERY agent listed in `ai/system_one/REGISTRY.md` loaded
- the standard question pack prepared for EVERY agent
- answers from EVERY installed agent received before planning begins.

### 3a. A slow call is not a hang
A full consultation takes on the order of seconds per agent. Per-agent
measured wall clock is tabulated in `ai/system_one/REGISTRY.md` §3. Exceeding
it is NEVER a reason to declare an agent broken (§15) or to skip it (§2).
An agent that reloads a checkpoint per call pays that cost every time; that
is a known inefficiency, not a fault.

## 4. Use the hand as much as possible
A planner always uses the help of the system-one-agent as much as possible:
per task, per issue, per fix. When in doubt, ask the system-one-agent again
rather than guessing. Guidance is cheap; wrong plans are expensive.

## 5. Free / local models only
Every installed system-one-agent runs free and local. No paid API, no
per-call billing, no key required at query time. Per-agent checkpoint names
and any telemetry requirements are in `ai/system_one/REGISTRY.md` and each
agent's own README — never in this law. If an agent's setup needs a secret,
that is a gap to report to the human, never a reason to read a key file
(§6).

## 6. `.env` Is Human-Owned — Never Touch It

One home: `AGENTS.md` → `MANDATORY: NEVER TOUCH .env`.

## 7. Record guidance in every plan
Every plan records the system-one-agent question IDs, the returned answers
(from EACH agent), and how the plan changed because of them. When guidance
confirms the approach, the plan says so in one line. No silent
consultations.

## 8. Standard pack per task, issue, or fix
Each consultation uses the standard pack (reversible, area, confidence) from
each agent's own `*_questions.json` — the identical three questions in every
folder — plus any task-specific questions. Task-specific additions never
replace the standard pack. Every consultation states the full plan context:
areas, tools, addons, plugins, logics, scripts, classes, components,
objects, SubViewports, MCPs, and everything the plan touches — so the agents
know the full plan, never a slice of it.

### 8b. Read answers as data — NEVER judge by console output (MANDATORY)
An agent returning "empty" answers is the single most common false failure,
and it has already cost this project real time.
- PowerShell's default table formatting renders a **nested** object as its
  KEYS with the values appearing blank: `@{is_change_small_reversible=;
  affected_area=; confidence=}`. That is a DISPLAY artifact of
  `| Out-String` on a nested `PSCustomObject`, **not** empty model output.
- ALWAYS read the values: `$r.answers.<question_id>.<field>`, or
  `$r | ConvertTo-Json -Depth 6`.
- NEVER declare an agent unreachable, empty, or broken from console/table
  output alone. Prove it by reading the actual values first.
- A real empty result is `{}` or a JSON object whose fields are genuinely
  absent — confirm by reading, then re-check the helper against the README
  invocation before logging any outage.

### 8c. The shared answer contract — why every agent can always vote
Every system-one-agent answers the standard pack with the **same three
answer field names**, and that uniformity is the contract:

| Question id | Answer field | Meaning |
|---|---|---|
| `is_change_small_reversible` | `noul` | how sure the agent is the task IS small and reversible |
| `affected_area` | `choice` | the area label the agent picked |
| `confidence` | `score` | chosen level — `0` Risky, `1` Confident, `2` Solid |

**Every gate in §13 is computed from these three fields and nothing else.**
That is deliberate: it means an agent that ships no confidence number at all
still votes on all three rows, so there is never a reason to invent a third
verdict state, waive a row, or let one agent sit out.

Confidence numbers (a probability, a label fit, a temperature-scaled score —
each agent has its own, listed in the registry) are **display text inside the
cell by default, never a gate.** Applying one shared numeric floor across
different scales is how a perfectly accurate agent gets auto-failed: the
measured per-agent ranges differ so widely that a single threshold is
meaningless for at least half the roster. Verdict comes from the answer;
the number is decoration — with exactly two exceptions, both floors read
per agent from its own `capability.json`: the §13 case-A 20% floor on
`is_change_small_reversible` and the §13 70% certainty floor on the area
row.

Read the exact confidence field name for an agent from its `capability.json`
or the registry — never assume a field name is shared, and never assume a
similarly named field holds the same quantity.

## 9. Fallback when unreachable
The system-one-agent advises; it never hard-blocks. When an agent cannot be
reached — an endpoint, a local checkpoint, a server that is not up — the
planner records the reason in one line and proceeds with the remaining
reachable agents. A missed consultation is a noted gap, never an excuse to
stop. If NO agent is reachable, note that and still ask the human before a
risky plan. An agent recorded here gets no vote and no verdict cell; it does
not become a soft or partial vote.

## 10. Show all three results to the human — MANDATORY, never skipped
Every task, issue, and step reports all three standard-pack results
(`is_change_small_reversible`, `affected_area`, `confidence`) to the human
with the plan — **once per agent** when multiple agents answered. Skipping,
summarizing away, or forgetting any of the three is FORBIDDEN. A plan
delivered without all three results shown is incomplete.

## 11. Table format — MANDATORY, binary, Answer rows, Agent columns

Every consultation prints ONE table covering EVERY reachable agent. Rows =
exactly these three answers, in this order: Reversible, Area, Confidence.
Columns in this exact order: `Answer` | one column per reachable agent, named
by that agent's own `agent_name` and ordered as the registry lists them |
`Gate`.

**Cell format (STRICT — this exact shape, and only two states exist):**
- PASS: `🟢 PASS (NN%)` — or `🟢 PASS` with no number when that agent ships
  no confidence number for that row (never on the Area row: an agent with no
  certainty there fails it).
- FAIL: `🟠 FAIL (NN%)` — or `🟠 FAIL` with no number, same reason.
- The verdict word always comes FIRST, before any number. Percent only (81%,
  never 0.81). A missing number is simply omitted — **never** printed as
  `0%`, `n/a`, `null`, or a substituted similarity value.
- Optional context after the number, same style as the old format:
  `🟢 PASS (77%, game_logic)`, `🟢 PASS (94%, Solid)`.
- 🟢 = PASS, 🟠 = FAIL. **These two emoji are the only colours in the table.**
  No third symbol, no neutral marker, no "advisory" state — HTML colour spans
  do NOT render in this project's chat/TUI, so emoji is the colour mechanism.
- The number inside a cell is read from the field named in that agent's
  `capability.json`. It is display text and NEVER changes the verdict —
  **with exactly two exceptions: the §13 case-A 20% floor on
  `is_change_small_reversible`, which is a gate for the agents whose
  `capability.json` declares a probability on that row, and the §13 70%
  certainty floor on the area row.** Every other number is decoration.
- Gate column states the rule the verdict came from (see §13), not a
  percentage floor the agent has to clear — except the case-A Reversible
  floor and the area-row certainty floor named in the bullet above.
- An unreachable agent STILL gets its column (§9), with the reason printed
  under the table.

Example shape — `<agent A>`…`<agent D>` are placeholders standing for
whatever the registry lists; the real measured example, with real names, is
in `ai/system_one/REGISTRY.md`. The two 🟠 cells below stand for an agent that
FAILS its row, whatever the reason that agent is in the losing case:

| Answer | <agent A> | <agent B> | <agent C> | <agent D> | Gate |
|---|---|---|---|---|---|
| Reversible | 🟢 PASS (24%) | 🟠 FAIL | 🟠 FAIL | 🟢 PASS (48%) | per-agent case, see §13 |
| Area | 🟢 PASS (77%, game_logic) | 🟠 FAIL (95%, docs_or_tooling) | 🟠 FAIL | 🟢 PASS (96%, game_logic) | majority label and 70% certainty |
| Confidence | 🟢 PASS (94%, Solid) | 🟠 FAIL (55%) | 🟢 PASS | 🟢 PASS (85%, Confident) | chosen level is not Risky |

**Read this example for what it teaches:** the two Area columns that picked
`game_logic` pass because they match each other and their own certainty for
that label reaches the 70% floor; the lone dissenter fails even though its
number (95%) is the highest in the row, and the cell with no number fails
too, because the area row needs a certainty. Area is judged by **agreement
first, then by the agent's own certainty** — a confident wrong answer is
exactly the failure worth catching, and a weak answer never counts as a
pass. Cells with no number still vote, and no cell is ever neutral.

No table = incomplete plan. Table missing a column for any reachable agent =
incomplete plan.

## 12. Human rejects FAIL-gated plans — MANDATORY
A plan whose gates do not ALL pass is NEVER accepted. The human rejects any
plan or task where any agent FAILs any gate (§13). The planner then presents
the §11 table to the human (§14) — never ships, never starts building.

## 13. The gates — from the ANSWER, not from a probability — MANDATORY
Report answers in the human's words; percent values only (64%, never 0.64) —
raw decimals are FORBIDDEN in human reports.

Each cell is decided by the agent's own answer field (§8c). There are three
gates, one per row, and every agent votes on all three:

| Row | Answer field | 🟢 PASS when | 🟠 FAIL when |
|---|---|---|---|
| Reversible | `noul` | see the two cases in the Reversible rule below | see the two cases in the Reversible rule below |
| Area | `choice` | the label matches the label the MAJORITY of agents chose **AND the agent's own certainty for that label is at least 70%** | it is the lone dissenter, **or its certainty is below 70%**, **or it ships no certainty for this row** |
| Confidence | `score` | the chosen level is `1` Confident or `2` Solid | the chosen level is `0` Risky |

Rules for reading these:
- **Reversible has two cases, split by what the agent actually measures.**
  The `noul` value is NOT the same quantity for every agent, so a single
  numeric floor is only meaningful for the agents that emit a probability
  (read the agent's `capability.json` `percent_field` to know which).
  **The discriminator is a per-AGENT fact read from that agent's
  `capability.json` — never a per-call claim.** A `noul` number cannot
  exempt its own agent from the floor.
  - **Case A — Agent's `capability.json` declares a probability on this row** (its
    `percent_field` for `is_change_small_reversible` is a field name, not
    `null`): compare that probability to the 20% floor. `> 20%` passes,
    `≤ 20%` fails. This is a strict floor and a disagreement is a real
    signal — a bulk conversion or a multi-file refactor is genuinely not a
    small reversible fix, and agents that say so are RIGHT. Never soften
    this floor to a majority to make a plan pass.
  - **Case B — Agent's `capability.json` declares NO probability on this row**
    (`percent_field` is `null`): its `noul` is display text only and MUST
    NOT fail it — gating an agent on a number it does not produce is a
    measurement defect, not a model opinion. It still votes, and its
    verdict on this row is decided by majority alone: the majority
    position passes and the lone dissenter fails. If an agent's payload
    carries `advisory_only: true` or a `method` field, that marker is
    emitted unconditionally by that agent's own client wrapper (the path is
    that agent's `client` key in its `capability.json` — e.g.
    `gliner2_client.py`, not a folder-derived
    template) and is NOT model-authored —
    read it as confirmation, never as a self-declared exemption, and keep
    `capability.json` and the wrapper in agreement.
- **Area is majority agreement PLUS a certainty floor.** If every agent agrees,
  the majority still passes and each dissenter fails - a lone dissenter is
  the signal worth reading, because it is how a confidently miscategorised
  area gets caught before it is built. On top of the majority, an agent
  passes the area row only when its OWN certainty for the label it chose
  reaches **70%**: a weak answer never counts as a pass, however unanimous
  the vote was. The certainty is read from the agent's own `capability.json`
  `percent_field` for this row, exactly as the reversible row reads its
  number:
  - **An agent that declares a certainty for the area row** (its
    `percent_field` for `affected_area` is a field name, not `null`): that
    certainty must be `>= 70%`. Below it, the agent fails the row.
  - **An agent that declares NO certainty for the area row** (its
    `percent_field` is `null`): it cannot pass the area row at all. A vote it
    cannot back with a number stays advisory, and the human's approval is
    the gate for it.
- **Confidence** is the chosen level, nothing more. Requiring a
  distribution (`P(Risky)`, `P(Confident)+P(Solid)`) is FORBIDDEN: no agent
  is required to emit one, and at least one installed agent emits none at
  all. If an agent does emit a distribution you may mention it in the cell
  as display text; it never decides the verdict.
- If a cell's number looks inconsistent with its verdict, that is a **client
  or field-selection bug, not a model result**: re-read the field from the
  agent's `capability.json` and report the bug. Never resolve it by picking
  the friendlier line.

## 14. One framing only — present results to human (MANDATORY)
- Consult **one framing** (the same framing text goes to ALL agents in
  parallel per §2). Never pre-batch framings; never 4-at-once as separate
  plan variants.
- Present the §11 table AND the plan to the human in a short, nice table.
  Let the human decide.
- No retry loops. No "try again" framings. One consultation, one table,
  human decides.

## 15. Outage-proof first, plan second — MANDATORY
An empty or failed agent answer is NEVER recorded as "unreachable" (§9) until
the caller proves the invocation itself is correct: right helper script, right
params per that agent's README, plus one retry through that helper's retry
path. A wrong call is a caller bug — fix the call, re-query, and only then
read the gates. A proven-broken agent (correct call + retry still failing)
keeps the §9 one-line-gap path. A plan built on an unproven gap is incomplete
and is REJECTED at handover.

**Read the values before judging the answer (§8b).** Console table output
showing a nested object's bare keys is a display artifact, not empty output
— proving the invocation includes reading the actual values.

**A server-backed agent is probed, never assumed.** An agent whose
`capability.json` sets `requires_server: true` may be up or down at any
moment — a long-lived server can also outlive an editor restart. Send one
cheap probe request to the recorded bind address before the first
consultation: a `404` or `422` reply means the server is ALIVE and the route
exists, and only a refused connection means it is down. The exact start
command is in that agent's own README, never in this law. Start it once per
session, and stop it when the work is finished rather than leaving a stray
process bound to a port.

## 16. Deferred agents — never installed, never a gate
A candidate that speaks the same pack but cannot run on this machine is
recorded as **deferred, not rejected**, in `ai/system_one/REGISTRY.md` §5
together with the measured blocker. A deferred agent is never reported as
installed, never given a column, and never gates a plan. The law itself
names no candidate — the registry holds the candidate list and the reason.

## 17. How to run any agent
Each agent folder under `ai/system_one/` is self-describing. Its `README.md`
carries the exact dot-source and call command; its `capability.json` carries
the helper name, the answer fields, the confidence field, and whether it
needs a server. Read those two files instead of assuming a path or a
function name.

The universal shape, identical for every agent:

```powershell
# 1. read the registry for the roster, then that agent's README for its command
# 2. dot-source its wrapper, then call the helper named in its capability.json
. ./ai/system_one/<folder>/<wrapper>.ps1
$result = <helper> -State "<plan state>"
# 3. read the answers as data, never as console table output (§8b)
$result | ConvertTo-Json -Depth 6
```

All agents take the SAME state string — §2 requires one identical framing to
every agent, never a per-agent reword. Every helper returns one object
holding `answers`; read the three answer fields per §8c.

## See also
- `ai/system_one/REGISTRY.md` — the DATA: installed agents, folders, helpers, answer fields, confidence fields, measured ranges, latency, servers, deferred candidates
- `ai/system_one/<folder>/capability.json` — machine-readable facts for one agent
- `ai/system_one/<folder>/README.md` — that agent's exact run command
- `ai/system_one/<folder>/*_questions.json` — that agent's standard question pack
- `_agents/rules/agents.md` — universal operating rules (opencode.jsonc sync, numbering)
- `_agents/setup.md` — dependency registry, section 8
