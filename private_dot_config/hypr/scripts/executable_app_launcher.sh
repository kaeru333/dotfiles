#!/usr/bin/env bash
# GUI アプリケーション専用 Rofi ランチャー
#
# 目的:
#   rofi -show drun が拾ってしまう CLI / TUI (Terminal=true) および
#   SDK・内部デーモン用の .desktop エントリを自動で非表示マスクし，
#   純粋な GUI アプリケーションのみを表示する．
#
# 使い方:
#   app_launcher.sh          Rofi (drun) を起動
#   app_launcher.sh --list   フィルタ後に表示対象となる GUI アプリ一覧を確認
#   app_launcher.sh --sync   キャッシュマスクを強制再生成

set -euo pipefail

CACHE_ROOT="${XDG_CACHE_HOME:-$HOME/.cache}/rofi-gui-apps"
MASK_DIR="$CACHE_ROOT/applications"
STAMP_FILE="$CACHE_ROOT/.stamp"
SCRIPT_SELF="$(readlink -f "$0")"

# システム側スキャン対象ディレクトリ
SCAN_DIRS=(
    "/usr/share/applications"
    "/usr/local/share/applications"
    "/var/lib/flatpak/exports/share/applications"
    "$HOME/.nix-profile/share/applications"
)

# 再生成が必要か判定 (ソースディレクトリの mtime または本スクリプトが新しい場合)
needs_rebuild() {
    [[ ! -f "$STAMP_FILE" ]] && return 0
    [[ "$SCRIPT_SELF" -nt "$STAMP_FILE" ]] && return 0
    local d
    for d in "${SCAN_DIRS[@]}"; do
        if [[ -d "$d" && "$d" -nt "$STAMP_FILE" ]]; then
            return 0
        fi
    done
    return 1
}

# CLI (Terminal=true) および非ユーザー向け内部・SDK エントリの NoDisplay マスクを生成
rebuild_masks() {
    mkdir -p "$MASK_DIR"
    find "$MASK_DIR" -maxdepth 1 -type f -name '*.desktop' -delete

    python3 - "$MASK_DIR" "${SCAN_DIRS[@]}" <<'PY'
import configparser
import fnmatch
import glob
import os
import sys

mask_dir = sys.argv[1]
scan_dirs = sys.argv[2:]

# CLI 以外に除外したい非ユーザー向け内部ツール・SDK 開発補助・ツールキットデモ
BLOCKLIST_PATTERNS = [
    "rofi.desktop",
    "rofi-theme-selector.desktop",
    "foot-server.desktop",
    "footclient.desktop",
    "electron*.desktop",
    "jconsole-java-*.desktop",
    "qv4l2.desktop",
    "qvidcap.desktop",
    "qdbusviewer.desktop",
    "assistant.desktop",
    "designer.desktop",
    "linguist.desktop",
    "lstopo.desktop",
    "xgps.desktop",
    "xgpsspeed.desktop",
    "yad-icon-browser.desktop",
    "yad-settings.desktop",
    "xfce4-about.desktop",
    "ControlPanel.desktop",
    "PathFinder.desktop",
    "adie.desktop",
    "calculator.desktop",
]

def is_blocked(filename: str) -> bool:
    return any(fnmatch.fnmatch(filename, pat) for pat in BLOCKLIST_PATTERNS)

masked: set[str] = set()
for d in scan_dirs:
    if not os.path.isdir(d):
        continue
    for path in glob.glob(os.path.join(d, "*.desktop")):
        base = os.path.basename(path)
        if base in masked:
            continue
        if is_blocked(base):
            masked.add(base)
            continue
        cp = configparser.ConfigParser(interpolation=None, strict=False)
        try:
            cp.read(path, encoding="utf-8")
        except Exception:
            continue
        if "Desktop Entry" not in cp:
            continue
        sec = cp["Desktop Entry"]
        if sec.get("NoDisplay", "").lower() == "true" or sec.get("Hidden", "").lower() == "true":
            continue
        is_terminal = sec.get("Terminal", "false").lower() == "true"
        cats = {c.strip() for c in sec.get("Categories", "").split(";") if c.strip()}
        if is_terminal or "ConsoleOnly" in cats:
            masked.add(base)

for base in sorted(masked):
    out_path = os.path.join(mask_dir, base)
    with open(out_path, "w", encoding="utf-8") as fh:
        fh.write("[Desktop Entry]\nType=Application\nName=Hidden\nNoDisplay=true\n")
PY

    touch "$STAMP_FILE"
}

if [[ "${1:-}" == "--sync" ]] || needs_rebuild; then
    rebuild_masks
fi

if [[ "${1:-}" == "--sync" ]]; then
    echo "synced $(find "$MASK_DIR" -maxdepth 1 -name '*.desktop' | wc -l) masks"
    exit 0
fi

if [[ "${1:-}" == "--list" ]]; then
    python3 - "$MASK_DIR" "$HOME/.local/share/applications" "${SCAN_DIRS[@]}" <<'PY'
import configparser
import glob
import os
import sys

mask_dir = sys.argv[1]
user_dir = sys.argv[2]
sys_dirs = sys.argv[3:]

# XDG 優先順: ~/.local/share/applications -> mask_dir -> sys_dirs
search_dirs = [user_dir, mask_dir, *sys_dirs]
seen: set[str] = set()
visible: list[tuple[str, str, str]] = []
term_count = 0

for d in search_dirs:
    if not os.path.isdir(d):
        continue
    for path in sorted(glob.glob(os.path.join(d, "*.desktop"))):
        base = os.path.basename(path)
        if base in seen:
            continue
        seen.add(base)
        cp = configparser.ConfigParser(interpolation=None, strict=False)
        try:
            cp.read(path, encoding="utf-8")
        except Exception:
            continue
        if "Desktop Entry" not in cp:
            continue
        sec = cp["Desktop Entry"]
        if sec.get("NoDisplay", "").lower() == "true" or sec.get("Hidden", "").lower() == "true":
            continue
        if sec.get("Type", "Application") != "Application":
            continue
        name = sec.get("Name", base)
        is_term = sec.get("Terminal", "false").lower() == "true"
        if is_term:
            term_count += 1
        visible.append((name, base, "Terminal" if is_term else "GUI"))

visible.sort(key=lambda x: x[0].lower())
print(f"Visible apps: {len(visible)} (Terminal=true: {term_count})")
for name, base, kind in visible:
    print(f"  [{kind}] {name} ({base})")
PY
    exit 0
fi

# 子プロセス (起動された GUI アプリ) へは元の XDG_DATA_DIRS を引き渡す
ORIG_XDG_DATA_DIRS="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
export XDG_DATA_DIRS="$CACHE_ROOT:${ORIG_XDG_DATA_DIRS}"

exec rofi -show drun -run-command "env XDG_DATA_DIRS='${ORIG_XDG_DATA_DIRS}' {cmd}"
