-- ウィンドウルール設定コンポーネント
-- 既存アプリの挙動を完全維持しつつ，Music Deck や Scrolling 初期幅を追加する．

-- 全アプリの最大化リクエストを抑制
hl.window_rule({
    name = "suppress-maximize-events",
    match = { class = ".*" },
    suppress_event = "maximize",
})

-- XWayland ドラッグ時の不可視ウィンドウへのフォーカス奪取を防止
hl.window_rule({
    name = "fix-xwayland-drags",
    match = {
        class = "^$",
        title = "^$",
        xwayland = true,
        float = true,
        fullscreen = false,
        pin = false,
    },
    no_focus = true,
})

-- Line ランチャー
hl.window_rule({
    name = "line-launcher-nofocus",
    match = { class = "LineLauncher" },
    no_focus = true,
})

-- 英語辞書ポップアップ (dict_popup.sh の ghostty 端末) を中央フローティング表示
hl.window_rule({
    name = "dict-popup-float",
    match = { class = "^com\\.yoshimi\\.dict_popup$" },
    float = true,
    size = { "monitor_w * 0.5", "monitor_h * 0.6" },
    center = true,
})

-- Typeless の録音ステータスバー (透明ウィンドウ) にぼかし・枠・影やフォーカス奪取を起こさない
hl.window_rule({
    name = "typeless-floating-bar",
    match = { class = "^Typeless-floating-bar$" },
    float = true,
    pin = true,
    no_blur = true,
    no_shadow = true,
    no_dim = true,
    border_size = 0,
    no_focus = true,
})

-- フローティング音楽プレイヤー＆スペクトラムビジュアライザ Deck
hl.window_rule({
    name = "music-deck-float",
    match = { class = "^com\\.yoshimi\\.music_deck$" },
    float = true,
    size = { 760, 440 },
    center = true,
})

-- キーバインドヒントウィンドウ
hl.window_rule({
    name = "keyhints-float",
    match = { class = "^com\\.yoshimi\\.keyhints$" },
    float = true,
    size = { 780, 560 },
    center = true,
})

-- 音量ミキサー (pavucontrol) はフローティングで快適に操作
hl.window_rule({
    name = "pavucontrol-float",
    match = { class = "^(org\\.pulseaudio\\.pavucontrol|pavucontrol)$" },
    float = true,
    size = { 820, 540 },
    center = true,
})

-- Scrolling レイアウトでの快適な初期カラム幅
hl.window_rule({
    name = "scrolling-width-browsers",
    match = { class = "^(google-chrome|firefox|vivaldi-stable|Brave-browser)$" },
    scrolling_width = 0.667,
})

hl.window_rule({
    name = "scrolling-width-terminals",
    match = { class = "^(com\\.mitchellh\\.ghostty|foot)$" },
    scrolling_width = 0.5,
})
