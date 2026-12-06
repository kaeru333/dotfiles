#!/usr/bin/env bash
# hyprlock ガード付き起動
#
# 目的:
#   hyprlock が異常終了 (SIGSEGV 等) すると，Wayland の ext-session-lock 仕様により
#   コンポジタはセッションをロックしたまま保持する．その結果，画面は真っ黒のまま
#   入力も一切受け付けず，電源長押ししか手が無くなる (2026-08-25 に発生)．
#
#   hyprland.conf の misc:allow_session_lock_restore = true と併用することで，
#   落ちた hyprlock を自動で上げ直し，この詰みを防ぐ．
#
# 終了コード:
#   0                -> 利用者が正常にアンロックした
#   MAX_RETRY 超過時 -> 1 (TTY からの手動復旧が必要)

set -u

readonly MAX_RETRY=10
readonly RETRY_WAIT=1
readonly LOG_TAG="hyprlock-guard"

# 既にロック中なら二重起動しない
if pgrep -x hyprlock >/dev/null 2>&1; then
    exit 0
fi

for ((i = 1; i <= MAX_RETRY; i++)); do
    hyprlock
    rc=$?

    # 正常にアンロックされた
    if [[ $rc -eq 0 ]]; then
        exit 0
    fi

    logger -t "$LOG_TAG" "hyprlock が異常終了しました (rc=${rc}) — 再起動します ${i}/${MAX_RETRY}"
    sleep "$RETRY_WAIT"
done

logger -t "$LOG_TAG" "再起動を ${MAX_RETRY} 回試みましたが復帰できません — Ctrl+Alt+F2 で TTY へ切り替えて復旧してください"
exit 1
