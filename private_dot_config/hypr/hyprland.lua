-- Hyprland ネイティブ Lua 設定エントリポイント (Hyprland 0.56.2 / 0.57+ 対応)
-- 各設定を機能ごとの Lua コンポーネントへ分割して管理する．

local home = os.getenv("HOME") or ""
local hypr_dir = home .. "/.config/hypr"

-- 実行時のカレントディレクトリに依存せず require できるよう package.path を補完
package.path = hypr_dir .. "/?.lua;" .. hypr_dir .. "/?/init.lua;" .. package.path

require("lua.theme")
require("lua.env")
require("lua.monitors")
require("lua.workspaces")
require("lua.appearance")
require("lua.animations")
require("lua.layouts")
require("lua.input")
require("lua.rules")
require("lua.steam")
require("lua.keybinds")
require("lua.autostart")
