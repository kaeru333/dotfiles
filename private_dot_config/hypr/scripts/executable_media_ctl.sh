#!/usr/bin/env bash
# スマート MPRIS プレイヤー選択・操作スクリプト
#
# 複数の MPRIS インスタンス (例: Stopped な Chrome と Playing な YouTube Music) が
# 並存する場合でも，再生中 (Playing) のプレイヤーを最優先で選択し，
# 次点で一時停止中 (Paused) を選ぶ (Stopped は無視する)．
#
# 使い方:
#   media_ctl.sh player      最適な MPRIS プレイヤー名を 1 行出力 (該当なしで終了コード 1)
#   media_ctl.sh label <p>   プレイヤーの分かりやすい表示名を出力 (例: YouTube Music)
#   media_ctl.sh play-pause  最適なプレイヤーを再生/一時停止
#   media_ctl.sh next        次の曲へ
#   media_ctl.sh previous    前の曲へ

set -u

command -v playerctl >/dev/null 2>&1 || exit 1

# プレイヤー名から人間向けの表示名を解決する
player_label() {
    local p="$1"
    if [[ "$p" =~ \.instance([0-9]+)$ ]]; then
        local pid="${BASH_REMATCH[1]}"
        local exe
        exe="$(readlink -f "/proc/${pid}/exe" 2>/dev/null || true)"
        case "$exe" in
            *youtube-music*|*pear-desktop*)
                printf 'YouTube Music'
                return 0
                ;;
            *spotify*)
                printf 'Spotify'
                return 0
                ;;
            *chrome*)
                printf 'Google Chrome'
                return 0
                ;;
            *firefox*)
                printf 'Firefox'
                return 0
                ;;
        esac
    fi
    case "$p" in
        *spotify*) printf 'Spotify' ;;
        *mpv*) printf 'mpv' ;;
        *vlc*) printf 'VLC' ;;
        *) printf '%s' "${p%%.*}" ;;
    esac
}

# 専用音楽プレイヤーなら優先スコアを高くする
is_dedicated_music_player() {
    local lbl
    lbl="$(player_label "$1")"
    [[ "$lbl" == "YouTube Music" || "$lbl" == "Spotify" ]]
}

# 最適な MPRIS プレイヤーを選ぶ: Playing (専用アプリ優先) > Playing > Paused (専用アプリ優先) > Paused
select_player() {
    local p st
    local playing_music="" playing_any="" paused_music="" paused_any=""

    while IFS= read -r p; do
        [[ -n "$p" ]] || continue
        [[ "$p" == "playerctld" ]] && continue
        st="$(playerctl -p "$p" status 2>/dev/null || true)"
        case "$st" in
            Playing)
                if is_dedicated_music_player "$p"; then
                    [[ -z "$playing_music" ]] && playing_music="$p"
                else
                    [[ -z "$playing_any" ]] && playing_any="$p"
                fi
                ;;
            Paused)
                if is_dedicated_music_player "$p"; then
                    [[ -z "$paused_music" ]] && paused_music="$p"
                else
                    [[ -z "$paused_any" ]] && paused_any="$p"
                fi
                ;;
        esac
    done < <(playerctl -l 2>/dev/null || true)

    local chosen="${playing_music:-${playing_any:-${paused_music:-${paused_any}}}}"
    [[ -n "$chosen" ]] || return 1
    printf '%s\n' "$chosen"
}

cmd="${1:-player}"
case "$cmd" in
    player)
        select_player
        ;;
    label)
        player_label "${2:-}"
        printf '\n'
        ;;
    play-pause|next|previous|play|pause|stop)
        target="$(select_player)" || exit 0
        exec playerctl -p "$target" "$cmd"
        ;;
    *)
        echo "使い方: $(basename "$0") [player|label <p>|play-pause|next|previous]" >&2
        exit 2
        ;;
esac
