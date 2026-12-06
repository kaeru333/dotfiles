#!/usr/bin/env bash
# 蓋(リッド)スイッチハンドラ
#
# 実際の蓋状態 (/proc/acpi/button/lid/*/state) を読んで動作するため,
# switch:on / switch:off のどちらのイベントから呼ばれても正しく判定できる.
#
# 動作:
#   - 蓋を閉じた & 外部モニターあり -> 内蔵 (eDP-1) を無効化 (クラムシェル, ロックしない)
#   - 蓋を閉じた & 外部モニターなし -> 画面ロック (内蔵は無効化しない=0枚化を防ぐ)
#   - 蓋を開けた                    -> 内蔵 (eDP-1) を再有効化
#
# eDP-1 の有効/無効化でモニター枚数が変わると monitor_watch.sh が
# monitoradded/removed を検知し, 適切なモード (single 等) を自動適用する.

INTERNAL="eDP-1"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/_hypr_ipc.sh"
# hyprlock はガード付きラッパー経由で起動する．
# 直接起動すると，クラッシュ時にセッションがロックされたまま固まる．
LOCK_BIN="hyprlock"
# モニターが 0 枚になるのを防ぐガード
ENSURE_CMD="$HOME/.config/hypr/scripts/ensure_display.sh"
LOCK_CMD="$HOME/.config/hypr/scripts/lock.sh"
LOG_FILE="/tmp/hypr_monitor_watch.log"

log() {
    echo "[lid] $(date '+%H:%M:%S') $*" | tee -a "$LOG_FILE"
}

# 蓋の状態を取得 ("closed" / "open" / "")
lid_state() {
    cat /proc/acpi/button/lid/*/state 2>/dev/null | awk '{print $2}' | head -1
}

# 内蔵を除く外部モニター数
external_count() {
    hyprctl monitors -j 2>/dev/null | jq -r --arg i "$INTERNAL" '[.[] | select(.name != $i)] | length'
}

state=$(lid_state)
log "呼び出し: lid=$state"

case "$state" in
    closed)
        ext=$(external_count)
        if [[ "${ext:-0}" -ge 1 ]]; then
            # クラムシェル: 内蔵を無効化 (ロックしない)
            log "クラムシェル: 外部${ext}枚あり -> $INTERNAL を無効化"
            hypr_monitor_disable "$INTERNAL"
        else
            # 外部なし: ロックのみ (内蔵は残す)
            log "外部モニターなし -> ロック"
            pgrep -x "$LOCK_BIN" >/dev/null || "$LOCK_CMD" &
        fi
        ;;
    open)
        # 内蔵を再有効化 (位置は monitor_watch がモード再適用で補正)
        log "蓋オープン -> $INTERNAL を再有効化"
        hypr_monitor_enable "$INTERNAL" preferred auto 1
        # 蓋を開けた直後は内蔵パネルの認識が遅れ，上の 1 回では戻らないことがある．
        # 0 枚のまま放置されないよう，反映を確認して必要なら再試行する．
        "$ENSURE_CMD"
        ;;
    *)
        log "蓋状態を判定できません: '$state'"
        ;;
esac
