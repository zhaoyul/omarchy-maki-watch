#!/usr/bin/env bash
set -euo pipefail

# Default mode emits legacy TSV lines:
#   name \t window \t cwd \t running(0/1) \t session_title \t updated_ago
# `--json` emits merged HC-Agents + local maki-watch JSON for BarWidget.qml.

mode="${1:-tsv}"
plugin_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

python3 - "$mode" "$plugin_dir" <<'PY'
import json
import os
import subprocess
import sys
import time

mode = sys.argv[1]
plugin_dir = sys.argv[2]
home = os.path.expanduser("~")
hc_dir = os.environ.get("HC_HOME") or os.path.join(home, ".hc-agents")
tray_path = os.path.join(hc_dir, "state", "tray-status.json")
config_py = os.path.join(plugin_dir, "config.py")
now = int(time.time())


def clean_tsv(val):
    return str(val or "").replace("\t", " ").replace("\n", " ").strip()


def ago_from_ts(ts):
    if not ts:
        return "--"
    try:
        if isinstance(ts, str):
            ts_int = int(time.mktime(time.strptime(ts[:19], "%Y-%m-%d %H:%M:%S")))
        else:
            ts_int = int(ts)
        age = max(0, now - ts_int)
    except Exception:
        return "--"
    if age < 60:
        return f"{age}s ago"
    if age < 3600:
        return f"{age // 60}m ago"
    if age < 86400:
        return f"{age // 3600}h ago"
    return f"{age // 86400}d ago"


def run_json(cmd, fallback):
    try:
        out = subprocess.check_output(cmd, stderr=subprocess.DEVNULL, text=True, timeout=4)
        return json.loads(out)
    except Exception:
        return fallback


def load_tray():
    if not os.path.exists(tray_path):
        return {}
    try:
        with open(tray_path, encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return {}


def load_config_projects():
    data = run_json(["python3", config_py, "list"], {"projects": []})
    return data.get("projects", []) if isinstance(data, dict) else []


def load_maki_sessions():
    items = run_json(["maki", "session", "list", "--global", "--json"], [])
    by_cwd = {}
    for it in items if isinstance(items, list) else []:
        cwd = str(it.get("cwd") or "").strip()
        if not cwd:
            continue
        prev = by_cwd.get(cwd)
        if prev is None or int(it.get("updated_at") or 0) > int(prev.get("updated_at") or 0):
            by_cwd[cwd] = it
    return by_cwd


def load_tmux_windows():
    wins = {}
    try:
        out = subprocess.check_output(
            ["tmux", "list-windows", "-t", "maki", "-F", "#{window_name}\t#{pane_current_command}\t#{pane_current_path}"],
            stderr=subprocess.DEVNULL, text=True, timeout=3,
        )
        for line in out.splitlines():
            parts = line.split("\t")
            if len(parts) >= 3:
                wins[parts[0]] = {"cmd": parts[1], "cwd": parts[2]}
    except Exception:
        pass
    return wins


def main():
    tray = load_tray()
    worker = tray.get("worker") or None
    hc_agents = tray.get("agents") if isinstance(tray.get("agents"), list) else []
    hc_by_key = {str(a.get("agent_key") or ""): a for a in hc_agents if a.get("agent_key")}
    hc_by_cwd = {str(a.get("work_dir") or ""): a for a in hc_agents if a.get("work_dir")}
    cfg_projects = load_config_projects()
    sessions_by_cwd = load_maki_sessions()
    tmux_wins = load_tmux_windows()

    projects = []
    seen_keys = set()
    for idx, p in enumerate(cfg_projects):
        cwd = str(p.get("cwd") or "").strip()
        if not cwd:
            continue
        agent_key = str(p.get("agentKey") or "").strip()
        hc = hc_by_key.get(agent_key) or hc_by_cwd.get(cwd) or {}
        if hc.get("agent_key"):
            seen_keys.add(hc["agent_key"])
        sess = sessions_by_cwd.get(cwd) or {}
        win = str(p.get("window") or hc.get("window") or os.path.basename(cwd.rstrip("/")) or "maki")
        win_info = tmux_wins.get(win) or {}
        managed = bool(hc) or p.get("managedBy") == "hc-agents"
        service_active = bool(hc.get("service_active")) if hc else False
        manual_locked = bool(hc.get("manual_locked")) if hc else False
        run_state = str(hc.get("run_state") or ("running" if win_info.get("cmd") == "maki" else "stopped"))
        running = service_active or win_info.get("cmd") == "maki"
        title = hc.get("last_activity") or sess.get("title") or p.get("repo") or "(idle)"
        updated = ago_from_ts(hc.get("updated_at") or sess.get("updated_at"))
        projects.append({
            "name": str(hc.get("name") or p.get("name") or os.path.basename(cwd)),
            "window": win,
            "cwd": cwd,
            "running": running,
            "title": str(title).replace("\n", " ").strip()[:120],
            "updatedAgo": updated,
            "repo": str(p.get("repo") or ""),
            "yunxiaoMcpToken": str(p.get("yunxiaoMcpToken") or ""),
            "mimoTtsToken": str(p.get("mimoTtsToken") or ""),
            "yunxiaoProjectId": str(p.get("yunxiaoProjectId") or ""),
            "configIndex": idx,
            "managedBy": "hc-agents" if managed else "local",
            "agentKey": str(hc.get("agent_key") or agent_key),
            "cliType": str(hc.get("cli_type") or p.get("cliType") or "maki"),
            "protocolMode": str(hc.get("protocol_mode") or p.get("protocolMode") or "cli"),
            "serviceActive": service_active,
            "manualLocked": manual_locked,
            "runState": run_state,
            "activeRunId": hc.get("active_run_id"),
            "issueSerial": str(hc.get("issue_serial") or ""),
            "issueTitle": str(hc.get("issue_title") or ""),
            "pendingTool": str(hc.get("pending_tool") or ""),
            "modelName": str(hc.get("model_name") or ""),
        })

    for a in hc_agents:
        ak = str(a.get("agent_key") or "")
        if not ak or ak in seen_keys:
            continue
        projects.append({
            "name": str(a.get("name") or ak),
            "window": str(a.get("window") or ak),
            "cwd": str(a.get("work_dir") or ""),
            "running": bool(a.get("service_active")),
            "title": str(a.get("last_activity") or "(idle)"),
            "updatedAgo": ago_from_ts(a.get("updated_at")),
            "repo": "",
            "yunxiaoMcpToken": "",
            "mimoTtsToken": "",
            "yunxiaoProjectId": "",
            "configIndex": -1,
            "managedBy": "hc-agents",
            "agentKey": ak,
            "cliType": str(a.get("cli_type") or "maki"),
            "protocolMode": str(a.get("protocol_mode") or "acp"),
            "serviceActive": bool(a.get("service_active")),
            "manualLocked": bool(a.get("manual_locked")),
            "runState": str(a.get("run_state") or "idle"),
            "activeRunId": a.get("active_run_id"),
            "issueSerial": str(a.get("issue_serial") or ""),
            "issueTitle": str(a.get("issue_title") or ""),
            "pendingTool": str(a.get("pending_tool") or ""),
            "modelName": str(a.get("model_name") or ""),
        })

    if not projects and tmux_wins:
        for win, info in tmux_wins.items():
            cwd = info["cwd"]
            sess = sessions_by_cwd.get(cwd) or {}
            projects.append({
                "name": os.path.basename(cwd.rstrip("/")) or win,
                "window": win,
                "cwd": cwd,
                "running": info["cmd"] == "maki",
                "title": str(sess.get("title") or "(tmux window)"),
                "updatedAgo": ago_from_ts(sess.get("updated_at")),
                "configIndex": -1,
                "managedBy": "local",
                "runState": "running" if info["cmd"] == "maki" else "stopped",
            })

    if mode == "--json":
        counts = tray.get("counts") or {
            "total": len(projects),
            "active": sum(1 for p in projects if p.get("running")),
            "running": sum(1 for p in projects if p.get("runState") == "running"),
            "permission_pending": sum(1 for p in projects if p.get("runState") == "permission_pending"),
            "manual_locked": sum(1 for p in projects if p.get("manualLocked")),
            "stalled": sum(1 for p in projects if p.get("runState") == "stalled"),
        }
        print(json.dumps({"worker": worker, "counts": counts, "projects": projects}, ensure_ascii=False))
        return

    for p in projects:
        print("\t".join([
            clean_tsv(p.get("name")),
            clean_tsv(p.get("window")),
            clean_tsv(p.get("cwd")),
            "1" if p.get("running") else "0",
            clean_tsv(p.get("title")),
            clean_tsv(p.get("updatedAgo")),
        ]))


main()
PY
