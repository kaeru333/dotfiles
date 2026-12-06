#!/usr/bin/env bash
# Rofi サムネイル付き壁紙ピッカー & hyprpaper / awww / hyprlock 同期適用スクリプト
#
# 使い方:
#   wallpaper_picker.sh [pick]         Rofi ビジュアルピッカーを開く (既定)
#   wallpaper_picker.sh apply <path>   指定した壁紙を全モニター・hyprpaper.conf・hyprlock.conf へ適用
#   wallpaper_picker.sh random         現在と異なる壁紙をランダム適用
#   wallpaper_picker.sh next | prev    一覧の次 / 前の壁紙へ切替
#   wallpaper_picker.sh warmup         サムネイルキャッシュを事前生成
#   wallpaper_picker.sh sync|pull|push Google Drive (gdrive:os/wallpaper) と壁紙を同期

set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly WALLPAPER_DIR="$HOME/Pictures/wallpaper"
readonly THUMB_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/wallpaper-picker/thumbs"
readonly STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/current-wallpaper"
readonly HYPRPAPER_CONF="$HOME/.config/hypr/hyprpaper.conf"
readonly HYPRLOCK_CONF="$HOME/.config/hypr/hyprlock.conf"
readonly ROFI_THEME="$HOME/.config/rofi/themes/wallpaper-picker.rasi"

mkdir -p "$THUMB_DIR" "$(dirname "$STATE_FILE")"

# 現在の壁紙パスを取得する (hyprpaper のアクティブ状態 → 状態ファイルの順)
get_current_wallpaper() {
    local active=""
    if command -v hyprctl >/dev/null 2>&1; then
        active=$(hyprctl hyprpaper listactive 2>/dev/null | head -n 1 | sed -E 's/^[^:]+:[[:space:]]*//' || true)
    fi
    if [[ -n "$active" && -f "$active" ]]; then
        printf '%s\n' "$active"
        return 0
    fi
    if [[ -f "$STATE_FILE" ]]; then
        cat "$STATE_FILE"
        return 0
    fi
    return 0
}

# 画像パスからサムネイルキャッシュパスを返し，未生成または古い場合は生成する
ensure_thumb() {
    local img="$1"
    local hash thumb
    hash=$(printf '%s' "$img" | sha1sum | awk '{print $1}')
    thumb="$THUMB_DIR/${hash}.png"
    if [[ ! -f "$thumb" || "$img" -nt "$thumb" ]]; then
        if command -v magick >/dev/null 2>&1; then
            magick "${img}[0]" -thumbnail '480x270^' -gravity center -extent 480x270 "$thumb" 2>/dev/null || cp "$img" "$thumb"
        else
            cp "$img" "$thumb"
        fi
    fi
    printf '%s\n' "$thumb"
}

# 人間が読みやすいラベルへ整形する
format_label() {
    local img="$1"
    local base
    base=$(basename "$img")
    case "$base" in
        daybreak_frontline_road_4k.png)     printf '%s\n' "Daybreak Frontline I (4K)" ;;
        daybreak_frontline_horizon_4k.png)  printf '%s\n' "Daybreak Frontline II (4K)" ;;
        asu_no_yozora_mirror_4k.png)        printf '%s\n' "アスノヨゾラ哨戒班 I (4K)" ;;
        asu_no_yozora_patrol_4k.png)        printf '%s\n' "アスノヨゾラ哨戒班 II (4K)" ;;
        catppuccin_aurora_mesh_4k.png)      printf '%s\n' "Aurora Mesh (4K)" ;;
        catppuccin_topo_contour_4k.png)     printf '%s\n' "Topo Contour (4K)" ;;
        catppuccin_celestial_bauhaus_4k.png) printf '%s\n' "Celestial Bauhaus (4K)" ;;
        night_street_ink_4k.png)            printf '%s\n' "Night Street Ink (4K)" ;;
        twilight_harbor.png)                printf '%s\n' "Twilight Harbor" ;;
        misty_shrine_forest.png)            printf '%s\n' "Misty Shrine Forest" ;;
        20260513_171823_line_art_4x.png)    printf '%s\n' "Street Line Art (5K)" ;;
        20260513_171753_line_art_4x.png)    printf '%s\n' "Green House Line Art (5K)" ;;
        20260513_171601_line_art_4x.png)    printf '%s\n' "Herb Jars Line Art (5K)" ;;
        green_simple.jpg)                   printf '%s\n' "Green Simple (5K)" ;;
        1_koto2.jpg)                        printf '%s\n' "Koto (FHD)" ;;
        *)
            local stem="${base%.*}"
            stem="${stem//_/ }"
            stem="${stem//-/ }"
            printf '%s\n' "$stem"
            ;;
    esac
}

# 壁紙一覧を収集する (line_art_v2_4x がある場合は低解像度の line_art_v2 重複を除外)
collect_wallpapers() {
    local skip_1x=0
    [[ -d "$WALLPAPER_DIR/line_art_v2_4x" ]] && skip_1x=1

    local -a raw=()
    local f
    while IFS= read -r -d '' f; do
        if [[ "$skip_1x" -eq 1 && "$f" == "$WALLPAPER_DIR/line_art_v2/"* ]]; then
            continue
        fi
        raw+=("$f")
    done < <(find "$WALLPAPER_DIR" -type f ! -path '*/.*' \
        \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) \
        -print0 2>/dev/null)

    (( ${#raw[@]} == 0 )) && return 0

    # 新規モチーフ 4K 壁紙・hypr_rice_2026 の 4K 壁紙を先頭側に見やすく並べる
    printf '%s\n' "${raw[@]}" | awk '
        /daybreak_frontline_road_4k\.png$/    { print "00\t" $0; next }
        /daybreak_frontline_horizon_4k\.png$/ { print "01\t" $0; next }
        /asu_no_yozora_mirror_4k\.png$/       { print "02\t" $0; next }
        /asu_no_yozora_patrol_4k\.png$/       { print "03\t" $0; next }
        /catppuccin_.*_4k\.png$/              { print "10\t" $0; next }
        /night_street_ink_4k\.png$/           { print "20\t" $0; next }
        /\/hypr_rice_2026\//                  { print "30\t" $0; next }
        /\/line_art_v2_4x\//                  { print "40\t" $0; next }
        { print "50\t" $0 }
    ' | LC_ALL=C sort | cut -f2-
}

# hyprpaper.conf と hyprlock.conf の壁紙パスを永続更新する
persist_wallpaper() {
    local target="$1"
    printf '%s\n' "$target" >"$STATE_FILE"

    if [[ -f "$HYPRPAPER_CONF" ]]; then
        local tmp
        tmp=$(mktemp)
        awk -v p="$target" '
            /^[[:space:]]*path[[:space:]]*=/ {
                match($0, /^[[:space:]]*path[[:space:]]*/)
                print substr($0, RSTART, RLENGTH) "= " p
                next
            }
            { print }
        ' "$HYPRPAPER_CONF" >"$tmp" && chmod 0644 "$tmp" && mv "$tmp" "$HYPRPAPER_CONF"
    fi

    if [[ -f "$HYPRLOCK_CONF" ]]; then
        local tmp
        tmp=$(mktemp)
        awk -v p="$target" '
            /^\$bg_image[[:space:]]*=/ {
                print "$bg_image = " p
                next
            }
            { print }
        ' "$HYPRLOCK_CONF" >"$tmp" && chmod 0644 "$tmp" && mv "$tmp" "$HYPRLOCK_CONF"
    fi
}

# hyprpaper を再起動してメモリ上の旧テクスチャキャッシュを破棄する
restart_hyprpaper() {
    systemctl --user cat hyprpaper.service >/dev/null 2>&1 || return 1
    systemctl --user restart hyprpaper.service >/dev/null 2>&1 || return 1
    local i
    for ((i = 0; i < 20; i++)); do
        hyprctl hyprpaper listactive >/dev/null 2>&1 && return 0
        sleep 0.1
    done
    return 0
}

# 壁紙をライブ適用して永続化・通知する
apply_wallpaper() {
    local target="$1"
    if [[ ! -f "$target" ]]; then
        echo "wallpaper_picker: ファイルが見つかりません: $target" >&2
        return 1
    fi

    local abs_target prev_active
    abs_target=$(readlink -f "$target")
    prev_active=$(get_current_wallpaper || true)

    # 先に hyprpaper.conf / hyprlock.conf / 状態ファイルを更新しておく
    persist_wallpaper "$abs_target"

    # awww (旧 swww) デーモン稼働時はアニメーション付き切替，それ以外は hyprpaper IPC
    if command -v awww >/dev/null 2>&1 && pgrep -x awww-daemon >/dev/null 2>&1; then
        awww img "$abs_target" \
            --transition-type grow \
            --transition-pos 0.5,0.5 \
            --transition-duration 0.7 \
            --transition-fps 60 >/dev/null 2>&1 || true
    elif command -v hyprctl >/dev/null 2>&1; then
        if [[ -n "$prev_active" && "$abs_target" == "$prev_active" ]]; then
            # 同一パスの上書き画像再適用時は hyprpaper 側のキャッシュ破棄のため再起動する
            restart_hyprpaper || true
        else
            local applied=0 mon
            while IFS= read -r mon; do
                [[ -n "$mon" ]] || continue
                hyprctl hyprpaper wallpaper "${mon},${abs_target},cover" >/dev/null 2>&1 && applied=1
            done < <(hyprctl monitors -j 2>/dev/null | jq -r '.[].name' || true)
            if [[ "$applied" -eq 0 ]] || ! hyprctl hyprpaper listactive 2>/dev/null | grep -Fq "$abs_target"; then
                restart_hyprpaper || true
            fi
        fi
    fi

    local thumb label
    thumb=$(ensure_thumb "$abs_target")
    label=$(format_label "$abs_target")

    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Wallpaper" -u low -t 2500 \
            -h string:x-canonical-private-synchronous:wallpaper-change \
            -i "$thumb" \
            "󰸉  Wallpaper Changed" "$label"
    fi
}

# Rofi サムネイルピッカーを表示する
pick_wallpaper() {
    mapfile -t wallpapers < <(collect_wallpapers)
    if [[ "${#wallpapers[@]}" -eq 0 && -x "$SCRIPT_DIR/wallpaper_sync.sh" ]]; then
        "$SCRIPT_DIR/wallpaper_sync.sh" pull --notify --if-configured || true
        mapfile -t wallpapers < <(collect_wallpapers)
    fi
    if [[ "${#wallpapers[@]}" -eq 0 ]]; then
        notify-send -u normal "Wallpaper Picker" "壁紙が見つかりませんでした ($WALLPAPER_DIR)" 2>/dev/null || true
        exit 1
    fi

    local current active_idx=-1
    current=$(get_current_wallpaper || true)

    local menu_input=""
    local i img thumb label prefix
    for i in "${!wallpapers[@]}"; do
        img="${wallpapers[$i]}"
        thumb=$(ensure_thumb "$img")
        label=$(format_label "$img")
        prefix=""
        if [[ -n "$current" && "$img" == "$current" ]]; then
            active_idx="$i"
            prefix="󰄬 "
        fi
        menu_input+="${prefix}${label}\0icon\x1f${thumb}\n"
    done

    local random_idx="${#wallpapers[@]}"
    local sync_idx=$((random_idx + 1))
    menu_input+="󰒝  Random Wallpaper\0icon\x1fmedia-playlist-shuffle\n"
    menu_input+="󰅟  Sync Google Drive\0icon\x1ffolder-cloud\n"

    local -a rofi_args=(
        -dmenu
        -no-custom
        -show-icons
        -format 'i'
        -p "󰸉 Wallpaper"
        -theme "$ROFI_THEME"
        -kb-move-char-back "Control+b"
        -kb-move-char-forward "Control+f"
        -kb-row-left "Left,h"
        -kb-row-right "Right,l"
        -kb-row-up "Up,k,Control+p"
        -kb-row-down "Down,j,Control+n"
        -kb-custom-1 "s,Control+r"
        -kb-cancel "Escape,q,Control+g,Control+bracketleft,MouseSecondary"
        -me-select-entry ""
        -me-accept-entry "MousePrimary,MouseDPrimary"
    )
    if [[ "$active_idx" -ge 0 ]]; then
        rofi_args+=(-a "$active_idx" -selected-row "$active_idx")
    fi

    local chosen_idx="" rc=0
    chosen_idx=$(printf '%b' "$menu_input" | rofi "${rofi_args[@]}" 2>/dev/null) || rc=$?
    if [[ "$rc" -eq 10 ]]; then
        "$SCRIPT_DIR/wallpaper_sync.sh" sync --notify
        exec "$0" pick
    fi
    [[ "$rc" -eq 0 && -n "$chosen_idx" ]] || exit 0

    if [[ "$chosen_idx" -eq "$random_idx" ]]; then
        pick_random
    elif [[ "$chosen_idx" -eq "$sync_idx" ]]; then
        "$SCRIPT_DIR/wallpaper_sync.sh" sync --notify
        exec "$0" pick
    elif [[ "$chosen_idx" -ge 0 && "$chosen_idx" -lt "${#wallpapers[@]}" ]]; then
        apply_wallpaper "${wallpapers[$chosen_idx]}"
    fi
}

pick_random() {
    mapfile -t wallpapers < <(collect_wallpapers)
    [[ "${#wallpapers[@]}" -gt 0 ]] || exit 1
    local current
    current=$(get_current_wallpaper || true)

    local -a candidates=()
    local img
    for img in "${wallpapers[@]}"; do
        if [[ "${#wallpapers[@]}" -eq 1 || "$img" != "$current" ]]; then
            candidates+=("$img")
        fi
    done
    local idx=$((RANDOM % ${#candidates[@]}))
    apply_wallpaper "${candidates[$idx]}"
}

cycle_wallpaper() {
    local dir="$1"
    mapfile -t wallpapers < <(collect_wallpapers)
    local total="${#wallpapers[@]}"
    [[ "$total" -gt 0 ]] || exit 1

    local current idx=0 i
    current=$(get_current_wallpaper || true)
    for i in "${!wallpapers[@]}"; do
        if [[ "${wallpapers[$i]}" == "$current" ]]; then
            idx="$i"
            break
        fi
    done

    if [[ "$dir" == "next" ]]; then
        idx=$(( (idx + 1) % total ))
    else
        idx=$(( (idx - 1 + total) % total ))
    fi
    apply_wallpaper "${wallpapers[$idx]}"
}

warmup_thumbs() {
    mapfile -t wallpapers < <(collect_wallpapers)
    local img
    for img in "${wallpapers[@]}"; do
        ensure_thumb "$img" >/dev/null
    done
    echo "cached ${#wallpapers[@]} thumbnails in $THUMB_DIR"
}

case "${1:-pick}" in
    pick)   pick_wallpaper ;;
    apply)  apply_wallpaper "${2:-}" ;;
    random) pick_random ;;
    next)   cycle_wallpaper next ;;
    prev)   cycle_wallpaper prev ;;
    warmup) warmup_thumbs ;;
    sync|pull|push|status)
        subcmd="$1"
        shift
        exec "$SCRIPT_DIR/wallpaper_sync.sh" "$subcmd" "$@"
        ;;
    *)
        echo "使い方: $0 [pick|apply <path>|random|next|prev|warmup|sync|pull|push|status]" >&2
        exit 1
        ;;
esac
