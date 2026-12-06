#!/usr/bin/env bash
# hyprlock 右上用のミニマルバッテリー表示スクリプト

set -u

for bat in /sys/class/power_supply/BAT*; do
    [[ -d "$bat" ]] || continue
    cap="$(cat "$bat/capacity" 2>/dev/null || echo "")"
    st="$(cat "$bat/status" 2>/dev/null || echo "")"
    [[ -n "$cap" ]] || continue

    icon="󰁹"
    if [[ "$st" == "Charging" ]]; then
        icon="󰂄"
    elif (( cap <= 15 )); then
        icon="󰂃"
    elif (( cap <= 35 )); then
        icon="󰁼"
    elif (( cap <= 60 )); then
        icon="󰁿"
    elif (( cap <= 85 )); then
        icon="󰂁"
    fi

    printf '%s  %s%%\n' "$icon" "$cap"
    exit 0
done
