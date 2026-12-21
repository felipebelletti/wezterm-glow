# wezterm-glow

Automated macOS Apple Silicon builds of official upstream [`wezterm/wezterm`](https://github.com/wezterm/wezterm) with a minimal native WebGPU split-pane border glow patch (`patches/pane-glow.patch`).

## How it works

- **GitHub Actions (`.github/workflows/build.yml`)** checks upstream `wezterm/wezterm` `main` weekly (Sundays 07:00 UTC) and on patch updates.
- When upstream moves or the patch changes, it builds a release `WezTerm.app` on `macos-15` (arm64), bundles `WezTermGlow-macos-arm64.zip` + `.sha256` + `manifest.json`, and publishes a GitHub Release.
- **Live glow config** (`~/.config/wezterm/pane-glow.json`, reloaded automatically every 0.5s with no rebuild):
  ```json
  {
    "enabled": true,
    "pulse": true,
    "pulse_period_secs": 3.4,
    "pulse_min": 0.35,
    "border_px": 1.5,
    "glow_px": 9.0,
    "glow_steps": 6,
    "glow_alpha": 0.18,
    "show_when_window_unfocused": true,
    "colors": {
      "stop": "#d4a853",
      "notify": "#f38ba8",
      "review": "#f9e2af"
    }
  }
  ```
- **Local auto-updater (`scripts/update-wezterm-glow.sh`)** downloads the latest release, verifies SHA-256, ad-hoc signs locally, and atomically swaps the app bundle without killing a running WezTerm session.
