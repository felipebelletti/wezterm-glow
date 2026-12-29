# wezterm-glow

Automated macOS Apple Silicon builds of official upstream [`wezterm/wezterm`](https://github.com/wezterm/wezterm) with native Rust enhancements (`patches/pane-glow.patch`) and a custom golden-glow app icon (`assets/`):

1. **Native WebGPU split-pane border glow (`pane_glow.rs`)** — draws a crisp border + multi-layer soft inward halo around unfocused split panes with attention markers (`~/.local/state/wezterm-attention/<pane_id>`), live-configurable via `~/.config/wezterm/pane-glow.json` (reloads every 0.5s, no rebuild needed).
2. **Native Rust session save & restore (`session.rs`)** — replaces Lua `resurrect.wezterm` with direct serialization of WezTerm's internal binary split tree (`codec_pane_tree` / `sync_with_pane_tree`), 60s atomic autosave + save-on-quit/close (`~/.local/state/wezterm-glow/session.json`, mode `0600`), empty-session protection, ANSI scrollback restore for plain shells, and model/effort-preserving auto-resume for AI CLI agents (`claude`, `agy`, `codex`, `opencode`, `pi`) with subagent session filtering.
3. **Mouse tab drag-and-drop reordering & Chrome-style Tab Groups (`tab_groups.rs`, `tabbar.rs`, `render/tab_bar.rs`)** — drag tabs left/right with the mouse (respecting pinned tabs), organize tabs into named colored Chrome-style groups with pills + continuous underlines, click pills to collapse/expand, drag group pills to move entire groups atomically, drag tabs into/out of groups, right-click tabs/chips (or `Ctrl+Shift+G`) for group actions, with automatic persistence in `session.json`.
4. **Split-layout resize freeze fix (`mux/src/tab.rs`)** — prevents infinite resize loops in `adjust_x_size` / `adjust_y_size` on deeply nested splits during window resize or DPI transitions.
5. **Golden-glow WezTerm icon (`assets/wezterm-glow.icns` & `assets/wezterm-glow.png`)** — official WezTerm icon framed with a subtle golden glow, bundled into both `terminal.icns` and compiled-in `ICON_DATA`.

## How CI & updates work

- **GitHub Actions (`.github/workflows/build.yml`)** checks upstream `wezterm/wezterm` `main` weekly (Sundays 07:00 UTC) and on patch/asset updates.
- When upstream moves or the patch/assets change, it builds a release `WezTerm.app` on `macos-15` (arm64), runs unit tests for `mux`, `session`, and `tab_groups`, bundles `WezTermGlow-macos-arm64.zip` + `.sha256` + `manifest.json`, and publishes a GitHub Release.
- **Local auto-updater (`scripts/update-wezterm-glow.sh`)** downloads the latest release, verifies SHA-256, re-signs locally, atomically swaps the app bundle without killing a running session, and refreshes macOS LaunchServices icon cache.
