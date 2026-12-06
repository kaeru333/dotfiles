-- カラーパレットおよび共通プログラム定義コンポーネント
-- ViegPhunt 風ダークグラスモーフィズム × Catppuccin Mocha/Frappé パレット

local M = {}

local home = os.getenv("HOME") or ""

M.home = home
M.hypr_dir = home .. "/.config/hypr"
M.scripts_dir = M.hypr_dir .. "/scripts"

-- 共通カラーパレット (RRGGBB)
M.colors = {
    bg = "1e1e2e",
    mantle = "181825",
    crust = "11111b",
    surface0 = "313244",
    surface1 = "45475a",
    surface2 = "585b70",
    text = "cdd6f4",
    subtext0 = "a6adc8",
    mauve = "cba6f7",
    pink = "f5c2e7",
    blue = "89b4fa",
    sapphire = "74c7ec",
    teal = "94e2d5",
    green = "a6e3a1",
    yellow = "f9e2af",
    peach = "fab387",
    red = "f38ba8",
    gray = "45475a",
}

--- RRGGBB とアルファ値 (2 桁 16 進数) から rgba(...) 文字列を生成する
---@param hex string
---@param alpha? string
---@return string
function M.rgba(hex, alpha)
    return string.format("rgba(%s%s)", hex, alpha or "ff")
end

-- 主要キー・アプリケーション定義
M.mainMod = "ALT"

M.programs = {
    terminal = "ghostty",
    browser = "google-chrome-stable",
    file_manager = "dolphin",
    menu = M.scripts_dir .. "/app_launcher.sh",
    run_menu = "rofi -show run",
    lock = M.scripts_dir .. "/lock.sh",
}

return M
