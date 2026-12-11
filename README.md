# kevin.maki-watch

Omarchy / Quickshell bar widget for configuring and launching `maki` agent projects in `tmux`.

## Usage

1. Click the bar icon, then click **`+`** to add a project (or **Edit** on an existing project).
2. Configure:
   - **项目名称** (optional; defaults to the project directory's basename)
   - **项目目录**: click **选择目录** to pick an existing folder with the native directory picker (Zenity), or type a path.
   - **指向的 repo**: git remote URL used to clone/prepare the directory. Optional when adding an existing project.
   - **云效 MCP token**: auto-loaded from env (`YUNXIAO_MCP_TOKEN` / `ALIYUN_YUNXIAO_TOKEN` / `YUNXIAO_TOKEN`) or via **读环境变量**.
   - **Mimo TTS token**: auto-loaded from env (`MIMO_TTS_TOKEN` / `MIMO_TOKEN` / `MIMO_API_KEY`) or via **读环境变量**.
   - **云效项目 ID**: Yunxiao project ID.
3. Click a project row to launch:
   - Ensures the project directory exists and clones the repo (if not already a git repo).
   - Generates an initial prompt containing all 5 fields above.
   - Creates/selects a tmux window in session `maki`, exports the tokens, and starts `maki --yolo <prompt>`.
   - Focuses/opens the terminal attached to session `maki`.

## Config file

Projects are stored in `~/.config/omarchy/maki-watch.json` (mode `0600`):

```json
{
  "projects": [
    {
      "name": "my-project",
      "cwd": "/home/kevin/projects/my-project",
      "repo": "git@github.com:org/my-project.git",
      "yunxiaoMcpToken": "...",
      "mimoTtsToken": "...",
      "yunxiaoProjectId": "123456",
      "window": "my-project"
    }
  ]
}
```

If the config file has no projects, the widget falls back to windows in the running tmux `maki` session (when present).

## Files

- `manifest.json` — plugin manifest
- `BarWidget.qml` — bar widget, project list, and configuration form
- `config.py` — JSON config CRUD + environment variable lookup
- `status.sh` — running/session status collector
- `launch.sh` — repo preparation, prompt generation, and tmux/maki launcher
