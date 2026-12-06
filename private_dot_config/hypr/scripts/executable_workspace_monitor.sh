#!/usr/bin/env bash
# ワークスペースのモニター割り当てを変更する TUI / CLI ツール．
#
#   wsmon                 fzf で対話的に選ぶ (TUI)
#   wsmon term eDP-1      term を eDP-1 へ移動
#   wsmon -l              現在の割り当てを一覧表示
#   wsmon -s              モニター 2 台の割り当てを丸ごと入れ替え
#   wsmon -r              hyprctl reload で workspaces.conf の割り当てに戻す
#   wsmon -p              現在の割り当てを workspaces.conf に書き戻す
#   wsmon -h              このヘルプ
#
# 実行中のルール上書き (hyprctl keyword) と既存ワークスペースの移動
# (moveworkspacetomonitor) の両方を行うので，今後作られる分も追随する．
# -p を付けない限り設定ファイルは書き換えないため，-r でいつでも戻せる．
#
# 注意: workspaces.conf の default:true はそのまま引き継ぐので，移動先に別の
# default 付きワークスペースがあると競合する．気になるときは -r で戻す．
#
# 注意: monitors.conf と workspaces.conf は scripts/monitor_mode.sh が modes/ から
# 生成して上書きするので，-p で書き戻してもモード切替 Alt+W → M → 数字 で消える．
# 恒久化したいときは modes/mode*_workspaces.conf を直接編集すること．
#
# 対話的に操作するなら ratatui 製の hyprws のほうが見やすい．-p と -r はこちらにだけある．

set -euo pipefail

CONF="${HYPR_WORKSPACES_CONF:-$HOME/.config/hypr/workspaces.conf}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/_hypr_ipc.sh"

die() { printf 'エラー: %s\n' "$1" >&2; exit 1; }

command -v hyprctl >/dev/null || die "hyprctl が見つかりません"
command -v jq      >/dev/null || die "jq が見つかりません"

# --- 情報取得 -------------------------------------------------------------

# 接続中のモニター名を 1 行ずつ返す．
monitors() { hyprctl monitors -j | jq -r '.[].name'; }

# workspaces.conf に書かれたワークスペース名を定義順に返す．
conf_names() {
    [ -f "$CONF" ] || return 0
    sed -n 's/^[[:space:]]*workspace[[:space:]]*=[[:space:]]*name:\([^,]*\).*/\1/p' "$CONF" \
        | sed 's/[[:space:]]*$//'
}

# $1 のワークスペースが今どのモニターにあるか (未作成なら空文字)．
live_mon() {
    hyprctl workspaces -j | jq -r --arg n "$1" '.[] | select(.name==$n) | .monitor'
}

# $1 のワークスペースが workspaces.conf でどのモニターに割り当てられているか．
conf_mon() {
    [ -f "$CONF" ] || return 0
    sed -n "s/^[[:space:]]*workspace[[:space:]]*=[[:space:]]*name:$1[[:space:]]*,.*monitor:\([^,]*\).*/\1/p" "$CONF" \
        | head -1 | tr -d '[:space:]'
}

# $1 のワークスペースの現在の割り当て (起動中を優先し，無ければ設定値)．
cur_mon() {
    local m
    m="$(live_mon "$1")"
    [ -n "$m" ] || m="$(conf_mon "$1")"
    printf '%s' "$m"
}

# $1 のワークスペースの monitor: 以外のルールオプション (例: default:true)．
conf_opts() {
    [ -f "$CONF" ] || return 0
    sed -n "s/^[[:space:]]*workspace[[:space:]]*=[[:space:]]*name:$1[[:space:]]*,\(.*\)$/\1/p" "$CONF" \
        | head -1 | tr ',' '\n' \
        | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' \
        | grep -v -e '^monitor:' -e '^$' \
        | paste -sd, - || true
}

# 設定順 + 起動中の順で重複を除いたワークスペース名を返す．
all_names() {
    { conf_names; hyprctl workspaces -j | jq -r '.[].name'; } | awk 'NF && !seen[$0]++'
}

# 一覧行: 名前 / 現在のモニター / ウィンドウ数 / 状態
list_rows() {
    local live n m w
    live="$(hyprctl workspaces -j)"
    while IFS= read -r n; do
        m="$(printf '%s' "$live" | jq -r --arg n "$n" '.[] | select(.name==$n) | .monitor')"
        if [ -n "$m" ]; then
            w="$(printf '%s' "$live" | jq -r --arg n "$n" '.[] | select(.name==$n) | .windows')"
            printf '%-10s %-12s windows=%-3s 起動中\n' "$n" "$m" "$w"
        else
            printf '%-10s %-12s windows=%-3s 未作成\n' "$n" "$(conf_mon "$n")" 0
        fi
    done < <(all_names)
}

# --- 操作 -----------------------------------------------------------------

# $1 のワークスペースを $2 のモニターへ割り当てる．
assign() {
    local ws="$1" mon="$2" opts is_def="false"
    opts="$(conf_opts "$ws")"
    if [[ "$opts" == *"default:true"* ]]; then
        is_def="true"
    fi
    hypr_workspace_rule "name:$ws" "$mon" "$is_def"
    if [ -n "$(live_mon "$ws")" ]; then
        hypr_move_ws_to_mon "name:$ws" "$mon"
    fi
    printf '%-10s -> %s\n' "$ws" "$mon"
}

# モニター 2 台の割り当てを丸ごと入れ替える．
swap() {
    local -a mons=() names=() cur=()
    local a b n i
    mapfile -t mons < <(monitors)
    [ "${#mons[@]}" -eq 2 ] || die "モニターが 2 台のときだけ使えます (現在 ${#mons[@]} 台)"
    a="${mons[0]}"; b="${mons[1]}"
    # 移動の途中で現在地が変わらないよう，先に全部読み取っておく
    while IFS= read -r n; do
        names+=("$n"); cur+=("$(cur_mon "$n")")
    done < <(all_names)
    for i in "${!names[@]}"; do
        case "${cur[$i]}" in
            "$a") assign "${names[$i]}" "$b" ;;
            "$b") assign "${names[$i]}" "$a" ;;
        esac
    done
}

# workspaces.conf の割り当てに戻す．
reset_conf() {
    local n m
    hyprctl reload >/dev/null
    while IFS= read -r n; do
        m="$(conf_mon "$n")"
        if [ -n "$m" ] && [ -n "$(live_mon "$n")" ]; then
            hypr_move_ws_to_mon "name:$n" "$m"
            printf '%-10s -> %s\n' "$n" "$m"
        fi
    done < <(conf_names)
    echo "workspaces.conf の割り当てに戻しました．"
}

# 現在の割り当てを workspaces.conf に書き戻す (バックアップあり)．
persist() {
    [ -f "$CONF" ] || die "$CONF がありません"
    local bak tmp line name m
    bak="$CONF.bak-$(date '+%Y%m%d-%H%M%S')"
    cp -- "$CONF" "$bak"
    tmp="$(mktemp)"
    while IFS= read -r line; do
        name="$(printf '%s' "$line" \
            | sed -n 's/^[[:space:]]*workspace[[:space:]]*=[[:space:]]*name:\([^,]*\).*/\1/p' \
            | sed 's/[[:space:]]*$//')"
        if [ -n "$name" ]; then
            m="$(live_mon "$name")"
            if [ -n "$m" ]; then
                line="$(printf '%s' "$line" | sed "s/monitor:[^,]*/monitor:$m/")"
            fi
        fi
        printf '%s\n' "$line"
    done < "$CONF" > "$tmp"
    mv -- "$tmp" "$CONF"
    printf 'workspaces.conf を更新しました (バックアップ: %s)\n' "$bak"
}

# fzf で対話的に選ぶ．
tui() {
    command -v fzf >/dev/null || die "fzf が見つかりません (対話モードには fzf が必要)"
    local picked target line n
    picked="$(list_rows | fzf --multi --reverse --height=80% --prompt='workspace> ' \
        --header='移動するワークスペースを選ぶ (Tab で複数選択, Enter で決定)')" || return 0
    [ -n "$picked" ] || return 0
    target="$(monitors | fzf --reverse --height=40% --prompt='monitor> ' \
        --header='移動先のモニターを選ぶ')" || return 0
    [ -n "$target" ] || return 0
    while IFS= read -r line; do
        n="${line%% *}"
        assign "$n" "$target"
    done <<< "$picked"
}

# --- エントリポイント -----------------------------------------------------

case "${1:-}" in
    ""|-i|--interactive) tui ;;
    -l|--list)           list_rows ;;
    -s|--swap)           swap ;;
    -r|--reset)          reset_conf ;;
    -p|--persist)        persist ;;
    -h|--help)           sed -n '2,24p' "$0" | sed 's/^# \?//' ;;
    *)
        [ $# -eq 2 ] || die "使い方: $(basename "$0") <ワークスペース名> <モニター名>  (-h でヘルプ)"
        monitors | grep -qx -- "$2" \
            || die "モニター '$2' が見つかりません (接続中: $(monitors | paste -sd, -))"
        assign "$1" "$2"
        ;;
esac
