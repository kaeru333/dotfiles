#!/usr/bin/env bash
# hyprlock 下部用の Now Playing 表示スクリプト
# media_ctl.sh で Playing 最優先のプレイヤーを選び，再生中・一時停止中のみ出力する．

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

command -v playerctl >/dev/null 2>&1 || exit 0

player="$("$SCRIPT_DIR/media_ctl.sh" player 2>/dev/null || true)"
[[ -n "$player" ]] || exit 0

status="$(playerctl -p "$player" status 2>/dev/null || true)"
[[ "$status" == "Playing" || "$status" == "Paused" ]] || exit 0

title="$(playerctl -p "$player" metadata --format '{{title}}' 2>/dev/null || true)"
artist="$(playerctl -p "$player" metadata --format '{{artist}}' 2>/dev/null || true)"
[[ -n "$title" ]] || exit 0

escape_pango() {
    local s="$1"
    s="${s//&/&amp;}"
    s="${s//</&lt;}"
    s="${s//>/&gt;}"
    printf '%s' "$s"
}

trim_text() {
    local s="$1" max="$2"
    if (( ${#s} > max )); then
        printf '%s…' "${s:0:max-1}"
    else
        printf '%s' "$s"
    fi
}

icon="󰎈"
if [[ "$status" == "Paused" ]]; then
    icon="󰏤"
fi

if [[ -n "$artist" ]]; then
    label="$(trim_text "${artist} — ${title}" 56)"
else
    label="$(trim_text "${title}" 56)"
fi

printf '%s  %s\n' "$icon" "$(escape_pango "$label")"
