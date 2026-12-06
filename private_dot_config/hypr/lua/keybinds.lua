-- キーバインド・サブマップ・Niri 風 Scrolling 操作コンポーネント
-- 注意: Lua コールバックはコンポジタのイベントループで同期実行されるため，
-- 外部コマンド起動には必ず hl.dsp.exec_cmd(...) を使用し，io.popen や sleep は使わないこと．

local theme = require("lua.theme")
local mod = theme.mainMod
local prog = theme.programs
local scripts = theme.scripts_dir

--- アクティブワークスペースが scrolling レイアウトか判定する
---@return boolean
local function is_scrolling()
    local ws = hl.get_active_workspace()
    if ws ~= nil and ws.tiled_layout == "scrolling" then
        return true
    end
    local layout = hl.get_config("general.layout")
    return layout == "scrolling"
end

--- サブマップ内でディスパッチャを実行して直ちに reset へ戻すヘルパー
---@param dispatcher any
---@return function
local function with_reset(dispatcher)
    return function()
        hl.dispatch(dispatcher)
        hl.dispatch(hl.dsp.submap("reset"))
    end
end

-- ============================================================================
--  基本アプリケーション・ウィンドウ操作 (既存バインド完全維持)
-- ============================================================================

hl.bind(mod .. " + RETURN", hl.dsp.exec_cmd(prog.terminal))
hl.bind(mod .. " + SHIFT + RETURN", hl.dsp.exec_cmd(prog.browser))
hl.bind(mod .. " + SHIFT + Q", hl.dsp.window.close())
hl.bind(mod .. " + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
-- 画面ロック (Alt+Shift+L) / 設定リロード (Alt+Shift+R / Ctrl+Alt+R)
hl.bind(mod .. " + SHIFT + L", hl.dsp.exec_cmd(prog.lock))
hl.bind(mod .. " + SHIFT + R", hl.dsp.exec_cmd("hyprctl reload"))
hl.bind("CTRL + " .. mod .. " + R", hl.dsp.exec_cmd("hyprctl reload"))
hl.bind(mod .. " + SHIFT + S", hl.dsp.exec_cmd("screenshot"))
hl.bind(mod .. " + SHIFT + P", hl.dsp.exec_cmd("hyprpicker"))
hl.bind(mod .. " + Period", hl.dsp.exec_cmd("rofimoji --action type copy"))
hl.bind(mod .. " + SHIFT + T", hl.dsp.exec_cmd(scripts .. "/toggle_workspaces.sh"))
-- 配色モード (ライト/ダーク) を ghostty ・foot ・neovim ・herdr ・waybar でまとめて切替
hl.bind(mod .. " + SHIFT + N", hl.dsp.exec_cmd(theme.home .. "/.local/bin/theme-toggle toggle"))

hl.bind(mod .. " + E", hl.dsp.exec_cmd(prog.file_manager))
hl.bind(mod .. " + V", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + SHIFT + V", hl.dsp.exec_cmd(scripts .. "/cliphist_paste.sh"))
hl.bind(mod .. " + SHIFT + D", hl.dsp.exec_cmd(scripts .. "/dict_popup.sh"))
hl.bind(mod .. " + D", hl.dsp.exec_cmd(prog.menu))
hl.bind(mod .. " + space", hl.dsp.exec_cmd(prog.menu))
hl.bind(mod .. " + SHIFT + J", hl.dsp.layout("togglesplit"))

-- カーソル位置補助 (ズームトグル / 可視化オーバーレイ)
hl.bind(mod .. " + Z", hl.dsp.exec_cmd(scripts .. "/toggle_cursor_zoom.sh"))
hl.bind(mod .. " + slash", hl.dsp.exec_cmd("python " .. scripts .. "/find_cursor.py"))

-- ============================================================================
--  Niri 風 Scrolling レイアウト操作 & レイアウト即時トグル
-- ============================================================================

-- 左右フォーカス移動: scrolling 中はカラム追従フォーカス，それ以外は通常フォーカス
hl.bind(mod .. " + h", function()
    if is_scrolling() then
        hl.dispatch(hl.dsp.layout("focus l"))
    else
        hl.dispatch(hl.dsp.focus({ direction = "left" }))
    end
end)

hl.bind(mod .. " + l", function()
    if is_scrolling() then
        hl.dispatch(hl.dsp.layout("focus r"))
    else
        hl.dispatch(hl.dsp.focus({ direction = "right" }))
    end
end)

hl.bind(mod .. " + k", hl.dsp.focus({ direction = "up" }))
hl.bind(mod .. " + j", hl.dsp.focus({ direction = "down" }))

-- カラム / ウィンドウ左右入れ替え (Alt+Shift+[ / ]，左は Alt+Shift+h も維持; Alt+Shift+L は画面ロック)
local function move_or_swap_left()
    if is_scrolling() then
        hl.dispatch(hl.dsp.layout("swapcol l"))
    else
        hl.dispatch(hl.dsp.window.move({ direction = "left" }))
    end
end

local function move_or_swap_right()
    if is_scrolling() then
        hl.dispatch(hl.dsp.layout("swapcol r"))
    else
        hl.dispatch(hl.dsp.window.move({ direction = "right" }))
    end
end

hl.bind(mod .. " + SHIFT + h", move_or_swap_left)
hl.bind(mod .. " + SHIFT + bracketleft", move_or_swap_left)
hl.bind(mod .. " + SHIFT + bracketright", move_or_swap_right)

hl.bind(mod .. " + SHIFT + k", hl.dsp.window.move({ direction = "up" }))
hl.bind(mod .. " + SHIFT + j", hl.dsp.window.move({ direction = "down" }))

-- テープのカラム単位スクロール ([ / ]) とマウスホイール横スクロール
hl.bind(mod .. " + bracketleft", hl.dsp.layout("move -col"))
hl.bind(mod .. " + bracketright", hl.dsp.layout("move +col"))
hl.bind(mod .. " + SHIFT + mouse_up", hl.dsp.layout("move -250"))
hl.bind(mod .. " + SHIFT + mouse_down", hl.dsp.layout("move +250"))

-- カラム幅変更ヘルパー: pseudo (擬似タイル) が有効だと縦も連動縮小してしまうため，
-- リサイズ時に必ず pseudo を無効化してから横幅のみ変更する．
local function col_resize(arg)
    return function()
        hl.dispatch(hl.dsp.window.pseudo({ action = "disable" }))
        hl.dispatch(hl.dsp.layout("colresize " .. arg))
    end
end

-- カラム幅プリセット巡回 (Alt++ = Alt+Shift+= / Alt+KP_Add，逆順は Alt+_ / Alt+KP_Subtract)
-- 微調整は Alt+= (+10%) / Alt+- (-10%)
hl.bind(mod .. " + SHIFT + equal", col_resize("+conf"))
hl.bind(mod .. " + KP_Add", col_resize("+conf"))
hl.bind(mod .. " + SHIFT + minus", col_resize("-conf"))
hl.bind(mod .. " + KP_Subtract", col_resize("-conf"))
hl.bind(mod .. " + minus", col_resize("-0.1"))
hl.bind(mod .. " + equal", col_resize("+0.1"))

-- 現在のカラムを画面中央へセンタリング
hl.bind(mod .. " + C", hl.dsp.layout("center"))

-- レイアウト即時トグル (Alt+\ : scrolling ⇄ dwindle)
hl.bind(mod .. " + backslash", function()
    local cur = hl.get_config("general.layout")
    local next_layout = (cur == "scrolling") and "dwindle" or "scrolling"
    hl.config({ general = { layout = next_layout } })
    local label = (next_layout == "scrolling")
        and "Layout: Scrolling (Niri style)"
        or "Layout: Dwindle"
    hl.notification.create({
        text = label,
        timeout = 2200,
        color = theme.rgba(theme.colors.mauve, "ee"),
    })
end)

-- ============================================================================
--  音楽ビジュアライザ Deck・壁紙ピッカー・キーバインド一覧ヒント
-- ============================================================================

hl.bind(mod .. " + U", hl.dsp.exec_cmd(scripts .. "/music_deck.sh toggle"))
hl.bind(mod .. " + SHIFT + W", hl.dsp.exec_cmd(scripts .. "/wallpaper_picker.sh"))
hl.bind(mod .. " + F1", hl.dsp.exec_cmd(scripts .. "/key_hints.sh"))
hl.bind(mod .. " + SHIFT + slash", hl.dsp.exec_cmd(scripts .. "/key_hints.sh"))

-- ============================================================================
--  サブマップ: workspace_mode (Alt+W) および monitor_mode (Alt+W -> M)
-- ============================================================================

hl.bind(mod .. " + W", hl.dsp.submap("workspace_mode"))

local named_workspaces = {
    S = "name:shell",
    T = "name:term",
    W = "name:web",
    B = "name:BG",
    A = "name:AI",
    C = "name:chat",
    V = "name:vscode",
    G = "name:kaggle",
}

hl.define_submap("workspace_mode", function()
    -- 数字キー 1..10 (0 は 10 にマップ)
    for i = 1, 10 do
        local key = tostring(i % 10)
        hl.bind(key, with_reset(hl.dsp.focus({ workspace = i })))
        hl.bind("SHIFT + " .. key, with_reset(hl.dsp.window.move({ workspace = i })))
    end

    -- 名前付きワークスペース
    for key, ws in pairs(named_workspaces) do
        hl.bind(key, with_reset(hl.dsp.focus({ workspace = ws })))
        hl.bind("SHIFT + " .. key, with_reset(hl.dsp.window.move({ workspace = ws })))
    end

    -- フルスクリーン・方向移動
    hl.bind("F", with_reset(hl.dsp.window.fullscreen({ mode = "fullscreen" })))
    hl.bind("H", with_reset(hl.dsp.focus({ direction = "left" })))
    hl.bind("L", with_reset(hl.dsp.focus({ direction = "right" })))
    hl.bind("J", with_reset(hl.dsp.focus({ direction = "down" })))
    hl.bind("K", with_reset(hl.dsp.focus({ direction = "up" })))

    hl.bind("SHIFT + H", with_reset(hl.dsp.window.move({ direction = "left" })))
    hl.bind("SHIFT + L", with_reset(hl.dsp.window.move({ direction = "right" })))
    hl.bind("SHIFT + J", with_reset(hl.dsp.window.move({ direction = "down" })))
    hl.bind("SHIFT + K", with_reset(hl.dsp.window.move({ direction = "up" })))

    -- モニターモード切替サブマップへ遷移
    hl.bind("M", hl.dsp.submap("monitor_mode"))

    hl.bind("Escape", hl.dsp.submap("reset"))
end)

hl.define_submap("monitor_mode", function()
    hl.bind("1", with_reset(hl.dsp.exec_cmd(scripts .. "/monitor_mode.sh 1")))
    hl.bind("2", with_reset(hl.dsp.exec_cmd(scripts .. "/monitor_mode.sh 2")))
    hl.bind("3", with_reset(hl.dsp.exec_cmd(scripts .. "/monitor_mode.sh 3")))
    hl.bind("S", with_reset(hl.dsp.exec_cmd(scripts .. "/monitor_mode.sh status")))
    hl.bind("Escape", hl.dsp.submap("reset"))
end)

-- ============================================================================
--  マウス・メディア・輝度・蓋スイッチ
-- ============================================================================

hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { locked = true, repeating = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd(scripts .. "/audio_mute.sh"), { locked = true })
-- グローバルミュート切替 (どのアプリ・ウィンドウ上でも有効)
hl.bind(mod .. " + m", hl.dsp.exec_cmd(scripts .. "/audio_mute.sh"), { locked = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl s 10%+"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl s 10%-"), { locked = true, repeating = true })

hl.bind("XF86AudioNext", hl.dsp.exec_cmd(scripts .. "/media_ctl.sh next"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd(scripts .. "/media_ctl.sh play-pause"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd(scripts .. "/media_ctl.sh play-pause"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd(scripts .. "/media_ctl.sh previous"), { locked = true })

-- 蓋スイッチ: on/off どちらのイベントでも lid.sh 側で実際の蓋状態を読み取って判定
hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd(scripts .. "/lid.sh"), { locked = true })
hl.bind("switch:off:Lid Switch", hl.dsp.exec_cmd(scripts .. "/lid.sh"), { locked = true })
