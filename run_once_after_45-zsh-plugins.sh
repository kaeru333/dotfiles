#!/bin/bash
# zsh プラグイン (zsh-abbr / zsh-z / zsh-syntax-highlighting) を clone する．
# Linux / macOS 共通．zsh 導入後に 1 度だけ実行される．
set -euo pipefail

if ! command -v zsh >/dev/null 2>&1; then
  echo "zsh が未導入のため zsh プラグインのセットアップをスキップします"
  exit 0
fi

if ! command -v git >/dev/null 2>&1; then
  echo "git が未導入のため zsh プラグインのセットアップをスキップします"
  exit 0
fi

PLUGINS_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/zsh/plugins"
mkdir -p "$PLUGINS_DIR"

if [ ! -d "$PLUGINS_DIR/zsh-abbr" ]; then
  echo "==> zsh-abbr を clone します (submodule 含む)"
  git clone --depth 1 --recurse-submodules --shallow-submodules \
    https://github.com/olets/zsh-abbr.git "$PLUGINS_DIR/zsh-abbr" \
    || echo "WARN: zsh-abbr の導入で問題が発生しました"
fi

if [ ! -d "$PLUGINS_DIR/zsh-z" ]; then
  echo "==> zsh-z を clone します"
  git clone --depth 1 \
    https://github.com/agkozak/zsh-z.git "$PLUGINS_DIR/zsh-z" \
    || echo "WARN: zsh-z の導入で問題が発生しました"
fi

if [ ! -d "$PLUGINS_DIR/zsh-syntax-highlighting" ]; then
  echo "==> zsh-syntax-highlighting を clone します"
  git clone --depth 1 \
    https://github.com/zsh-users/zsh-syntax-highlighting.git "$PLUGINS_DIR/zsh-syntax-highlighting" \
    || echo "WARN: zsh-syntax-highlighting の導入で問題が発生しました"
fi
