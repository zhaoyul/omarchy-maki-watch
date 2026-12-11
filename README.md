# kevin.maki-watch

Omarchy / Quickshell bar widget that shows configured `maki` agent projects and opens their `tmux` window on click.

## What it shows

For each configured project (from `status.sh`):
- running/stopped indicator (looks for a `maki` process in the project's cwd / tmux pane)
- project name
- tooltip with latest `maki` session title and update time (`maki session list --global --json`)

## Click action

Clicking a project chip:
- selects the project's window in tmux session `maki`
- focuses/opens a terminal attached to that tmux session (`omarchy-launch-or-focus-tui`)

## Install

```sh
omarchy plugin add https://github.com/zhaoyul/omarchy-maki-watch.git --enable
omarchy bar put kevin.maki-watch --section right
```

`status.sh` ships with placeholder projects; edit its `projects` array before or
after installing.

## Update

```sh
omarchy plugin update kevin.maki-watch
```

## Files

- `manifest.json` — plugin manifest
- `BarWidget.qml` — bar widget
- `status.sh` — project status collector (edit the `projects` array to configure)
