#!/usr/bin/env python3
"""Manage ~/.config/omarchy/maki-watch.json project entries."""

import base64
import json
import os
import re
import sys

CONFIG = os.path.expanduser(
    os.environ.get("MAKI_WATCH_CONFIG", "~/.config/omarchy/maki-watch.json")
)

YUNXIAO_ENV_KEYS = (
    "YUNXIAO_MCP_TOKEN",
    "ALIYUN_YUNXIAO_TOKEN",
    "YUNXIAO_TOKEN",
)
MIMO_ENV_KEYS = (
    "MIMO_TTS_TOKEN",
    "MIMO_TOKEN",
    "MIMO_API_KEY",
)
MANAGED_FIELDS = ("managedBy", "agentKey", "cliType", "protocolMode")


def _first_env(keys):
    for key in keys:
        value = os.environ.get(key, "").strip()
        if value:
            return value
    return ""


def slugify(value):
    slug = re.sub(r"[^A-Za-z0-9_.-]+", "-", value).strip("-")
    return slug or "project"


def normalize_project(raw):
    if not isinstance(raw, dict):
        raw = {}
    cwd = str(raw.get("cwd", "")).strip()
    expanded = os.path.expanduser(cwd) if cwd else ""
    default_name = os.path.basename(expanded.rstrip("/")) if expanded else ""
    name = str(raw.get("name", "")).strip() or default_name or "project"
    window = slugify(str(raw.get("window", "")).strip())
    if window == "project":
        window = slugify(default_name or name)
    project_id = str(raw.get("yunxiaoProjectId") or raw.get("yunxiaoProject") or "").strip()
    item = {
        "name": name,
        "cwd": expanded,
        "repo": str(raw.get("repo", "")).strip(),
        "yunxiaoMcpToken": str(raw.get("yunxiaoMcpToken", "")).strip(),
        "mimoTtsToken": str(raw.get("mimoTtsToken", "")).strip(),
        "yunxiaoProjectId": project_id,
        "window": window,
    }
    for key in MANAGED_FIELDS:
        val = str(raw.get(key, "")).strip()
        if val:
            item[key] = val
    return item


def load():
    if not os.path.exists(CONFIG):
        return {"projects": []}
    try:
        with open(CONFIG, encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        return {"projects": []}
    if isinstance(data, list):
        data = {"projects": data}
    if not isinstance(data, dict):
        data = {"projects": []}
    projects = data.get("projects")
    if not isinstance(projects, list):
        projects = []
    data["projects"] = [normalize_project(p) for p in projects if isinstance(p, dict)]
    return data


def save(data):
    os.makedirs(os.path.dirname(CONFIG), exist_ok=True)
    tmp = CONFIG + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
    os.chmod(tmp, 0o600)
    os.replace(tmp, CONFIG)


def _payload(arg):
    if arg.startswith("@b64:"):
        return json.loads(base64.b64decode(arg[5:]).decode("utf-8"))
    return json.loads(arg)


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "list"
    if cmd == "path":
        print(CONFIG)
        return
    if cmd == "env":
        print(json.dumps({
            "yunxiaoMcpToken": _first_env(YUNXIAO_ENV_KEYS),
            "mimoTtsToken": _first_env(MIMO_ENV_KEYS),
        }, ensure_ascii=False))
        return

    data = load()
    if cmd == "list":
        print(json.dumps(data, ensure_ascii=False))
        return
    if cmd == "get":
        idx = int(sys.argv[2])
        if idx < 0 or idx >= len(data["projects"]):
            print("bad index", file=sys.stderr)
            sys.exit(1)
        print(json.dumps(data["projects"][idx], ensure_ascii=False))
        return
    if cmd == "add":
        payload = normalize_project(_payload(sys.argv[2]))
        data["projects"].append(payload)
        save(data)
        print("ok")
        return
    if cmd == "update":
        idx = int(sys.argv[2])
        payload = normalize_project(_payload(sys.argv[3]))
        if idx < 0 or idx >= len(data["projects"]):
            print("bad index", file=sys.stderr)
            sys.exit(1)
        prev = data["projects"][idx]
        for key in MANAGED_FIELDS:
            if key in prev and key not in payload:
                payload[key] = prev[key]
        data["projects"][idx] = payload
        save(data)
        print("ok")
        return
    if cmd == "delete":
        idx = int(sys.argv[2])
        if 0 <= idx < len(data["projects"]):
            del data["projects"][idx]
            save(data)
        print("ok")
        return
    print(f"unknown cmd: {cmd}", file=sys.stderr)
    sys.exit(1)


if __name__ == "__main__":
    main()
