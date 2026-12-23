# Godot MCP Full control

This configuration-only DSH bundle connects DeepSeek Harness to
[Godot MCP Full](https://github.com/tugcantopaloglu/godot-mcp) version 3.5.0.
The server is installed outside the project at
`C:\Users\danie\AppData\Local\Programs\GodotMCPFull` and launched with Node.js.

## Configuration

- `GODOT_PATH` points to Godot 4.8 stable on the Desktop.
- `GODOT_MCP_ALLOWED_DIRS` limits project operations to this workspace.
- MCP tools load on demand. Call `mcp__godot_mcp_full__load_tools` first.

## Testing flow

Prefer `validate_script`, `get_project_diagnostics`, and a headless
`run_project` run for errors and logic. Use `capture_movie` for deterministic
frames, or a windowed `run_project` followed by `game_screenshot` and
`stop_project` when a visual question cannot be answered headlessly. The server
manages its interaction bridge per run; no permanent autoload is required.
