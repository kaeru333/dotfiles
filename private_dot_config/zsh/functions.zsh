# ~/.config/zsh/functions.zsh
# fish/functions/*.fish からの移植

# herdr workspace の label に紐づく nb ノートを開く/作成する
nbs() {
  if [[ "$HERDR_ENV" != "1" ]]; then
    echo "herdr の pane 外では使えません"
    return 1
  fi

  if [[ -z "$HERDR_WORKSPACE_ID" ]]; then
    echo "HERDR_WORKSPACE_ID が設定されていません"
    return 1
  fi

  local label
  label="$(command herdr workspace get "$HERDR_WORKSPACE_ID" 2>/dev/null | jq -r '.result.workspace.label // empty')"
  if [[ -z "$label" ]]; then
    echo "workspace の label を取得できませんでした (herdr workspace rename でラベルを付けてください)"
    return 1
  fi

  local line id title
  while IFS= read -r line; do
    if [[ "$line" =~ '^\[([0-9]+)\][[:space:]]+(.*)$' ]]; then
      id="${match[1]}"
      title="${match[2]}"
      if [[ "$title" =~ '^[^[:space:]]+ · "(.*)"$' ]]; then
        title="${match[1]}"
      fi
      if [[ "$title" == "$label" ]]; then
        command nb edit "$id"
        return 0
      fi
    fi
  done < <(command nb list --no-color --no-indicator -n 100000 2>/dev/null)

  echo "ノート '$label' を新規作成します"
  command nb add --title "$label" --edit
}

# yazi で終了時のディレクトリに移動する
ya() {
  local tmp cwd
  tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
  yazi --cwd-file="$tmp" "$@"
  if [[ -f "$tmp" ]]; then
    cwd="$(cat -- "$tmp")"
    if [[ -n "$cwd" && "$cwd" != "$PWD" ]]; then
      cd -- "$cwd" || return
    fi
  fi
  rm -f -- "$tmp"
}

# ディレクトリ作成して移動
mkcd() {
  mkdir -p "$1" && cd "$1"
}

# ~/.trash へタイムスタンプ付きで退避する
trash() {
  local trash_dir="$HOME/.trash"
  mkdir -p "$trash_dir"

  if (( $# == 0 )); then
    echo "Usage: trash <file_or_directory>"
    return 1
  fi

  local item timestamp filename target
  for item in "$@"; do
    if [[ -e "$item" ]]; then
      timestamp="$(date +%Y-%m-%d_%H-%M-%S)"
      filename="$(basename "$item")"
      target="$trash_dir/$filename.$timestamp"
      mv "$item" "$target"
    else
      echo "Error: $item does not exist"
    fi
  done
}

# 大学 VPN (F5 SSL-VPN) に openconnect で接続する
tvpn() {
  if [[ "$(uname -s)" == "Darwin" ]]; then
    open "https://portal.titech.ac.jp/" >/dev/null 2>&1 &
  else
    xdg-open "https://portal.titech.ac.jp/" >/dev/null 2>&1 &
  fi
  echo 'ポータルで「学内ネットワークアクセス(SSL-VPN)」を開き，'
  echo '開発者ツール → Application → Cookies → MRHSession の Value をコピーしてください．'

  local cookie
  read -rs "cookie?MRHSession の値: "
  echo
  if [[ -z "$cookie" ]]; then
    echo '値が空なので中止しました．'
    return 1
  fi

  (
    while true; do
      sleep 120
      curl -s -o /dev/null -m 10 https://www.noc.cii.isct.ac.jp/
    done
  ) &
  local keeper=$!

  echo "MRHSession=$cookie" | sudo openconnect --protocol=f5 --cookie-on-stdin apm.nap.gsic.titech.ac.jp
  kill "$keeper" 2>/dev/null
}

# GCP の gcloud 設定プロファイル (configurations) を確認・切り替える
gcp-use() {
  if (( $# == 0 )); then
    command gcloud config configurations list
    return 0
  fi
  command gcloud config configurations activate "$1"
}

# zsh-z でマッチしたディレクトリをファイラで開く (fish の zo 相当)
zo() {
  local dir
  if (( $+functions[zshz] )); then
    dir="$(zshz -e "$@")" || return 1
  else
    dir="$(z -e "$@")" || return 1
  fi
  if [[ -z "$dir" ]]; then
    echo "一致するディレクトリが見つかりません" >&2
    return 1
  fi
  if [[ "$(uname -s)" == "Darwin" ]]; then
    open "$dir"
  else
    xdg-open "$dir"
  fi
}

# 個人アカウントで Claude Code を起動する (~/Projects/pfn の中でも)
claude-me() {
  env -u CLAUDE_CONFIG_DIR claude "$@"
}

# PFN 業務アカウントで Claude Code を起動する
claude-pfn() {
  env CLAUDE_CONFIG_DIR="$HOME/.claude-pfn" claude "$@"
}

# vdirsyncer 自動同期付き ikhal ラッパー
ikhal() {
  echo "[ikhal] Google Calendar を同期中..."
  if ! vdirsyncer sync google_calendar; then
    echo "[ikhal] 警告: 事前同期に失敗しました．続行します．"
  fi

  command ikhal "$@"

  echo "[ikhal] Google Calendar に書き戻し中..."
  if ! vdirsyncer sync google_calendar; then
    echo "[ikhal] 警告: 事後同期に失敗しました．"
  fi
}

# Markdown を日本語対応 PDF に変換する (目次・章番号つき)
md2pdf() {
  if (( $# == 0 )); then
    echo "Usage: md2pdf <input.md> [output.pdf]"
    return 1
  fi

  local input="$1"
  if [[ ! -f "$input" ]]; then
    echo "Error: '$input' が見つかりません"
    return 1
  fi

  if (( ! $+commands[pandoc] )); then
    echo "Error: pandoc がインストールされていません"
    return 1
  fi

  local output="${2:-${input:r}.pdf}"
  pandoc "$input" -o "$output" \
    -V documentclass=ltjsarticle \
    -V geometry:margin=25mm \
    --toc --number-sections \
    --syntax-highlighting=tango \
    --pdf-engine=lualatex
}

# 簡易 Markdown -> PDF 変換 (旧関数互換)
md_to_pdf() {
  pandoc "$1" -o "$2" -V documentclass=ltjsarticle --pdf-engine=lualatex
}

# Track CLI 形式のテストをローカル実行 (Python main.py)
pfn-test() {
  local dir="${1:-.}"
  local group="${2:-basic}"
  local in_dir="$dir/test/in/$group"
  local out_dir="$dir/test/out/$group"

  if [[ ! -d "$in_dir" ]]; then
    echo "Error: $in_dir が見つかりません" >&2
    return 1
  fi

  local pass=0 fail=0 f name actual expected
  for f in "$in_dir"/*.in(N); do
    name="${f:t:r}"
    actual="$(python3 "$dir/main.py" < "$f")"
    expected="$(cat "$out_dir/$name.out")"
    if [[ "$actual" == "$expected" ]]; then
      printf '\e[32mPASS\e[0m %s\n' "$name"
      (( pass++ ))
    else
      printf '\e[31mFAIL\e[0m %s\n' "$name"
      diff <(printf '%s\n' "$actual") <(printf '%s\n' "$expected")
      (( fail++ ))
    fi
  done

  echo ""
  echo "Result: $pass passed, $fail failed"
  (( fail == 0 ))
}

# sl 誤爆時のジョーク関数
sl() {
  cowsay "sl command isn't denied"
  eza --icons --color
}

# AtCoder (online-judge-tools / atcoder-cli) 提出用
submit() {
  if (( $+commands[fnm] )); then
    fnm use v20.16.0 >/dev/null 2>&1 || true
  fi
  acc s main.py -- --guess-python-interpreter pypy
}
