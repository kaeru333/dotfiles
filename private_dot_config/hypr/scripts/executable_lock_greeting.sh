#!/usr/bin/env bash
# hyprlock カード内の時間帯別グリーティング出力

set -u

hour="$(date +%H)"
user_name="${USER:-$(whoami)}"

if (( 10#$hour >= 5 && 10#$hour < 12 )); then
    greet="Good morning"
elif (( 10#$hour >= 12 && 10#$hour < 18 )); then
    greet="Good afternoon"
elif (( 10#$hour >= 18 && 10#$hour < 22 )); then
    greet="Good evening"
else
    greet="Good night"
fi

printf '󰌾  %s, %s\n' "$greet" "$user_name"
