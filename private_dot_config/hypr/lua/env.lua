-- 環境変数設定コンポーネント

-- カーソルテーマ・サイズ (Catppuccin Macchiato Green)
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("XCURSOR_THEME", "catppuccin-macchiato-green-cursors")
hl.env("HYPRCURSOR_THEME", "catppuccin-macchiato-green-cursors")

-- fcitx5 日本語入力メソッド
hl.env("GTK_IM_MODULE", "fcitx")
hl.env("QT_IM_MODULE", "fcitx")
hl.env("XMODIFIERS", "@im=fcitx")
