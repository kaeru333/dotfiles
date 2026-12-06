-- アニメーション設定コンポーネント
-- ViegPhunt 風の弾むベジェ曲線と Hyprland スプリング曲線を組み合わせ，
-- Scrolling レイアウトでの横移動も滑らかに見せる．

hl.config({
    animations = {
        enabled = true,
    },
})

-- ベジェ曲線
hl.curve("overshot", { type = "bezier", points = { { 0.13, 0.99 }, { 0.29, 1.05 } } })
hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1.0 }, { 0.32, 1.0 } } })
hl.curve("smooth", { type = "bezier", points = { { 0.25, 0.1 }, { 0.25, 1.0 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1.0 } } })
hl.curve("linear", { type = "bezier", points = { { 0.0, 0.0 }, { 1.0, 1.0 } } })
hl.curve("quick", { type = "bezier", points = { { 0.15, 0.0 }, { 0.1, 1.0 } } })

-- スプリング曲線
hl.curve("snappy", { type = "spring", mass = 1, stiffness = 260, dampening = 26 })

-- 各種アニメーション定義
hl.animation({ leaf = "global", enabled = true, speed = 8, bezier = "easeOutQuint" })
hl.animation({ leaf = "border", enabled = true, speed = 4.5, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows", enabled = true, speed = 4.8, spring = "snappy" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 4.2, bezier = "overshot", style = "popin 85%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2.8, bezier = "smooth", style = "popin 87%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 4.5, spring = "snappy" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 2.0, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.8, bezier = "almostLinear" })
hl.animation({ leaf = "fade", enabled = true, speed = 3.0, bezier = "quick" })
hl.animation({ leaf = "layers", enabled = true, speed = 4.0, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 3.8, bezier = "overshot", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 2.0, bezier = "smooth", style = "fade" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 1.8, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.5, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 4.0, bezier = "overshot", style = "slide" })
hl.animation({ leaf = "workspacesIn", enabled = true, speed = 3.6, bezier = "overshot", style = "slide" })
hl.animation({ leaf = "workspacesOut", enabled = true, speed = 3.6, bezier = "smooth", style = "slide" })
hl.animation({ leaf = "zoomFactor", enabled = true, speed = 6.0, bezier = "quick" })
