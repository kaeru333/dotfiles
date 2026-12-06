-- Steam および Gamescope の安定化専用コンポーネント
-- XWayland CEF ポップアップ消失防止・サブウィンドウの自動フローティング・
-- ゲーム実行中のアイドル抑止 / Direct Scanout / 低遅延ティアリングを提供する．

-- 1. Steam の空タイトル補助ウィンドウ (ドロップダウン・コンテキストメニュー) の消失/ちらつき対策
hl.window_rule({
    name = "steam-popup-focus",
    match = {
        class = "^steam$",
        title = "^$",
    },
    stay_focused = true,
    min_size = { 1, 1 },
})

-- 2. Steam サブウィンドウ (フレンドリスト・設定・チャット・Remote Play 招待等) が
-- Scrolling レイアウトのカラムに巻き込まれないよう Lua イベントで自動フローティング化
local function float_steam_subwindow(win)
    if win == nil then
        return
    end
    if win.class ~= "steam" then
        return
    end
    if win.title == "Steam" or win.title == "" then
        return
    end
    if not win.floating then
        hl.dispatch(hl.dsp.window.float({
            window = "address:" .. win.address,
            action = "enable",
        }))
    end
end

hl.on("window.open", float_steam_subwindow)
hl.on("window.title", float_steam_subwindow)

-- 3. Steam ゲーム本体 (steam_app_*) の最適化ルール
-- Direct Scanout (render.direct_scanout = 2) 用の content = "game" と
-- コントローラー操作中に hypridle の画面ロック/DPMS が割り込む事故を防ぐ idle_inhibit = "always"
hl.window_rule({
    name = "steam-games-optimize",
    match = { class = "^steam_app_.*$" },
    content = "game",
    immediate = true,
    no_blur = true,
    no_shadow = true,
    no_anim = true,
    opaque = true,
    idle_inhibit = "always",
})

-- 4. Gamescope セッションの最適化ルール
hl.window_rule({
    name = "gamescope-optimize",
    match = { class = "^gamescope$" },
    content = "game",
    immediate = true,
    no_blur = true,
    no_shadow = true,
    no_anim = true,
    opaque = true,
    idle_inhibit = "always",
})
