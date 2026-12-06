#!/usr/bin/env bash
# Waybar 中央用の Dynamic Music Pill スクリプト
# media_ctl.sh で Playing 最優先のプレイヤーを選び，再生中は波形アニメーション付きで出力する．

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

command -v playerctl >/dev/null 2>&1 || { printf '{"text":"","class":"stopped"}\n'; exit 0; }

player="$("$SCRIPT_DIR/media_ctl.sh" player 2>/dev/null || true)"
if [[ -z "$player" ]]; then
    printf '{"text":"","class":"stopped"}\n'
    exit 0
fi

status="$(playerctl -p "$player" status 2>/dev/null || true)"
if [[ "$status" != "Playing" && "$status" != "Paused" ]]; then
    printf '{"text":"","class":"stopped"}\n'
    exit 0
fi

title="$(playerctl -p "$player" metadata --format '{{title}}' 2>/dev/null || true)"
artist="$(playerctl -p "$player" metadata --format '{{artist}}' 2>/dev/null || true)"
player_name="$("$SCRIPT_DIR/media_ctl.sh" label "$player" 2>/dev/null || printf '%s' "${player%%.*}")"

if [[ -z "$title" ]]; then
    printf '{"text":"","class":"stopped"}\n'
    exit 0
fi

trim_str() {
    local s="$1" max="$2"
    if (( ${#s} > max )); then
        printf '%s…' "${s:0:max-1}"
    else
        printf '%s' "$s"
    fi
}

if [[ -n "$artist" ]]; then
    display="$(trim_str "${artist} — ${title}" 38)"
else
    display="$(trim_str "${title}" 38)"
fi

if [[ "$status" == "Playing" ]]; then
    frames=(
        "▁▃▅▇▅▃"
        "▃▅▇▅▃▁"
        "▅▇▃▅▇▃"
        "▂▅▇▃▅▂"
        "▇▅▃▁▃▅"
        "▃▇▅▂▅▇"
    )
    idx=$(( $(date +%s) % ${#frames[@]} ))
    text="${frames[$idx]}  ${display}"
    cls="playing"
else
    text="󰏤  ${display}"
    cls="paused"
fi

tooltip="${title}"
[[ -n "$artist" ]] && tooltip="${artist} — ${title}"
[[ -n "$player_name" ]] && tooltip="${tooltip}\nPlayer: ${player_name}"
tooltip="${tooltip}\n\n左クリック: 再生/一時停止\n右クリック: Music Deck (ビジュアライザ)\nスクロール: 次の曲 / 前の曲"

jq -nc --arg text "$text" --arg tooltip "$tooltip" --arg cls "$cls" \
    '{text: $text, tooltip: $tooltip, class: $cls}'
