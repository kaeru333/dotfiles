#!/usr/bin/env bash
# 英語辞書ポップアップ（無課金版）
#   入力: クリップボード（Ctrl+C した内容）をプリフィルした rofi 入力欄．
#         その場で追加・削除して編集してから Enter で引く．空なら手入力．
#   表示: フローティングの ghostty 端末で translate-shell の結果を表示する．
#     translate-shell（trans） … 品詞別の日本語訳語テーブル．高速・無課金・即時．
#   端末出力なので行折り返しが効く（rofi と違い長文も読める）．
#
#   ※ かつては下段で claude -p（Claude Code ヘッドレス）による英和整形を行っていたが，
#      Claude のサブスク枠から Agent SDK / claude -p を分離する課金変更（2026-06）を受け，
#      無課金で完結させるため Claude 連携は廃止した．訳語のみで運用する．
#
#   引数（キーバインドは無引数＝既定．端末から手で呼ぶとき用）:
#     -f, --full     詳細版（trans -d: 英語定義・例文・類義語付き）にする
#     <word>         単語を直接指定（省略時はクリップボード／rofi 入力）
set -u

# ============================================================================
#  レンダリングモード（ghostty 端末の中で実行され，trans の結果を表示する）
#    モードは環境変数で受け取る: DICT_TRANS_MODE=concise|full
# ============================================================================
if [ "${1:-}" = "--render" ]; then
  word="$2"
  mode="${DICT_TRANS_MODE:-concise}"

  bar() { printf '\033[1;36m──────── %s ────────\033[0m\n' "$1"; }  # シアン太字の見出し

  # translate-shell の出力（mode により簡潔／詳細）
  run_trans() {
    if [ "$mode" = "full" ]; then
      trans -d -no-ansi en:ja -- "$word" 2>/dev/null
    else
      # 簡潔版: 訳語テーブルのみ．ローマ字・言語行・英語定義ブロックを抑制する．
      trans -no-ansi -show-translation-phonetics n -show-languages n \
        :ja -- "$word" 2>/dev/null
    fi
  }

  bar "translate-shell（${mode}）"
  out="$(run_trans)"
  if [ -n "$out" ]; then
    printf '%s\n' "$out"
  else
    printf '(trans: 取得できませんでした．ネット接続を確認してください)\n'
  fi

  printf '\n\033[2m[ 任意のキーで閉じる ／ マウスで選択するとコピー ]\033[0m'
  read -rsn1
  exit 0
fi

# ============================================================================
#  通常モード（キーバインドから起動）: 引数を解釈し，単語を取得して端末を開く
# ============================================================================
trans_mode="concise"
args=()
while [ $# -gt 0 ]; do
  case "$1" in
    -f|--full)   trans_mode="full"; shift ;;
    --)          shift; while [ $# -gt 0 ]; do args+=("$1"); shift; done ;;
    -*)          shift ;;                 # 不明なフラグは無視
    *)           args+=("$1"); shift ;;
  esac
done
word="${args[*]:-}"

# 引数指定が無ければ，クリップボード（Ctrl+C した内容）を初期値に rofi 入力欄を出す．
# primary ではなく通常クリップボードなので Overleaf エディタ等でも Ctrl+C で拾える．
if [ -z "$word" ]; then
  sel="$(wl-paste --no-newline 2>/dev/null | tr '\n' ' ')"
  sel="$(printf '%s' "$sel" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
  word="$(rofi -dmenu -p '辞書' -filter "$sel" < /dev/null)"
fi
word="$(printf '%s' "$word" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
[ -z "$word" ] && exit 0

# --- 見ための調整（このポップアップだけ ghostty/config を上書き．好みで変更可）---
#   DICT_FONT_SIZE : フォントサイズ（数値を下げると小さく）
#   DICT_ALPHA     : 背景の不透明度 0.0〜1.0（小さいほど透過↑．0 で背景色を消す）
#                    blur が有効なので 0 でもすりガラス状で読める．
DICT_FONT_SIZE="11"
DICT_ALPHA="0.30"

# フローティング端末で表示（float / 中央 / サイズは hyprland.conf の windowrule）
exec env DICT_TRANS_MODE="$trans_mode" \
  ghostty --class=com.yoshimi.dict_popup --title="辞書: $word" \
          --font-size="${DICT_FONT_SIZE}" \
          --background-opacity="${DICT_ALPHA}" \
          -e "$0" --render "$word"
