#!/usr/bin/env bash
# Catppuccin Mocha ダークテーマを独立適用して pavucontrol を起動するラッパー．
# グローバルの ~/.config/gtk-4.0 には触れずに pavucontrol のみダーク化する．

set -euo pipefail

export XDG_CONFIG_HOME="$HOME/.config/pavucontrol-catppuccin"
export GTK_THEME="Adwaita:dark"

exec pavucontrol "$@"
