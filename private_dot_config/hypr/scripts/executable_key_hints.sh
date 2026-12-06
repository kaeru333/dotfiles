#!/usr/bin/env bash
# ViegPhunt 風キーバインドチートシート (Rofi で一覧・検索可能)

set -u

entries=(
    "󰕰  Alt + \\              レイアウト即時切替 (Scrolling ⇄ Dwindle)"
    "󰌾  Alt + h / l           左右カラム移動 (Scrolling 追従)"
    "󰌾  Alt + Shift + [ / ]   カラムを左右に入れ替え"
    "󰌾  Alt + [ / ]           テープを 1 カラム左右スクロール"
    "󰌾  Alt + Shift + Wheel   マウスホイールで滑らかに横スクロール"
    "󰌾  Alt + + (Shift+=)     カラム幅プリセット巡回 (33/50/67/85/100%)"
    "󰌾  Alt + _ (Shift+-)     カラム幅プリセット逆巡回"
    "󰌾  Alt + - / =           カラム幅を -10% / +10% 微調整"
    "󰌾  Alt + c               現在のカラムを画面中央へセンタリング"
    "󰎈  Alt + u               Music Deck (ビジュアライザ) トグル"
    "󰝟  Alt + m               スピーカーミュート切替 (グローバル)"
    "󰸉  Alt + Shift + w       壁紙ピッカー (サムネイル選択)"
    "󰀻  Alt + d / Alt+Space   アプリランチャー (Rofi drun)"
    "󰆍  Alt + Enter           ターミナル (Ghostty)"
    "󰖟  Alt + Shift + Enter   ブラウザ (Chrome)"
    "󰏘  Alt + Shift + n       ライト / ダークテーマ切替"
    "󰌾  Alt + Shift + l       ロック画面 (Hyprlock)"
    "󰍉  Alt + z / Alt + /     カーソルズーム / カーソル位置可視化"
    "󰅌  Alt + Shift + v       クリップボード履歴から貼り付け"
    "󰗊  Alt + Shift + d       英語辞書ポップアップ"
    "󰍹  Alt + w → m → 1/2/3   モニターモード切替"
    "󱂬  Alt + w → S/T/W/A/C   名前付きワークスペースへ移動"
    "󰑓  Alt + Shift + r       Hyprland Lua 設定リロード"
)

printf '%s\n' "${entries[@]}" | rofi -dmenu -i -p "Keybinds" -theme-str 'window { width: 760px; } listview { lines: 12; }' >/dev/null 2>&1 || true
