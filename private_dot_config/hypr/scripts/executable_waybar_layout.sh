#!/usr/bin/env bash
# Waybar 左側用の現在レイアウト表示 & 切替スクリプト (scrolling ⇄ dwindle)

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/_hypr_ipc.sh"

get_layout() {
    local layout
    layout="$(hyprctl getoption general:layout -j 2>/dev/null | jq -r '.str // ""' 2>/dev/null || true)"
    [[ -n "$layout" ]] && printf '%s' "$layout" || printf 'scrolling'
}

if [[ "${1:-}" == "toggle" ]]; then
    cur="$(get_layout)"
    if [[ "$cur" == "scrolling" ]]; then
        next="dwindle"
    else
        next="scrolling"
    fi
    if hypr_is_lua; then
        hyprctl eval "hl.config({ general = { layout = '${next}' } })" >/dev/null 2>&1 || true
    else
        hyprctl keyword general:layout "$next" >/dev/null 2>&1 || true
    fi
    exit 0
fi

cur="$(get_layout)"
case "$cur" in
    scrolling)
        text="󰕰 Scroll"
        tooltip="現在のレイアウト: Scrolling (Niri 風無限横スクロール)\nクリックまたは Alt+\\ で Dwindle へ切替"
        cls="scrolling"
        ;;
    dwindle)
        text="󰙀 Dwindle"
        tooltip="現在のレイアウト: Dwindle (二分割タイリング)\nクリックまたは Alt+\\ で Scrolling へ切替"
        cls="dwindle"
        ;;
    *)
        text="󰕰 ${cur}"
        tooltip="現在のレイアウト: ${cur}\nクリックで切替"
        cls="other"
        ;;
esac

jq -nc --arg text "$text" --arg tooltip "$tooltip" --arg cls "$cls" \
    '{text: $text, tooltip: $tooltip, class: $cls}'
