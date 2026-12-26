# kevin.maki-watch

Omarchy / Quickshell bar widget for monitoring and interacting with **HC-Agents** managed `maki` agents (ACP / CLI) and local `tmux` projects.

## HC-Agents Integration

When `hc-agents-worker` is running on the host (`~/.hc-agents/state/tray-status.json`), the widget automatically merges managed projects alongside any local manual entries in `~/.config/omarchy/maki-watch.json`:

- **Bar icon & tooltip**: reflects live status (`online`, `running`, `permission_pending`, `stalled`, `manual takeover`).
- **Portal shortcut**: click **Portal** in the panel header to open HC-Agents Web UI.
- **Per-project actions**:
  - **围观** (or click card): opens a non-intrusive `tmux` live log window (`tail -F ~/.hc-agents/logs/live-<agent_key>.log`).
  - **接管 / 交还**: sets/clears a local mutex lock so background polling pauses while you run interactive `maki --yolo -c` in `tmux`.
  - **批准 / 拒绝 / 取消**: sends ACP intervention actions directly through `tray_ctl.bb`.
  - **停用 / 启动**: starts or stops the `hc-agent-<key>` `systemd --user` service.

## Local Projects

Manual projects remain fully supported: click **`+`** to configure directory, git repo, Yunxiao MCP token, MiMo TTS token, and Yunxiao project ID; click a row to launch/resume `maki --yolo` inside `tmux`.

## Files

- `manifest.json` — plugin manifest
- `BarWidget.qml` — bar widget, HC-Agents status cards, and project editor
- `config.py` — JSON config CRUD preserving HC-Agents metadata fields
- `status.sh` — TSV (default) and `--json` status collector merging HC-Agents + local sessions
- `launch.sh` — delegates managed projects to `tray_ctl.bb watch`; launches/resumes local projects in `tmux`
