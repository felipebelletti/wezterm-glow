# wezterm-glow

Automated macOS Apple Silicon builds of official upstream [`wezterm/wezterm`](https://github.com/wezterm/wezterm) with two native Rust enhancements (`patches/pane-glow.patch`):

1. **Native WebGPU split-pane border glow (`pane_glow.rs`)** — draws a crisp border + multi-layer soft inward halo around unfocused split panes with attention markers (`~/.local/state/wezterm-attention/<pane_id>`), live-configurable via `~/.config/wezterm/pane-glow.json` (reloads every 0.5s, no rebuild needed).
2. **Native Rust session save & restore (`session.rs`)** — replaces Lua `resurrect.wezterm` with direct serialization of WezTerm's internal binary split tree (`codec_pane_tree` / `sync_with_pane_tree`), 60s atomic autosave + save-on-quit/close (`~/.local/state/wezterm-glow/session.json`, mode `0600`), empty-session protection, ANSI scrollback restore for plain shells, and staggered auto-resume for running AI CLI agents (`claude`, `agy`, `codex`, `opencode`).

## How CI & updates work

- **GitHub Actions (`.github/workflows/build.yml`)** checks upstream `wezterm/wezterm` `main` weekly (Sundays 07:00 UTC) and on patch updates.
- When upstream moves or the patch changes, it builds a release `WezTerm.app` on `macos-15` (arm64), bundles `WezTermGlow-macos-arm64.zip` + `.sha256` + `manifest.json`, and publishes a GitHub Release.
- **Local auto-updater (`scripts/update-wezterm-glow.sh`)** downloads the latest release, verifies SHA-256, re-signs locally, and atomically swaps the app bundle without killing a running session.
