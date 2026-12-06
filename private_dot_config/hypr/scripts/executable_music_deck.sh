#!/usr/bin/env bash
# フローティング音楽プレイヤー＆オーディオビジュアライザ Deck
# 使い方:
#   music_deck.sh toggle   フローティングウィンドウの表示/終了をトグル
#   music_deck.sh --ui     Ghostty ウィンドウ内で描画する内部モード

set -u

export PATH="$HOME/.nix-profile/bin:$HOME/.local/bin:$PATH"

CLASS_NAME="com.yoshimi.music_deck"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ "${1:-}" == "--ui" ]]; then
    # 上部に現在再生中の曲情報を出すヘッダ表示
    render_header() {
        local p st title artist
        p="$("$SCRIPT_DIR/media_ctl.sh" player 2>/dev/null || true)"
        if [[ -n "$p" ]]; then
            st="$(playerctl -p "$p" status 2>/dev/null || echo "Stopped")"
            title="$(playerctl -p "$p" metadata --format '{{title}}' 2>/dev/null || echo "再生中のトラックはありません")"
            artist="$(playerctl -p "$p" metadata --format '{{artist}}' 2>/dev/null || true)"
        else
            st="Stopped"
            title="再生中のトラックはありません"
            artist=""
        fi
        if [[ -n "$artist" ]]; then
            printf '\033[1;35m󰎈  %s\033[0m  \033[2m— %s [%s]\033[0m   \033[36m(q: 閉じる / Alt+U: トグル)\033[0m' "$title" "$artist" "$st"
        else
            printf '\033[1;35m󰎈  %s\033[0m  \033[2m[%s]\033[0m   \033[36m(q: 閉じる / Alt+U: トグル)\033[0m' "$title" "$st"
        fi
    }

    clear
    render_header
    printf '\n\033[38;2;69;71;90m────────────────────────────────────────────────────────────────────────\033[0m\n'

    if command -v cava >/dev/null 2>&1; then
        exec cava -p "$HOME/.config/cava/config"
    else
        # cava 未導入時の軽量リアルタイムフォールバック表示 (playerctl 連動)
        trap 'tput cnorm 2>/dev/null; exit 0' EXIT INT TERM
        tput civis 2>/dev/null || true
        blocks=(" " "▁" "▂" "▃" "▄" "▅" "▆" "▇" "█")
        while true; do
            p="$("$SCRIPT_DIR/media_ctl.sh" player 2>/dev/null || true)"
            if [[ -n "$p" ]]; then
                st="$(playerctl -p "$p" status 2>/dev/null || echo "Stopped")"
                title="$(playerctl -p "$p" metadata --format '{{title}}' 2>/dev/null || echo "再生中のトラックはありません")"
                artist="$(playerctl -p "$p" metadata --format '{{artist}}' 2>/dev/null || echo "")"
                pos="$(playerctl -p "$p" position 2>/dev/null | awk '{printf "%d:%02d", $1/60, $1%60}' 2>/dev/null || echo "0:00")"
            else
                st="Stopped"
                title="再生中のトラックはありません"
                artist=""
                pos="0:00"
            fi
            tput cup 0 0 2>/dev/null || true
            printf '\033[2K\033[1;35m󰎈  %s\033[0m\n' "$title"
            printf '\033[2K\033[38;2;166;173;200m   %s  [%s  %s]\033[0m\n' "${artist:-—}" "$st" "$pos"
            printf '\033[2K\033[38;2;69;71;90m────────────────────────────────────────────────────────────────────────\033[0m\n\n'
            for row in 6 5 4 3 2 1; do
                line=""
                for col in $(seq 1 32); do
                    if [[ "$st" == "Playing" ]]; then
                        v=$(( (RANDOM + col * 17) % 8 ))
                    else
                        v=1
                    fi
                    if (( v >= row )); then
                        line+="${blocks[8]} "
                    else
                        line+="  "
                    fi
                done
                printf '\033[2K  \033[38;2;203;166;247m%s\033[0m\n' "$line"
            done
            printf '\n\033[2K\033[2m  Space: 再生/一時停止   n: 次の曲   p: 前の曲   q: 閉じる\033[0m\n'
            if read -r -s -n 1 -t 0.25 key; then
                case "$key" in
                    q|Q) break ;;
                    " ") "$SCRIPT_DIR/media_ctl.sh" play-pause 2>/dev/null || true ;;
                    n|N) "$SCRIPT_DIR/media_ctl.sh" next 2>/dev/null || true ;;
                    p|P) "$SCRIPT_DIR/media_ctl.sh" previous 2>/dev/null || true ;;
                esac
            fi
        done
    fi
    exit 0
fi

# 既に起動していれば閉じてトグル終了
existing_addr="$(hyprctl clients -j 2>/dev/null | jq -r --arg c "$CLASS_NAME" '.[] | select(.class == $c) | .address' | head -n 1)"
if [[ -n "$existing_addr" ]]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    # shellcheck source=/dev/null
    source "$SCRIPT_DIR/_hypr_ipc.sh"
    if hypr_is_lua; then
        hyprctl eval "hl.dispatch(hl.dsp.window.close({ window = 'address:${existing_addr}' }))" >/dev/null 2>&1 || true
    else
        hyprctl dispatch closewindow "address:${existing_addr}" >/dev/null 2>&1 || true
    fi
    exit 0
fi

exec ghostty --class="$CLASS_NAME" --title="Music Deck" -e "$0" --ui
