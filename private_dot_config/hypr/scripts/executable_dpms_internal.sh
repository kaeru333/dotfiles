#!/usr/bin/env bash
# 内蔵画面 (eDP-1) だけを消灯・点灯する．
#
# なぜラッパーが必要か:
#   hyprctl dispatch dpms に「現在存在しないモニター名」を渡すと，Hyprland は
#   対象を絞らず全モニターに適用してしまう (0.55.4 で実測確認)．
#   クラムシェル運用中は lid.sh が eDP-1 を無効化するため一覧から消える．
#   そのため hypridle から素朴に `dpms off eDP-1` と書くと，
#   無操作 15 分後に外部モニターまで巻き添えで消灯する．
#   ここで在否を確認してから投げることで，それを防ぐ．
#
# 使い方: dpms_internal.sh on|off

set -u

readonly INTERNAL="eDP-1"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/_hypr_ipc.sh"

action="${1:-}"
case "$action" in
    on | off) ;;
    *)
        echo "使い方: $(basename "$0") on|off" >&2
        exit 2
        ;;
esac

# 有効なモニターの中に内蔵画面があるときだけ操作する
if ! hyprctl monitors -j 2>/dev/null | jq -e --arg i "$INTERNAL" 'any(.[]; .name == $i)' >/dev/null; then
    # クラムシェル等で内蔵が無効 — 何もしない (全消灯を防ぐ)
    exit 0
fi

hypr_dpms "$action" "$INTERNAL"
