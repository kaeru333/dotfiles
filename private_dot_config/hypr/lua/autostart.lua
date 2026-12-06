-- 自動起動 (Autostart) コンポーネント
-- hl.on("hyprland.start", ...) は起動時に 1 度だけ実行され，reload 時は再実行されない．

local theme = require("lua.theme")
local scripts = theme.scripts_dir

hl.on("hyprland.start", function()
    -- 起動時セーフティネット: 有効モニターが 0 枚の場合に eDP-1 を強制有効化
    hl.exec_cmd(scripts .. "/ensure_display.sh")

    -- 常駐プロセスは systemd ユーザーユニットで冪等に起動・監視
    hl.exec_cmd(
        "systemctl --user import-environment WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP; "
            .. "systemctl --user reset-failed; "
            .. "systemctl --user start hyprland-session.target waybar.service hyprpaper.service dunst.service "
            .. "cliphist-text.service cliphist-image.service hypridle.service plasma-polkit-agent.service"
    )

    -- 監視スクリプトは旧インスタンスを確実に置き換えるため restart で起動
    hl.exec_cmd("systemctl --user restart hypr-monitor-watch.service hypr-memory-watch.service")

    -- 日本語入力メソッド
    hl.exec_cmd("fcitx5 -d")

    -- Typeless は二重起動防止ラッパー経由で起動
    hl.exec_cmd(theme.home .. "/.local/bin/typeless-launch --silent")

    -- KDE Connect
    hl.exec_cmd("/usr/lib/kdeconnectd")
    hl.exec_cmd("/usr/bin/indicator-kdeconnect")
end)
