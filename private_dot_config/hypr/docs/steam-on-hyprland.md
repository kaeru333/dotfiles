# Hyprland 上で Steam を安定動作させるための調査と設定ガイド

本ドキュメントは，ThinkBook 16 (AMD Ryzen Barcelo / Radeon Vega iGPU，EndeavourOS，Hyprland 0.56.2) の実機ログと構成を分析し，KDE Plasma と同等以上に Steam を安定動作させるための原因と対策をまとめたものである．

---

## 1. 実機ログから判明した 5 つの不安定要因

実機の `~/.local/share/Steam/logs/console-linux.txt`，`streaming_log.txt`，および `localconfig.vdf` を確認したところ，以下の 5 点が KDE Plasma との差および不安定化の原因として特定された．

1. **Steam クライアント (XWayland CEF) のドロップダウン消失・レイアウト巻き込み**
   - Steam は右クリックメニューやドロップダウンを空タイトルの XWayland override-redirect ウィンドウ (`class = "steam"`, `title = ""`) として生成する．
   - KDE KWin は X11 補助ウィンドウ向けのフォーカス補正を内蔵しているが，Hyprland 側で明示ルールが無いとフォーカスが外れてメニューが即閉じる・ちらつく現象が起きる．
   - さらに `scrolling` / `dwindle` レイアウトでは，フレンドリストやチャット・Remote Play 招待ダイアログまでタイル化されて操作性が崩れる．
2. **`localconfig.vdf` の 4K ハードコードと `LD_PRELOAD` 二重注入**
   - Unrailed (AppID `1016920`) の起動オプションに `gamescope -W 3840 -H 2160 -w 3840 -h 1080 -f -- %command%` が固定記述されていた．
   - ノート内蔵画面 (`eDP-1`: `1920x1200@60Hz`) でそのまま起動すると解像度・アスペクト比不整合と AMD Vega iGPU 過負荷を引き起こし，実際に `console-linux.txt` にも `[gamescope] Restarting Xwayland` および `XIO: fatal IO error 4` が記録されていた．
   - また Steam の `LD_PRELOAD` (`gameoverlayrenderer.so`) が Gamescope 本体プロセスに注入される警告 (`wrong ELF class: ELFCLASS32`) も記録されており，長時間プレイ時のスタッター要因となる．
3. **ゲームパッド操作中・Remote Play 中の `hypridle` 割り込み**
   - キーボード・マウスを使わずコントローラーで遊んでいると，`hypridle` の無操作 10 分ロック (`hyprlock`) や 15 分画面消灯 (`dpms off`) が発火し，Wayland コンポジタのフレーム供給停止からゲームや Remote Play が切断される．
   - 実際に `streaming_log.txt` で `k_EStreamFrameResultDroppedReset` の連続ドロップが確認されている．
4. **フルスクリーン時の Direct Scanout / ティアリング未最適化**
   - 従来の設定では `general.allow_tearing = false` かつ `render.direct_scanout` 未設定だったため，フルスクリーンゲームでもコンポジタ経由の強制 VSync が挟まり，`GetVSyncParametersIfAvailable() failed` や入力遅延の一因になっていた．
5. **グラフィックス・ポータル周辺の更新待機パッケージ**
   - `pacman` に `hyprland 0.56.2 -> 0.57.2`，`xdg-desktop-portal-hyprland 1.4.1 -> 1.5.0`，`gamescope 3.16.29 -> 3.17.0`，`mesa` / `vulkan-radeon` `26.2.3 -> 26.3.1` の更新が溜まっている．また `gamemode` が未導入である．

---

## 2. 今回 Hyprland 側に適用済みの対策

以下の設定を [lua/steam.lua](file:///home/yoshimi/.config/hypr/lua/steam.lua) および [lua/appearance.lua](file:///home/yoshimi/.config/hypr/lua/appearance.lua) に組み込み済みである．

| 項目 | 設定内容 | 効果 |
|---|---|---|
| Steam メニュー修正 | `class = "^steam$"`, `title = "^$"` に `stay_focused = true`, `min_size = { 1, 1 }` | ドロップダウンや右クリックメニューの即閉じ・ちらつき解消 |
| サブウィンドウ自動 Float | `hl.on("window.open")` / `window.title` でメイン以外の Steam 窓を自動フローティング化 | Friends / Chat / Remote Play 窓が Scrolling カラムを壊さない |
| アイドル抑止 | `^steam_app_.*$` と `^gamescope$` に `idle_inhibit = "always"` | コントローラー操作中・Remote Play 中にロックや DPMS が割り込まない |
| Direct Scanout | `render.direct_scanout = 2` + `content = "game"` | ゲームのフルスクリーン時のみコンポジタをバイパスして低負荷・高安定化 |
| 低遅延ティアリング | `general.allow_tearing = true` + ゲームに `immediate = true` | 強制 VSync 詰まりを解消 (通常デスクトップへは影響なし) |
| 装飾カット | ゲーム・Gamescope に `no_blur`, `no_shadow`, `no_anim`, `opaque = true` | Vega iGPU のコンポジット負荷を削減 |
| スマート起動ラッパー | [steam-gamescope](file:///home/yoshimi/.local/bin/steam-gamescope) を新規作成 | モニター解像度自動検出・4K 時 FSR 適用・`LD_PRELOAD` 隔離 |

---

## 3. ユーザー側で実施する推奨手順 (3 ステップ)

### 手順 1: Steam クライアント内設定を 1 箇所 ON にする
Steam を開き，**Steam → 設定 (Settings) → インターフェイス (Interface)** から以下を有効化する:
- **コンテキストメニューのフォーカス互換モードを有効にする** (`Enable context menu focus compatibility mode`)

### 手順 2: ゲームの起動オプションを `steam-gamescope` へ切り替える
Steam のゲーム右クリック → **プロパティ → 一般 → 起動オプション** を以下へ変更する:

```bash
steam-gamescope -- %command%
```

- ノート内蔵画面 (`1920x1200`) でも 4K 外部モニター (`3840x2160`) でも解像度を自動追従する．
- 4K でネイティブ描画したいタイトルだけ `STEAM_GS_NATIVE=1 steam-gamescope -- %command%` にできる．

### 手順 3: パッケージ一括更新 + `gamemode` 導入 (要 `sudo`)
端末で以下を実行し，Hyprland 0.57.2・Gamescope 3.17・Mesa 26.3.1・ポータル 1.5.0 へ最新化する（`hyprland.lua` 移行済みのため，0.57 への更新もそのまま安全に起動する）:

```bash
sudo pacman -Syu gamemode lib32-gamemode mangohud lib32-mangohud
```
