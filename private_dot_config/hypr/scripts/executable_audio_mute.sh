#!/usr/bin/env bash
# デフォルト出力音声 (スピーカー / ヘッドホン) のミュートをトグルし，OSD 通知を表示する．

set -u

wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle >/dev/null 2>&1 || exit 1

vol_info=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null || true)
pct=$(awk '{ printf "%d", ($2 * 100) + 0.5 }' <<<"$vol_info" 2>/dev/null || echo "0")

if command -v notify-send >/dev/null 2>&1; then
    if [[ "$vol_info" == *"[MUTED]"* ]]; then
        notify-send -a "Audio" -u low -t 1800 \
            -h string:x-canonical-private-synchronous:audio-mute \
            "󰝟  Muted" "音量: ${pct}%"
    else
        notify-send -a "Audio" -u low -t 1800 \
            -h string:x-canonical-private-synchronous:audio-mute \
            "󰕾  Unmuted" "音量: ${pct}%"
    fi
fi
