-- レイアウト設定コンポーネント
-- Niri 風の無限横スクロール (scrolling) を主軸に，dwindle / master も併用可能にする．

hl.config({
    scrolling = {
        -- ウィンドウ 1 枚でも指定カラム幅を保ち，2 枚目以降が横に並ぶ Niri 本来の操作感にする
        fullscreen_on_one_column = false,
        column_width = 0.6,
        explicit_column_widths = "0.333, 0.5, 0.667, 0.85, 1.0",
        -- 0 = center, 1 = fit, 2 = clamped_center
        focus_fit_method = 1,
        follow_min_visible = 0.4,
        direction = "right",
        wrap_focus = true,
        wrap_swapcol = true,
        -- 注意: follow_focus は 0.56.2 (bool) と 0.57+ (int) で型が変わるため，
        -- 既定値 (有効) のまま省略して両バージョン互換を保つ．
    },

    dwindle = {
        preserve_split = true,
    },

    master = {
        new_status = "master",
    },
})
