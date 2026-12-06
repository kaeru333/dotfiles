-- 外観・グラスモーフィズム・レンダリング設定コンポーネント
-- ViegPhunt の Arch Hyprland Rice Showcase をベースに Catppuccin Mocha の質感へ調整．

local theme = require("lua.theme")
local c = theme.colors

hl.config({
    general = {
        gaps_in = 4,
        gaps_out = 8,
        border_size = 2,

        col = {
            active_border = {
                colors = {
                    theme.rgba(c.mauve, "ee"),
                    theme.rgba(c.pink, "ee"),
                    theme.rgba(c.blue, "ee"),
                },
                angle = 45,
            },
            inactive_border = theme.rgba(c.gray, "aa"),
        },

        resize_on_border = true,
        -- Steam ゲーム等で immediate ルールを有効化するため許可 (通常デスクトップへ影響なし)
        allow_tearing = true,
        -- Niri 風の無限横スクロールレイアウトをデフォルト採用 (Alt+\ で dwindle と即時切替可能)
        layout = "scrolling",
    },

    decoration = {
        rounding = 12,
        rounding_power = 2,

        active_opacity = 1.0,
        inactive_opacity = 0.96,
        fullscreen_opacity = 1.0,

        shadow = {
            enabled = true,
            range = 18,
            render_power = 3,
            color = theme.rgba(c.crust, "aa"),
        },

        blur = {
            enabled = true,
            size = 6,
            passes = 3,
            new_optimizations = true,
            ignore_opacity = true,
            vibrancy = 0.20,
            popups = true,
        },
    },

    render = {
        -- 2 = content="game" のフルスクリーンウィンドウのみ自動で Direct Scanout
        direct_scanout = 2,
    },

    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo = true,
        -- ロック画面 (hyprlock) 異常終了時にセッションが固まる事故を防ぐ必須設定
        allow_session_lock_restore = true,
        key_press_enables_dpms = true,
        mouse_move_enables_dpms = true,
    },

    xwayland = {
        force_zero_scaling = true,
    },
})

-- レイヤーサーフェスのすりガラス演出
hl.layer_rule({
    name = "blur-waybar",
    match = { namespace = "^waybar$" },
    blur = true,
    ignore_alpha = 0.25,
})

hl.layer_rule({
    name = "blur-rofi",
    match = { namespace = "^rofi$" },
    blur = true,
    ignore_alpha = 0.30,
})

hl.layer_rule({
    name = "blur-dunst",
    match = { namespace = "^notifications$" },
    blur = true,
    ignore_alpha = 0.25,
})

hl.layer_rule({
    name = "blur-wlogout",
    match = { namespace = "^logout_dialog$" },
    blur = true,
    ignore_alpha = 0.20,
})

hl.layer_rule({
    name = "blur-audio-popup",
    match = { namespace = "^audio-popup$" },
    blur = true,
    ignore_alpha = 0.30,
})

hl.layer_rule({
    name = "blur-calendar-popup",
    match = { namespace = "^calendar-popup$" },
    blur = true,
    ignore_alpha = 0.30,
})
