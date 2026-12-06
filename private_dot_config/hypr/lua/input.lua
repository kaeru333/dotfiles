-- 入力デバイスおよびジェスチャー設定コンポーネント

hl.config({
    input = {
        kb_layout = "us",
        kb_variant = "",
        kb_model = "",
        kb_options = "",
        kb_rules = "",

        follow_mouse = 1,
        sensitivity = -0.5,

        touchpad = {
            natural_scroll = false,
        },
    },
})

-- 3 本指水平スワイプでワークスペース切替
hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace",
})

-- デバイス固有設定
hl.device({
    name = "epic-mouse-v1",
    sensitivity = -0.5,
})
