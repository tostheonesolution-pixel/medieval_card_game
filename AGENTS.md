# Agent instructions

## Authoritative project rules — read first

Before any planning, coding, testing, or Git work, read every file in `_agents/rules/` in full and follow them:

- `_agents/rules/agents.md` — universal operating rules.
- `_agents/rules/system_one_agent.md` — system-one-agent consultation rules.
- `_agents/rules/workers_build.md` — parallel-builder rules.
- `_agents/rules/how_to_advisor_sub_agent.md` — advisor reference.

Where the older terrain/testing notes below conflict with `_agents/rules/` or the user's standing Git order, `_agents/rules/` and the standing Git order govern.

## Standing Git order

- Always commit and push completed work to `daniel_ibrahim` at `https://github.com/tostheonesolution-pixel/medieval_card_game.git` using an explicit refspec: `git push origin HEAD:daniel_ibrahim`.
- Verify the current branch and destination before every commit and push.
- NEVER commit to, push to, merge into, delete, or otherwise modify `main` or `HAK`.
- Never create or push to another branch. Never use `git push --all`, `git push --mirror`, force-push, or reset away existing work.

## Older terrain and testing notes

This workspace contains a Godot 4.8 game project. Its `project.godot` and `agents/rules/` folder live together; locate `project.godot` first if the project root is not obvious.

## Required reading

Before planning, testing, or changing anything, read every file in the project's `agents/rules/` folder:

- `general.txt` — game vision, map, camera, gameplay, save rules, and the mandatory testing policy.
- `game detail.txt` — population and citizen simulation details.
- `class.txt` — language, class, state, data, size, and comment rules.
- `functions.txt` — function-specific rules.
- `files.txt` — file and folder rules.
- `scenes.txt` — scene rules.

The rule files are living documents. Add new rules to the most specific file and keep cross-references accurate.

## Mandatory testing policy

Always use headless testing when fixing issues or adding new features. Use screenshots ONLY when headless testing is not enough to answer the question.

Prefer the installed Godot MCP tools: `validate_script`, `get_project_diagnostics`, and a headless `run_project` run first. When a visual result genuinely cannot be checked headlessly, use `game_screenshot` on a windowed run or `capture_movie` for a fixed-rate frame sequence, then stop the run with `stop_project`.

Run the terrain foundation regression from the project root with the installed Godot 4.8 executable:

```powershell
$out = Join-Path $env:TEMP 'terrain-foundation-test.out.txt'
$err = Join-Path $env:TEMP 'terrain-foundation-test.err.txt'
$test = Start-Process -FilePath 'C:\Users\danie\Desktop\Godot_v4.8-stable_win64.exe' -ArgumentList @('--headless', '--path', '.', '--script', 'tests/headless/terrain_foundation_test.gd') -Wait -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
Get-Content $out
if ((Get-Item $err).Length -gt 0) { Get-Content $err }
exit $test.ExitCode
```

It checks world generation, every biome state, river coverage, strictly 2D composition, keyboard WASD panning, wheel zoom limits and middle-mouse dragging.

For the seamless-ocean and bounded smooth-zoom contract, run the same command with `tests/headless/world_zoom_test.gd`. It verifies transparent deep-water blending, opaque ocean coverage, viewport-aware minimum zoom, monotonic smooth zoom in both directions, and that extreme pans at maximum zoom-out never reveal space outside the navigable world.

## Project tooling

- Godot MCP Full is DSH bundle `@local/godot-mcp-full` (linked source: `.dsh/bundles/godot-mcp-full`; do not delete it). It is installed outside the project and handles independent headless and capture runs.
- HiGodot is registered for DSH in `~/.dsh/cordis.patch.yml` by its own DeepSeek Harness client configuration (`mcp-godot-ai`, on-demand tools). Its editor add-on is in `addons/godot_ai/` and needs a visible Godot editor session; the plugin disables itself in headless editor mode.
- Review and ask the user before changing game rules or game files beyond work they explicitly requested.
