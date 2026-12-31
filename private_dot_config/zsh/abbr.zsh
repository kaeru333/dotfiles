# ~/.config/zsh/abbr.zsh
# fish/abbr/abbr.fish からの整理・移行版
# zsh-abbr が未導入の環境でも動作するよう，abbr コマンドがない場合は alias にフォールバックする．

_define_abbr() {
  local mode="command"
  if [[ "$1" == "--anywhere" ]]; then
    mode="global"
    shift
  fi
  local name="$1"
  local expansion="$2"

  if (( $+functions[abbr] )) || (( $+commands[abbr] )); then
    if [[ "$mode" == "global" ]]; then
      abbr -S -f -q -g "$name=$expansion" >/dev/null 2>&1
    else
      abbr -S -f -q "$name=$expansion" >/dev/null 2>&1
    fi
  else
    if [[ "$mode" == "global" ]]; then
      alias -g "$name=$expansion"
    else
      alias "$name=$expansion"
    fi
  fi
}

# --- 基本コマンド -----------------------------------------------------------
_define_abbr vi   "nvim"
_define_abbr leaf "leaf --watch"
_define_abbr :q   "exit"
_define_abbr ls   "eza --icons --color"
_define_abbr lsd  "eza --icons --color -D"
_define_abbr la   "eza --color -all"
_define_abbr du   "du -h"
_define_abbr df   "duf"
_define_abbr tree "eza -T"
_define_abbr treed "eza -T -D"
_define_abbr cat  "bat"
_define_abbr top  "btop"
_define_abbr python "python3"
_define_abbr py   "python3"
_define_abbr pyt  '~/.local/bin/oj t -c "python3 main.py" -d ./tests/'
_define_abbr trn  'tr -d "\n"'

# --- Claude Code / Antigravity CLI ------------------------------------------
_define_abbr cc   "claude --dangerously-skip-permissions"
_define_abbr ccr  "claude --dangerously-skip-permissions -r"
_define_abbr ca   "claude -p"

_define_abbr agy  "agy --dangerously-skip-permissions"
_define_abbr agyc "agy --dangerously-skip-permissions -c"
_define_abbr agyp "agy -p"

# --- その他ツール -----------------------------------------------------------
_define_abbr mcal "gcalcli --calendar='日程管理'"
_define_abbr mm   "nbs"
_define_abbr unzip "unzip -O cp932"
_define_abbr neofetch "fastfetch"

# --- グローバル展開 (パイプや相対パス) --------------------------------------
_define_abbr --anywhere "..."    "../.."
_define_abbr --anywhere "...."   "../../.."
_define_abbr --anywhere "....."  "../../../.."
_define_abbr --anywhere "......" "../../../../.."
_define_abbr --anywhere G        "| grep"
_define_abbr --anywhere F        "| fzf"
_define_abbr --anywhere Trn      "| tr -d '\n'"
_define_abbr --anywhere R        "| lolcat"
_define_abbr --anywhere St       "--sort=time"

# translate-shell
_define_abbr te "trans -b :en"
_define_abbr tj "trans -b :ja"
_define_abbr --anywhere Te "| trans -b :en"
_define_abbr --anywhere Tj "| trans -b :ja"

# --- 環境変数依存 (値は各マシンの secrets.zsh 等で設定) --------------------
_define_abbr awsec2 'aws sso login --profile AWSAdministratorAccess-$AWS_SSO_ACCOUNT'
_define_abbr --anywhere TSUBAME 'scp://$TSUBAME_HOST/gs/bs/tga-nakatalab/home'
_define_abbr --anywhere DAC25   'scp://tsubame//gs/bs/tga-nakatalab/home/dac25_nakata'

# --- OS 別 abbr -------------------------------------------------------------
if [[ "$(uname -s)" == "Darwin" ]]; then
  _define_abbr shut "sudo shutdown -h now"
  _define_abbr op   "open"
  _define_abbr pc   "pbcopy"
  _define_abbr pp   "pbpaste"
  _define_abbr pwdy 'pwd | tr -d "\n" | pbcopy'
  _define_abbr --anywhere C "| pbcopy"
else
  _define_abbr shut "shutdown now"
  _define_abbr op   "xdg-open"
  _define_abbr pc   "wl-copy"
  _define_abbr pp   "wl-paste"
  _define_abbr pwdy 'pwd | tr -d "\n" | wl-copy'
  _define_abbr vol  "pactl set-sink-volume @DEFAULT_SINK@"
  _define_abbr --anywhere C "| wl-copy"

  # Linux 専用
  _define_abbr screenshot 'grim -g "$(slurp)" ~/Pictures/screenshot/$(date +%s).png'
  _define_abbr --anywhere D "&& dunstify"
  _define_abbr bc   "bluetoothctl connect"
  _define_abbr wsm  "hyprws"
  _define_abbr wsmsh "~/.config/hypr/scripts/workspace_monitor.sh"
fi

unfunction _define_abbr
