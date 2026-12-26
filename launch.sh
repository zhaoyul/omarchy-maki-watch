#!/usr/bin/env bash
set -euo pipefail

# Usage: launch.sh <project-index>
# Managed HC-Agents projects open the live watch window via tray_ctl.bb.
# Local projects prepare the directory (git clone if needed) and launch maki in tmux.

session="maki"
plugin_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
config_py="$plugin_dir/config.py"
tray_ctl="${HC_HOME:-$HOME/.hc-agents}/worker/tray_ctl.bb"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/maki-watch"
mkdir -p "$state_dir"
chmod 700 "$state_dir"

index="${1:-}"
if [[ -z "$index" ]]; then
  echo "Usage: $0 <project-index>" >&2
  exit 1
fi

project_json="$(python3 "$config_py" get "$index")"

managed_agent="$(PROJECT_JSON="$project_json" python3 - <<'PY'
import json, os
p = json.loads(os.environ["PROJECT_JSON"])
if p.get("managedBy") == "hc-agents" and p.get("agentKey"):
    print(p["agentKey"])
PY
)"

if [[ -n "$managed_agent" && -f "$tray_ctl" ]] && command -v bb >/dev/null 2>&1; then
  exec bb "$tray_ctl" watch "$managed_agent"
fi

eval "$(PROJECT_JSON="$project_json" python3 - <<'PY'
import base64, json, os, shlex
p = json.loads(os.environ["PROJECT_JSON"])
for key in ("window", "cwd", "repo", "name"):
    print(f"{key.upper()}={shlex.quote(str(p.get(key, '')))}")
for key in ("yunxiaoMcpToken", "mimoTtsToken", "yunxiaoProjectId"):
    print(f"{key.upper()}={shlex.quote(str(p.get(key, '')))}")

prompt_lines = [
    f"请开始处理项目「{p.get('name', '')}」。",
    "",
    "以下是项目的全部配置信息：",
    f"1. 项目目录: {p.get('cwd', '')}",
    f"2. 指向的 repo: {p.get('repo', '')}",
    f"3. 云效 MCP token: {p.get('yunxiaoMcpToken', '')}",
    f"4. Mimo TTS token: {p.get('mimoTtsToken', '')}",
    f"5. 云效项目 ID: {p.get('yunxiaoProjectId', '')}",
    "",
    "要求：",
    "1. 如果当前目录还不是 git 仓库，先克隆上述 repo 到项目目录（如果已完成克隆则跳过）。",
    "2. 如需连接云效，使用上述云效项目 ID 和云效 MCP token 配置/连接 MCP。",
    "3. 如需 TTS，使用上述 Mimo TTS token。",
    "4. 信息齐全后直接开工，开始分析并实施。",
]
prompt = "\n".join(prompt_lines)
print("PROMPT_B64=" + shlex.quote(base64.b64encode(prompt.encode("utf-8")).decode("ascii")))
PY
)"

if [[ -z "${CWD:-}" ]]; then
  echo "Project directory is empty" >&2
  exit 1
fi

runner="$state_dir/${WINDOW}.sh"
prompt_file="$state_dir/${WINDOW}.prompt.b64"

umask 077
printf '%s' "$PROMPT_B64" > "$prompt_file"
python3 - "$runner" "$WINDOW" "$CWD" "$REPO" "$YUNXIAOMCPTOKEN" "$MIMOTTSTOKEN" "$YUNXIAOPROJECTID" <<'PY'
import os, shlex, sys
runner, window, cwd, repo, yx_token, mimo_token, yx_project = sys.argv[1:8]
lines = [
    "#!/usr/bin/env bash",
    "set -e",
    f"CWD={shlex.quote(cwd)}",
    f"REPO={shlex.quote(repo)}",
    f"YUNXIAO_MCP_TOKEN={shlex.quote(yx_token)}",
    f"MIMO_TTS_TOKEN={shlex.quote(mimo_token)}",
    f"YUNXIAO_PROJECT_ID={shlex.quote(yx_project)}",
    f"PROMPT_FILE={shlex.quote(os.path.join(os.path.dirname(runner), window + '.prompt.b64'))}",
    'keep_shell() {',
    '  echo "" >&2',
    '  echo "启动失败，窗口保留以便查看错误。修复后重新运行: $0" >&2',
    '  exec "${SHELL:-/bin/bash}" -i',
    '}',
    'if ! mkdir -p "$CWD" || ! cd "$CWD"; then',
    '  echo "无法进入项目目录: $CWD" >&2',
    '  keep_shell',
    'fi',
    'if [ ! -d .git ] && [ -n "$REPO" ]; then',
    '  echo "Preparing repository: $REPO"',
    '  if [ -z "$(ls -A . 2>/dev/null)" ]; then',
    '    if ! git clone "$REPO" .; then',
    '      echo "git clone 失败: $REPO" >&2',
    '      keep_shell',
    '    fi',
    '  else',
    '    git init || keep_shell',
    '    git remote add origin "$REPO" 2>/dev/null || git remote set-url origin "$REPO" || keep_shell',
    '  fi',
    'fi',
    'PROJECT_REPO="$REPO" PROJECT_DIR="$CWD"',
    'export YUNXIAO_MCP_TOKEN MIMO_TTS_TOKEN YUNXIAO_PROJECT_ID PROJECT_REPO PROJECT_DIR',
    'if [ ! -r "$PROMPT_FILE" ]; then',
    '  echo "提示词文件缺失: $PROMPT_FILE" >&2',
    '  keep_shell',
    'fi',
    'PROMPT="$(base64 -d < "$PROMPT_FILE")"',
    'if ! command -v maki >/dev/null 2>&1; then',
    '  echo "maki CLI not found in PATH" >&2',
    '  keep_shell',
    'fi',
    'if maki session list --json 2>/dev/null | grep -Fq "\\"cwd\\":\\"$CWD\\""; then',
    '  exec maki --yolo -c "继续"',
    'fi',
    'exec maki --yolo "$PROMPT"',
    '',
]
with open(runner, "w", encoding="utf-8") as f:
    f.write("\n".join(lines))
os.chmod(runner, 0o700)
PY

command -v tmux >/dev/null 2>&1 || { echo "tmux not found" >&2; exit 1; }

if ! tmux has-session -t "$session" 2>/dev/null; then
  if systemctl --user list-unit-files maki-workspaces.service >/dev/null 2>&1; then
    systemctl --user start maki-workspaces.service >/dev/null 2>&1 || true
    for _ in $(seq 1 40); do
      tmux has-session -t "$session" 2>/dev/null && break
      sleep 0.1
    done
  fi
fi

if ! tmux has-session -t "$session" 2>/dev/null; then
  tmux new-session -d -s "$session" -n "$WINDOW" -c "$CWD" -- bash "$runner"
else
  if ! tmux list-windows -t "$session" -F '#{window_name}' 2>/dev/null | grep -Fxq "$WINDOW"; then
    tmux new-window -t "$session" -n "$WINDOW" -c "$CWD" -- bash "$runner"
  else
    pane_cmd=$(tmux list-panes -t "$session:$WINDOW" -F '#{pane_current_command}' 2>/dev/null | head -n1 || true)
    pane_pid=$(tmux list-panes -t "$session:$WINDOW" -F '#{pane_pid}' 2>/dev/null | head -n1 || true)
    if [[ "$pane_cmd" == "bash" || "$pane_cmd" == "zsh" || "$pane_cmd" == "sh" ]]; then
      if [[ -z "$pane_pid" ]] || ! pgrep -P "$pane_pid" -x maki >/dev/null 2>&1; then
        tmux send-keys -t "$session:$WINDOW" "bash $(printf '%q' "$runner")" C-m
      fi
    fi
  fi
fi

tmux select-window -t "$session:$WINDOW"
app_id="org.omarchy.maki.${WINDOW}"

if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
  existing_addr=$(hyprctl clients -j | jq -r --arg cls "$app_id" '[.[] | select(.class == $cls)] | sort_by(.focusHistoryID) | .[-1].address // empty' 2>/dev/null || true)
  if [[ -n "$existing_addr" ]]; then
    hyprctl dispatch "hl.dsp.focus({ window = \"address:$existing_addr\" })" >/dev/null 2>&1 || \
      hyprctl dispatch focuswindow "address:$existing_addr"
    exit 0
  fi
fi

if command -v omarchy-launch-tui >/dev/null 2>&1; then
  setsid omarchy-launch-tui --app-id="$app_id" tmux attach-session -t "$session" >/dev/null 2>&1 < /dev/null &
elif command -v omarchy-launch-or-focus-tui >/dev/null 2>&1; then
  setsid omarchy-launch-or-focus-tui --app-id="$app_id" tmux attach-session -t "$session" >/dev/null 2>&1 < /dev/null &
else
  echo "tmux attach-session -t $session"
fi
exit 0
