#!/usr/bin/env bash
# Google Drive (rclone) とローカル壁紙ディレクトリの双方向追記同期スクリプト
#
# 使い方:
#   wallpaper_sync.sh [sync|pull|push|status] [--notify] [--if-configured]
#
# 仕様:
#   - 削除を伝播しない安全な加算同期 (rclone copy --update) を採用する．
#   - 新端末の chezmoi apply 時や，別端末・スマホから Google Drive へ壁紙を追加した際に
#     自動で ~/Pictures/wallpaper へ取り込み，Rofi 用サムネイルを事前生成する．
#   - ローカルで新規追加した壁紙も Google Drive (既定: gdrive:os/wallpaper) へ自動保存する．

set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly WALLPAPER_DIR="${WALLPAPER_DIR:-$HOME/Pictures/wallpaper}"
readonly GDRIVE_REMOTE="${WALLPAPER_GDRIVE_REMOTE:-gdrive:os/wallpaper}"
readonly REMOTE_PREFIX="${GDRIVE_REMOTE%%:*}:"
readonly LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/wallpaper_sync.lock"

readonly -a RCLONE_FILTERS=(
    --include "*.png"
    --include "*.PNG"
    --include "*.jpg"
    --include "*.JPG"
    --include "*.jpeg"
    --include "*.JPEG"
    --include "*.webp"
    --include "*.WEBP"
)

NOTIFY=0
IF_CONFIGURED=0
ACTION="sync"

for arg in "$@"; do
    case "$arg" in
        sync|pull|push|status) ACTION="$arg" ;;
        --notify)              NOTIFY=1 ;;
        --if-configured)       IF_CONFIGURED=1 ;;
        -h|--help)
            echo "使い方: $0 [sync|pull|push|status] [--notify] [--if-configured]"
            exit 0
            ;;
        *)
            echo "wallpaper_sync: 不明な引数です: $arg" >&2
            exit 2
            ;;
    esac
done

send_notify() {
    local urgency="$1" title="$2" body="$3"
    if [[ "$NOTIFY" -eq 1 ]] && command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Wallpaper Sync" -u "$urgency" -t 3000 \
            -h string:x-canonical-private-synchronous:wallpaper-sync \
            "$title" "$body" || true
    fi
}

check_rclone_ready() {
    if ! command -v rclone >/dev/null 2>&1; then
        if [[ "$IF_CONFIGURED" -eq 1 ]]; then
            echo "wallpaper_sync: rclone が未導入のためスキップします"
            exit 0
        fi
        send_notify normal "󰅟  Wallpaper Sync" "rclone がインストールされていません"
        echo "wallpaper_sync: rclone がインストールされていません" >&2
        return 1
    fi

    if ! rclone listremotes 2>/dev/null | grep -Fxq "$REMOTE_PREFIX"; then
        if [[ "$IF_CONFIGURED" -eq 1 ]]; then
            echo "wallpaper_sync: rclone リモート ${REMOTE_PREFIX} が未設定のためスキップします"
            exit 0
        fi
        send_notify normal "󰅟  Wallpaper Sync" "rclone リモート (${REMOTE_PREFIX}) が未設定です"
        echo "wallpaper_sync: rclone リモート (${REMOTE_PREFIX}) が未設定です" >&2
        return 1
    fi
}

count_local_images() {
    if [[ ! -d "$WALLPAPER_DIR" ]]; then
        echo 0
        return 0
    fi
    find "$WALLPAPER_DIR" -type f ! -path '*/.*' \
        \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) \
        2>/dev/null | wc -l
}

do_push() {
    [[ -d "$WALLPAPER_DIR" ]] || return 0
    echo "==> ローカル壁紙を ${GDRIVE_REMOTE} へアップロード中..."
    rclone copy "$WALLPAPER_DIR" "$GDRIVE_REMOTE" \
        --update \
        --transfers 4 \
        --checkers 8 \
        "${RCLONE_FILTERS[@]}"
}

do_pull() {
    mkdir -p "$WALLPAPER_DIR"
    echo "==> ${GDRIVE_REMOTE} から壁紙をダウンロード中..."
    rclone copy "$GDRIVE_REMOTE" "$WALLPAPER_DIR" \
        --update \
        --transfers 4 \
        --checkers 8 \
        "${RCLONE_FILTERS[@]}"

    if [[ -x "$SCRIPT_DIR/wallpaper_picker.sh" ]]; then
        "$SCRIPT_DIR/wallpaper_picker.sh" warmup >/dev/null || true
    fi
}

do_status() {
    check_rclone_ready
    local local_cnt remote_cnt
    local_cnt=$(count_local_images)
    remote_cnt=$(rclone lsf -R --files-only "${RCLONE_FILTERS[@]}" "$GDRIVE_REMOTE" 2>/dev/null | wc -l)
    echo "Local  ($WALLPAPER_DIR): ${local_cnt} files"
    echo "Remote ($GDRIVE_REMOTE): ${remote_cnt} files"
    rclone check "$WALLPAPER_DIR" "$GDRIVE_REMOTE" "${RCLONE_FILTERS[@]}"
}

if [[ "$ACTION" == "status" ]]; then
    do_status
    exit 0
fi

check_rclone_ready

exec 9>"$LOCK_FILE"
if ! flock -n 9; then
    send_notify low "󰅟  Wallpaper Sync" "別の同期プロセスが実行中です"
    echo "wallpaper_sync: 別の同期プロセスが実行中です" >&2
    exit 0
fi

send_notify low "󰅟  Wallpaper Sync" "Google Drive (${GDRIVE_REMOTE}) と同期中..."

case "$ACTION" in
    push)
        do_push
        ;;
    pull)
        do_pull
        ;;
    sync)
        do_push
        do_pull
        ;;
esac

total_imgs=$(count_local_images)
send_notify low "󰄬  Wallpaper Sync 完了" "利用可能な壁紙: ${total_imgs} 枚 (${GDRIVE_REMOTE})"
echo "wallpaper_sync: ${ACTION} 完了 (${total_imgs} files)"
