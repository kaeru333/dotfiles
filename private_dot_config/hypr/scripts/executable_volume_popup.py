#!/usr/bin/env python3
"""Waybar 音量ピル直上に表示するグラスモーフィズム Audio Control Center ポップオーバー．

Hyprland 上で GTK3 + gtk-layer-shell を用いて Catppuccin Mocha 調のすりガラス
ポップオーバーを描画し，pactl (PipeWire / PulseAudio) 経由で以下を即時操作できる:
  - 出力マスター音量の変更・ミュート切替
  - 出力デバイス (Bluetooth / 内蔵スピーカー / HDMI 等) のワンクリック切替
  - 再生中アプリごとの個別音量・個別ミュート
  - マイク入力音量・ミュート・入力デバイス切替
  - ヘッダーの「詳細」ボタンからダークテーマ適用済み pavucontrol を起動
"""

from __future__ import annotations

import atexit
import json
import os
import signal
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import cairo
import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, GLib, Gtk, GtkLayerShell  # ty: ignore[missing-module-member]

CARD_WIDTH = 420
MARGIN_BOTTOM = 48
MARGIN_EDGE = 16
REFRESH_INTERVAL_MS = 1200
SLIDER_DEBOUNCE_MS = 35

PAVUCONTROL_DARK_SCRIPT = (
    Path.home() / ".config" / "hypr" / "scripts" / "pavucontrol_dark.sh"
)
RUNTIME_DIR = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
PID_FILE = RUNTIME_DIR / "volume_popup.pid"
CALENDAR_PID_FILE = RUNTIME_DIR / "calendar_popup.pid"

GTK_CSS = """
window,
window.background {
    background-color: transparent;
}

#popup-card {
    background-color: rgba(30, 30, 46, 0.88);
    border: 2px solid #cba6f7;
    border-radius: 18px;
    padding: 16px;
    color: #cdd6f4;
    font-family: "CodeNewRoman Nerd Font", "Noto Sans", sans-serif;
    font-size: 13px;
}

.header-title {
    color: #cdd6f4;
    font-size: 15px;
    font-weight: 700;
}

.header-badge {
    background-color: rgba(203, 166, 247, 0.16);
    color: #cba6f7;
    border: 1px solid rgba(203, 166, 247, 0.35);
    border-radius: 99px;
    padding: 2px 9px;
    font-size: 11px;
    font-weight: 600;
}

.mixer-btn {
    background-color: rgba(49, 50, 68, 0.85);
    color: #cdd6f4;
    border: 1px solid rgba(180, 190, 254, 0.25);
    border-radius: 99px;
    padding: 4px 12px;
    font-size: 12px;
    font-weight: 600;
    min-height: 24px;
    box-shadow: none;
    background-image: none;
}

.mixer-btn:hover {
    background-color: rgba(203, 166, 247, 0.22);
    border-color: #f5c2e7;
    color: #f5c2e7;
}

.section-card {
    background-color: rgba(24, 24, 37, 0.68);
    border: 1px solid rgba(69, 71, 90, 0.65);
    border-radius: 14px;
    padding: 11px 13px;
}

.section-title {
    color: #a6adc8;
    font-size: 11px;
    font-weight: 700;
}

.section-sub {
    color: #89b4fa;
    font-size: 11px;
    font-weight: 600;
}

.mute-btn {
    background-color: rgba(49, 50, 68, 0.90);
    color: #cba6f7;
    border: 1px solid rgba(203, 166, 247, 0.35);
    border-radius: 10px;
    min-width: 34px;
    min-height: 30px;
    padding: 0 8px;
    font-size: 15px;
    box-shadow: none;
    background-image: none;
}

.mute-btn:hover {
    background-color: rgba(69, 71, 90, 0.95);
    border-color: #f5c2e7;
}

.mute-btn.muted {
    background-color: rgba(243, 139, 168, 0.22);
    color: #f38ba8;
    border-color: rgba(243, 139, 168, 0.60);
}

.pct-label {
    color: #cdd6f4;
    font-size: 12px;
    font-weight: 700;
    min-width: 38px;
}

.pct-label.muted {
    color: #f38ba8;
}

scale.vol-scale {
    padding: 6px 4px;
}

scale.vol-scale trough {
    min-height: 8px;
    border-radius: 99px;
    background-color: rgba(69, 71, 90, 0.78);
    border: none;
}

scale.vol-scale highlight {
    border-radius: 99px;
    background-image: linear-gradient(to right, #89b4fa, #cba6f7, #f5c2e7);
    border: none;
}

scale.vol-scale.mic-scale highlight {
    background-image: linear-gradient(to right, #94e2d5, #74c7ec, #89b4fa);
}

scale.vol-scale.muted highlight {
    background-image: linear-gradient(to right, #585b70, #6c7086);
}

scale.vol-scale slider {
    min-width: 16px;
    min-height: 16px;
    margin: -4px 0;
    border-radius: 99px;
    background-color: #f5e0dc;
    border: 2px solid #cba6f7;
    box-shadow: 0 1px 4px rgba(17, 17, 27, 0.75);
}

scale.vol-scale.mic-scale slider {
    border-color: #94e2d5;
}

scale.vol-scale slider:hover {
    background-color: #ffffff;
    border-color: #f5c2e7;
}

.device-btn {
    background-color: rgba(49, 50, 68, 0.48);
    color: #bac2de;
    border: 1px solid rgba(69, 71, 90, 0.45);
    border-radius: 10px;
    padding: 6px 10px;
    font-size: 12px;
    box-shadow: none;
    background-image: none;
}

.device-btn:hover {
    background-color: rgba(69, 71, 90, 0.72);
    border-color: rgba(137, 180, 250, 0.55);
    color: #cdd6f4;
}

.device-btn.active {
    background-color: rgba(203, 166, 247, 0.18);
    border: 1px solid #cba6f7;
    color: #f5c2e7;
    font-weight: 700;
}

.app-name {
    color: #cdd6f4;
    font-size: 12px;
    font-weight: 600;
}

.empty-label {
    color: #6c7086;
    font-size: 12px;
    padding: 4px 2px;
}

scrolledwindow,
scrolledwindow viewport {
    background-color: transparent;
    border: none;
}
"""


@dataclass(frozen=True)
class AudioDevice:
    """PipeWire / PulseAudio の出力または入力デバイス情報．"""

    index: int
    name: str
    description: str
    volume: int
    muted: bool
    is_default: bool


@dataclass(frozen=True)
class AppStream:
    """再生中アプリケーションの個別オーディオストリーム情報．"""

    index: int
    label: str
    icon: str
    volume: int
    muted: bool


@dataclass(frozen=True)
class AudioState:
    """画面描画に必要なオーディオ状態全体のスナップショット．"""

    sinks: list[AudioDevice]
    default_sink: AudioDevice | None
    sources: list[AudioDevice]
    default_source: AudioDevice | None
    streams: list[AppStream]


def run_pactl_json(args: list[str]) -> list[dict[str, Any]]:
    """pactl -f json を実行して JSON 配列を取得する．"""
    try:
        out = subprocess.check_output(
            ["pactl", "-f", "json", *args],
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=2.0,
        )
        data = json.loads(out)
        return data if isinstance(data, list) else []
    except (subprocess.SubprocessError, json.JSONDecodeError, OSError):
        return []


def run_pactl_text(args: list[str]) -> str:
    """pactl の単一行テキスト出力を取得する．"""
    try:
        return subprocess.check_output(
            ["pactl", *args],
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=2.0,
        ).strip()
    except (subprocess.SubprocessError, OSError):
        return ""


def run_pactl_async(args: list[str]) -> None:
    """pactl の状態変更コマンドを非同期実行する．"""
    try:
        subprocess.Popen(
            ["pactl", *args],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except OSError:
        pass


def parse_volume_percent(volume_map: Any) -> int:
    """pactl の volume 辞書から代表パーセンテージ (0..150) を抽出する．"""
    if not isinstance(volume_map, dict) or not volume_map:
        return 0
    values: list[int] = []
    for ch in volume_map.values():
        if isinstance(ch, dict):
            raw_pct = str(ch.get("value_percent", "0%")).rstrip("%").strip()
            if raw_pct.isdigit():
                values.append(int(raw_pct))
    if not values:
        return 0
    return max(0, min(150, round(sum(values) / len(values))))


def format_device_label(name: str, description: str, is_input: bool) -> tuple[str, str]:
    """デバイス名から Nerd Font アイコンと簡潔な表示名を返す．"""
    lower_name = name.lower()
    lower_desc = description.lower()

    if "bluez" in lower_name or "bluetooth" in lower_desc:
        icon = "󰍬" if is_input else ""
        return icon, description

    if "hdmi" in lower_name or "hdmi" in lower_desc or "displayport" in lower_desc:
        return "󰡁", "HDMI / DisplayPort Audio"

    if "usb" in lower_name or "usb" in lower_desc:
        icon = "󰍬" if is_input else "󰋋"
        return icon, description

    if "ryzen" in lower_desc or "analog" in lower_name:
        if is_input:
            return "󰍬", "内蔵マイク (Ryzen HD)"
        return "󰓃", "内蔵スピーカー / イヤホン"

    return ("󰍬" if is_input else "󰕾"), description


def resolve_device_kind(device: AudioDevice | None) -> str:
    """ヘッダーバッジ用に現在の出力種別ラベルを返す．"""
    if device is None:
        return "Audio"
    lower = f"{device.name} {device.description}".lower()
    if "bluez" in lower or "bluetooth" in lower:
        return "Bluetooth"
    if "hdmi" in lower or "displayport" in lower:
        return "HDMI"
    if "usb" in lower:
        return "USB"
    return "Speaker"


def format_stream_label(props: dict[str, Any]) -> tuple[str, str]:
    """sink-input の properties からアイコンと分かりやすいアプリ名を返す．"""
    binary = str(props.get("application.process.binary", "")).lower()
    app_name = str(props.get("application.name", "")).strip()
    lower_app = app_name.lower()

    if "youtube-music" in binary or "youtube-music" in lower_app:
        return "󰎈", "YouTube Music"
    if "spotify" in binary or "spotify" in lower_app:
        return "", "Spotify"
    if "typeless" in binary or "typeless" in lower_app:
        return "󰍬", "Typeless"
    if "chrome" in binary or "google chrome" in lower_app:
        return "", "Google Chrome"
    if "firefox" in binary or "firefox" in lower_app:
        return "", "Firefox"
    if "slack" in binary or "slack" in lower_app:
        return "󰒱", "Slack"
    if "discord" in binary or "discord" in lower_app:
        return "󰙯", "Discord"
    if "steam" in binary or "steam" in lower_app:
        return "󰓓", "Steam"
    if "mpv" in binary or "vlc" in binary:
        return "󰕼", app_name or binary.upper()

    display = app_name or binary or "Audio App"
    return "󰎆", display


def query_audio_state() -> AudioState:
    """現在の PipeWire / PulseAudio 状態を一括取得する．"""
    default_sink_name = run_pactl_text(["get-default-sink"])
    default_source_name = run_pactl_text(["get-default-source"])

    sinks: list[AudioDevice] = []
    default_sink: AudioDevice | None = None
    for item in run_pactl_json(["list", "sinks"]):
        name = str(item.get("name", ""))
        desc = str(item.get("description", name))
        is_def = name == default_sink_name
        dev = AudioDevice(
            index=int(item.get("index", 0)),
            name=name,
            description=desc,
            volume=parse_volume_percent(item.get("volume")),
            muted=bool(item.get("mute", False)),
            is_default=is_def,
        )
        sinks.append(dev)
        if is_def:
            default_sink = dev
    if default_sink is None and sinks:
        default_sink = sinks[0]

    sources: list[AudioDevice] = []
    default_source: AudioDevice | None = None
    for item in run_pactl_json(["list", "sources"]):
        name = str(item.get("name", ""))
        desc = str(item.get("description", name))
        # 出力のループバックモニター (.monitor) をマイク一覧から除外する
        if name.endswith(".monitor") or desc.startswith("Monitor of "):
            continue
        is_def = name == default_source_name
        dev = AudioDevice(
            index=int(item.get("index", 0)),
            name=name,
            description=desc,
            volume=parse_volume_percent(item.get("volume")),
            muted=bool(item.get("mute", False)),
            is_default=is_def,
        )
        sources.append(dev)
        if is_def:
            default_source = dev
    if default_source is None and sources:
        default_source = sources[0]

    streams: list[AppStream] = []
    for item in run_pactl_json(["list", "sink-inputs"]):
        props_raw = item.get("properties", {})
        props = props_raw if isinstance(props_raw, dict) else {}
        icon, label = format_stream_label(props)
        streams.append(
            AppStream(
                index=int(item.get("index", 0)),
                label=label,
                icon=icon,
                volume=parse_volume_percent(item.get("volume")),
                muted=bool(item.get("mute", False)),
            )
        )

    return AudioState(
        sinks=sinks,
        default_sink=default_sink,
        sources=sources,
        default_source=default_source,
        streams=streams,
    )


def get_target_monitor_and_x() -> tuple[int, int, int, int]:
    """カーソル位置から対象モニター原点・論理幅・ローカル X 座標を返す．"""
    try:
        pos = subprocess.check_output(
            ["hyprctl", "cursorpos"], text=True, timeout=1.5
        ).strip()
        gx, gy = (int(v.strip()) for v in pos.split(","))
        monitors = json.loads(
            subprocess.check_output(
                ["hyprctl", "monitors", "-j"], text=True, timeout=1.5
            )
        )
        for mon in monitors:
            scale = float(mon.get("scale", 1.0)) or 1.0
            mx = int(mon.get("x", 0))
            my = int(mon.get("y", 0))
            mw = round(int(mon.get("width", 1920)) / scale)
            mh = round(int(mon.get("height", 1080)) / scale)
            if int(mon.get("transform", 0)) in (1, 3, 5, 7):
                mw, mh = mh, mw
            if mx <= gx < mx + mw and my <= gy < my + mh:
                return mx, my, mw, gx - mx
        if monitors:
            mon = monitors[0]
            scale = float(mon.get("scale", 1.0)) or 1.0
            mw = round(int(mon.get("width", 1920)) / scale)
            return int(mon.get("x", 0)), int(mon.get("y", 0)), mw, mw - CARD_WIDTH // 2
    except (subprocess.SubprocessError, ValueError, json.JSONDecodeError, OSError):
        pass
    return 0, 0, 1920, 1920 - CARD_WIDTH // 2 - 80


def find_gdk_monitor(origin_x: int, origin_y: int) -> Any:
    """Hyprland モニター原点座標と一致する Gdk.Monitor を返す．"""
    display = Gdk.Display.get_default()
    if display is None:
        return None
    for i in range(display.get_n_monitors()):
        mon = display.get_monitor(i)
        if mon is None:
            continue
        geom = mon.get_geometry()
        if geom.x == origin_x and geom.y == origin_y:
            return mon
    return display.get_primary_monitor() or display.get_monitor(0)


def truncate_text(text: str, limit: int = 34) -> str:
    """長すぎるデバイス名を省略記号付きで丸める．"""
    return text if len(text) <= limit else f"{text[: limit - 1]}…"


class VolumePopupApp:
    """グラスモーフィズム Audio Control Center ポップオーバー本体クラス．"""

    def __init__(self, self_test: bool = False) -> None:
        """ウィンドウ・CSS・ウィジェットツリーを初期化する．"""
        self._self_test = self_test
        self._updating_ui = False
        self._debounce_ids: dict[str, int] = {}
        self._refresh_timer_id: int | None = None
        self._closing = False

        self._load_css()

        self.win = Gtk.Window()
        self.win.set_title("Audio Control")
        self.win.set_app_paintable(True)
        self.win.set_decorated(False)

        screen = self.win.get_screen()
        if screen is not None:
            visual = screen.get_rgba_visual()
            if visual is not None:
                self.win.set_visual(visual)

        mon_x, mon_y, mon_w, local_x = get_target_monitor_and_x()

        if not self_test:
            GtkLayerShell.init_for_window(self.win)
            GtkLayerShell.set_layer(self.win, GtkLayerShell.Layer.TOP)
            GtkLayerShell.set_keyboard_mode(
                self.win, GtkLayerShell.KeyboardMode.EXCLUSIVE
            )
            GtkLayerShell.set_namespace(self.win, "audio-popup")
            for edge in (
                GtkLayerShell.Edge.TOP,
                GtkLayerShell.Edge.BOTTOM,
                GtkLayerShell.Edge.LEFT,
                GtkLayerShell.Edge.RIGHT,
            ):
                GtkLayerShell.set_anchor(self.win, edge, True)
            GtkLayerShell.set_exclusive_zone(self.win, -1)

            gdk_mon = find_gdk_monitor(mon_x, mon_y)
            if gdk_mon is not None:
                GtkLayerShell.set_monitor(self.win, gdk_mon)

        self.win.connect("draw", self._on_window_draw)
        self.win.connect("key-press-event", self._on_key_press)
        self.win.connect("destroy", self._on_destroy)

        # Overlay 構成: 背景 EventBox をカードの外側クリック検知専用にする
        overlay = Gtk.Overlay()
        backdrop = Gtk.EventBox()
        backdrop.set_visible_window(False)
        backdrop.add_events(Gdk.EventMask.BUTTON_PRESS_MASK)
        backdrop.connect("button-press-event", self._on_backdrop_click)
        overlay.add(backdrop)

        card_wrapper = Gtk.EventBox()
        card_wrapper.set_visible_window(False)
        card_wrapper.add_events(Gdk.EventMask.BUTTON_PRESS_MASK)
        card_wrapper.connect("button-press-event", lambda *_: True)
        card_wrapper.set_halign(Gtk.Align.END)
        card_wrapper.set_valign(Gtk.Align.END)
        card_wrapper.set_margin_bottom(MARGIN_BOTTOM)

        self.card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        self.card.set_name("popup-card")
        self.card.set_size_request(CARD_WIDTH, -1)
        card_wrapper.add(self.card)
        overlay.add_overlay(card_wrapper)
        self.win.add(overlay)

        self._build_layout()
        self.refresh_state()

        # 実測のカード幅を使って右端基準で配置し，モニター端での見切れを完全に防ぐ
        self.card.show_all()
        _, nat_w = self.card.get_preferred_width()
        actual_w = max(CARD_WIDTH, nat_w)
        desired_end = mon_w - (local_x + actual_w // 2)
        max_end = max(MARGIN_EDGE, mon_w - actual_w - MARGIN_EDGE)
        margin_end = max(MARGIN_EDGE, min(desired_end, max_end))
        card_wrapper.set_margin_end(margin_end)

        if not self_test:
            self.win.show_all()
            self._refresh_timer_id = GLib.timeout_add(
                REFRESH_INTERVAL_MS, self._on_periodic_refresh
            )

    @staticmethod
    def _load_css() -> None:
        """Catppuccin Mocha GTK3 CSS を読み込む．"""
        provider = Gtk.CssProvider()
        provider.load_from_data(GTK_CSS.encode("utf-8"))
        screen = Gdk.Screen.get_default()
        if screen is not None:
            Gtk.StyleContext.add_provider_for_screen(
                screen,
                provider,
                Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
            )

    @staticmethod
    def _on_window_draw(_widget: Any, ctx: cairo.Context[Any]) -> bool:
        """背景レイヤーを完全透明にクリアする．"""
        ctx.set_operator(cairo.OPERATOR_SOURCE)
        ctx.set_source_rgba(0.0, 0.0, 0.0, 0.0)
        ctx.paint()
        ctx.set_operator(cairo.OPERATOR_OVER)
        return False

    def _on_backdrop_click(self, _widget: Any, _event: Any) -> bool:
        """ポップオーバー外側クリック時に即座に閉じる．"""
        self.close()
        return True

    def _on_key_press(self, _widget: Any, event: Any) -> bool:
        """Escape または q キーでポップオーバーを閉じる．"""
        if event.keyval in (Gdk.KEY_Escape, Gdk.KEY_q):
            self.close()
            return True
        return False

    def _on_destroy(self, _widget: Any) -> None:
        """ウィンドウ破棄時にメインループを終了する．"""
        self._cancel_timers()
        if not self._self_test:
            Gtk.main_quit()

    def _cancel_timers(self) -> None:
        """登録済み GLib タイマーをすべて解除する．"""
        if self._refresh_timer_id is not None:
            GLib.source_remove(self._refresh_timer_id)
            self._refresh_timer_id = None
        for source_id in self._debounce_ids.values():
            GLib.source_remove(source_id)
        self._debounce_ids.clear()

    def close(self) -> None:
        """ポップオーバーを安全に閉じる．"""
        if self._closing:
            return
        self._closing = True
        self._cancel_timers()
        self.win.destroy()

    def _build_layout(self) -> None:
        """ヘッダー・出力音量・出力先・アプリ別・マイクの各セクションを構築する．"""
        # ヘッダー行
        header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        title = Gtk.Label(label="󰕾  Audio Control")
        title.get_style_context().add_class("header-title")
        title.set_halign(Gtk.Align.START)
        header.pack_start(title, False, False, 0)

        self.kind_badge = Gtk.Label(label="Audio")
        self.kind_badge.get_style_context().add_class("header-badge")
        self.kind_badge.set_valign(Gtk.Align.CENTER)
        header.pack_start(self.kind_badge, False, False, 2)

        mixer_btn = Gtk.Button(label="󰒓  詳細")
        mixer_btn.get_style_context().add_class("mixer-btn")
        mixer_btn.set_tooltip_text("ダークテーマの pavucontrol を開く")
        mixer_btn.connect("clicked", self._on_open_mixer)
        header.pack_end(mixer_btn, False, False, 0)
        self.card.pack_start(header, False, False, 0)

        # 1. マスター出力音量セクション
        out_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        out_card.get_style_context().add_class("section-card")

        out_head = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        out_title = Gtk.Label(label="出力音量")
        out_title.get_style_context().add_class("section-title")
        out_head.pack_start(out_title, False, False, 0)

        self.out_dev_label = Gtk.Label(label="")
        self.out_dev_label.get_style_context().add_class("section-sub")
        out_head.pack_end(self.out_dev_label, False, False, 0)
        out_card.pack_start(out_head, False, False, 0)

        out_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.out_mute_btn = Gtk.Button(label="󰕾")
        self.out_mute_btn.get_style_context().add_class("mute-btn")
        self.out_mute_btn.connect("clicked", self._on_toggle_sink_mute)
        out_row.pack_start(self.out_mute_btn, False, False, 0)

        self.out_scale = self._create_slider(is_mic=False)
        self.out_scale.connect("value-changed", self._on_sink_volume_changed)
        out_row.pack_start(self.out_scale, True, True, 0)

        self.out_pct_label = Gtk.Label(label="0%")
        self.out_pct_label.get_style_context().add_class("pct-label")
        self.out_pct_label.set_xalign(1.0)
        out_row.pack_end(self.out_pct_label, False, False, 0)
        out_card.pack_start(out_row, False, False, 0)

        self.card.pack_start(out_card, False, False, 0)

        # 2. 出力デバイス切替セクション
        dev_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=7)
        dev_card.get_style_context().add_class("section-card")
        dev_title = Gtk.Label(label="出力デバイス")
        dev_title.get_style_context().add_class("section-title")
        dev_title.set_halign(Gtk.Align.START)
        dev_card.pack_start(dev_title, False, False, 0)

        self.sinks_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        dev_card.pack_start(self.sinks_box, False, False, 0)
        self.card.pack_start(dev_card, False, False, 0)

        # 3. アプリ別音量セクション
        app_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=7)
        app_card.get_style_context().add_class("section-card")
        app_title = Gtk.Label(label="アプリ別音量")
        app_title.get_style_context().add_class("section-title")
        app_title.set_halign(Gtk.Align.START)
        app_card.pack_start(app_title, False, False, 0)

        self.apps_scroll = Gtk.ScrolledWindow()
        self.apps_scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        self.apps_scroll.set_propagate_natural_height(True)
        self.apps_scroll.set_max_content_height(160)

        self.apps_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        self.apps_scroll.add(self.apps_box)
        app_card.pack_start(self.apps_scroll, False, False, 0)
        self.card.pack_start(app_card, False, False, 0)

        # 4. マイク入力セクション
        mic_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=7)
        mic_card.get_style_context().add_class("section-card")

        mic_head = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        mic_title = Gtk.Label(label="マイク入力")
        mic_title.get_style_context().add_class("section-title")
        mic_head.pack_start(mic_title, False, False, 0)

        self.mic_dev_label = Gtk.Label(label="")
        self.mic_dev_label.get_style_context().add_class("section-sub")
        mic_head.pack_end(self.mic_dev_label, False, False, 0)
        mic_card.pack_start(mic_head, False, False, 0)

        mic_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.mic_mute_btn = Gtk.Button(label="󰍬")
        self.mic_mute_btn.get_style_context().add_class("mute-btn")
        self.mic_mute_btn.connect("clicked", self._on_toggle_source_mute)
        mic_row.pack_start(self.mic_mute_btn, False, False, 0)

        self.mic_scale = self._create_slider(is_mic=True)
        self.mic_scale.connect("value-changed", self._on_source_volume_changed)
        mic_row.pack_start(self.mic_scale, True, True, 0)

        self.mic_pct_label = Gtk.Label(label="0%")
        self.mic_pct_label.get_style_context().add_class("pct-label")
        self.mic_pct_label.set_xalign(1.0)
        mic_row.pack_end(self.mic_pct_label, False, False, 0)
        mic_card.pack_start(mic_row, False, False, 0)

        self.sources_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
        mic_card.pack_start(self.sources_box, False, False, 0)
        self.card.pack_start(mic_card, False, False, 0)

    @staticmethod
    def _create_slider(is_mic: bool) -> Any:
        """Catppuccin スタイルを適用した 0..100 音量スライダーを作成する．"""
        scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0.0, 100.0, 1.0)
        scale.set_draw_value(False)
        scale.set_hexpand(True)
        ctx = scale.get_style_context()
        ctx.add_class("vol-scale")
        if is_mic:
            ctx.add_class("mic-scale")
        return scale

    @staticmethod
    def _set_class(widget: Any, class_name: str, enabled: bool) -> None:
        """ウィジェットの CSS クラスを安全に追加・削除する．"""
        ctx = widget.get_style_context()
        if enabled:
            ctx.add_class(class_name)
        else:
            ctx.remove_class(class_name)

    @staticmethod
    def _clear_box(box: Any) -> None:
        """Gtk.Box 内の子ウィジェットをすべて削除する．"""
        for child in box.get_children():
            box.remove(child)

    def _schedule_debounced(self, key: str, args: list[str]) -> None:
        """スライダードラッグ中の pactl 呼び出しをデバウンスする．"""
        prev = self._debounce_ids.pop(key, None)
        if prev is not None:
            GLib.source_remove(prev)

        def _fire() -> bool:
            self._debounce_ids.pop(key, None)
            run_pactl_async(args)
            return False

        self._debounce_ids[key] = GLib.timeout_add(SLIDER_DEBOUNCE_MS, _fire)

    def _on_open_mixer(self, _btn: Any) -> None:
        """詳細設定用にダークテーマの pavucontrol を起動して自身を閉じる．"""
        cmd = (
            [str(PAVUCONTROL_DARK_SCRIPT)]
            if PAVUCONTROL_DARK_SCRIPT.is_file()
            else ["pavucontrol"]
        )
        try:
            subprocess.Popen(
                cmd,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
        except OSError:
            pass
        self.close()

    def _on_toggle_sink_mute(self, _btn: Any) -> None:
        """デフォルト出力デバイスのミュートを切り替える．"""
        run_pactl_async(["set-sink-mute", "@DEFAULT_SINK@", "toggle"])
        GLib.timeout_add(90, self._refresh_once)

    def _on_sink_volume_changed(self, scale: Any) -> None:
        """マスター出力スライダー変更を pactl へ反映する．"""
        if self._updating_ui:
            return
        pct = round(scale.get_value())
        self.out_pct_label.set_text(f"{pct}%")
        self._schedule_debounced(
            "sink_vol", ["set-sink-volume", "@DEFAULT_SINK@", f"{pct}%"]
        )

    def _on_select_sink(self, _btn: Any, sink_name: str) -> None:
        """選択した出力デバイスへ切り替え，再生中ストリームも移送する．"""
        run_pactl_text(["set-default-sink", sink_name])
        for item in run_pactl_json(["list", "sink-inputs"]):
            idx = item.get("index")
            if idx is not None:
                run_pactl_async(["move-sink-input", str(idx), sink_name])
        GLib.timeout_add(120, self._refresh_once)

    def _on_toggle_source_mute(self, _btn: Any) -> None:
        """デフォルトマイク入力のミュートを切り替える．"""
        run_pactl_async(["set-source-mute", "@DEFAULT_SOURCE@", "toggle"])
        GLib.timeout_add(90, self._refresh_once)

    def _on_source_volume_changed(self, scale: Any) -> None:
        """マイク入力スライダー変更を pactl へ反映する．"""
        if self._updating_ui:
            return
        pct = round(scale.get_value())
        self.mic_pct_label.set_text(f"{pct}%")
        self._schedule_debounced(
            "source_vol", ["set-source-volume", "@DEFAULT_SOURCE@", f"{pct}%"]
        )

    def _on_select_source(self, _btn: Any, source_name: str) -> None:
        """デフォルト入力デバイスを切り替える．"""
        run_pactl_text(["set-default-source", source_name])
        GLib.timeout_add(120, self._refresh_once)

    def _on_toggle_stream_mute(self, _btn: Any, stream_idx: int) -> None:
        """指定アプリストリームのミュートを切り替える．"""
        run_pactl_async(["set-sink-input-mute", str(stream_idx), "toggle"])
        GLib.timeout_add(90, self._refresh_once)

    def _on_stream_volume_changed(
        self, scale: Any, stream_idx: int, pct_label: Any
    ) -> None:
        """指定アプリストリームの音量変更を pactl へ反映する．"""
        if self._updating_ui:
            return
        pct = round(scale.get_value())
        pct_label.set_text(f"{pct}%")
        self._schedule_debounced(
            f"stream_{stream_idx}",
            ["set-sink-input-volume", str(stream_idx), f"{pct}%"],
        )

    def _refresh_once(self) -> bool:
        """1 回だけ最新状態を再描画する GLib コールバック．"""
        if not self._closing:
            self.refresh_state()
        return False

    def _on_periodic_refresh(self) -> bool:
        """ドラッグ中でないときに定期的に最新状態を同期する．"""
        if self._closing:
            return False
        if not self._debounce_ids:
            self.refresh_state()
        return True

    def refresh_state(self) -> None:
        """PipeWire の最新状態を読み取って全ウィジェットを更新する．"""
        state = query_audio_state()
        self._updating_ui = True
        try:
            self._render_master_output(state.default_sink)
            self._render_sinks(state.sinks)
            self._render_streams(state.streams)
            self._render_mic(state.default_source, state.sources)
        finally:
            self._updating_ui = False

    def _render_master_output(self, sink: AudioDevice | None) -> None:
        """マスター出力セクションのアイコン・スライダー・割合表示を更新する．"""
        self.kind_badge.set_text(resolve_device_kind(sink))
        if sink is None:
            self.out_dev_label.set_text("デバイスなし")
            self.out_scale.set_value(0.0)
            self.out_pct_label.set_text("--")
            return

        _, short_name = format_device_label(sink.name, sink.description, is_input=False)
        self.out_dev_label.set_text(truncate_text(short_name, 26))
        self.out_scale.set_value(float(min(100, sink.volume)))
        self.out_pct_label.set_text(f"{sink.volume}%")
        self.out_mute_btn.set_label("󰝟" if sink.muted else "󰕾")
        self._set_class(self.out_mute_btn, "muted", sink.muted)
        self._set_class(self.out_scale, "muted", sink.muted)
        self._set_class(self.out_pct_label, "muted", sink.muted)

    def _render_sinks(self, sinks: list[AudioDevice]) -> None:
        """出力デバイス切替ボタン一覧を再構築する．"""
        self._clear_box(self.sinks_box)
        if not sinks:
            empty = Gtk.Label(label="出力デバイスが見つかりません")
            empty.get_style_context().add_class("empty-label")
            empty.set_halign(Gtk.Align.START)
            self.sinks_box.pack_start(empty, False, False, 0)
            self.sinks_box.show_all()
            return

        for sink in sinks:
            icon, label = format_device_label(
                sink.name, sink.description, is_input=False
            )
            badge = "󰄬  " if sink.is_default else "   "
            btn = Gtk.Button(label=f"{badge}{icon}  {truncate_text(label, 30)}")
            btn.get_style_context().add_class("device-btn")
            if sink.is_default:
                btn.get_style_context().add_class("active")
            child = btn.get_child()
            if child is not None:
                child.set_halign(Gtk.Align.START)
            btn.connect("clicked", self._on_select_sink, sink.name)
            self.sinks_box.pack_start(btn, False, False, 0)
        self.sinks_box.show_all()

    def _render_streams(self, streams: list[AppStream]) -> None:
        """再生中アプリ別の個別スライダー一覧を再構築する．"""
        self._clear_box(self.apps_box)
        if not streams:
            empty = Gtk.Label(label="再生中のアプリはありません")
            empty.get_style_context().add_class("empty-label")
            empty.set_halign(Gtk.Align.START)
            self.apps_box.pack_start(empty, False, False, 0)
            self.apps_box.show_all()
            return

        for stream in streams:
            item_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)

            name_label = Gtk.Label(
                label=f"{stream.icon}  {truncate_text(stream.label, 32)}"
            )
            name_label.get_style_context().add_class("app-name")
            name_label.set_halign(Gtk.Align.START)
            item_box.pack_start(name_label, False, False, 0)

            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
            mute_btn = Gtk.Button(label="󰝟" if stream.muted else "󰕾")
            mute_btn.get_style_context().add_class("mute-btn")
            self._set_class(mute_btn, "muted", stream.muted)
            mute_btn.connect("clicked", self._on_toggle_stream_mute, stream.index)
            row.pack_start(mute_btn, False, False, 0)

            pct_label = Gtk.Label(label=f"{stream.volume}%")
            pct_label.get_style_context().add_class("pct-label")
            pct_label.set_xalign(1.0)
            self._set_class(pct_label, "muted", stream.muted)

            scale = self._create_slider(is_mic=False)
            scale.set_value(float(min(100, stream.volume)))
            self._set_class(scale, "muted", stream.muted)
            scale.connect(
                "value-changed",
                self._on_stream_volume_changed,
                stream.index,
                pct_label,
            )
            row.pack_start(scale, True, True, 0)
            row.pack_end(pct_label, False, False, 0)

            item_box.pack_start(row, False, False, 0)
            self.apps_box.pack_start(item_box, False, False, 0)

        self.apps_box.show_all()

    def _render_mic(
        self, source: AudioDevice | None, sources: list[AudioDevice]
    ) -> None:
        """マイク入力スライダーと入力デバイス切替を更新する．"""
        if source is None:
            self.mic_dev_label.set_text("マイクなし")
            self.mic_scale.set_value(0.0)
            self.mic_pct_label.set_text("--")
        else:
            _, short_name = format_device_label(
                source.name, source.description, is_input=True
            )
            self.mic_dev_label.set_text(truncate_text(short_name, 26))
            self.mic_scale.set_value(float(min(100, source.volume)))
            self.mic_pct_label.set_text(f"{source.volume}%")
            self.mic_mute_btn.set_label("󰍭" if source.muted else "󰍬")
            self._set_class(self.mic_mute_btn, "muted", source.muted)
            self._set_class(self.mic_scale, "muted", source.muted)
            self._set_class(self.mic_pct_label, "muted", source.muted)

        self._clear_box(self.sources_box)
        if len(sources) > 1:
            for src in sources:
                icon, label = format_device_label(
                    src.name, src.description, is_input=True
                )
                badge = "󰄬  " if src.is_default else "   "
                btn = Gtk.Button(label=f"{badge}{icon}  {truncate_text(label, 30)}")
                btn.get_style_context().add_class("device-btn")
                if src.is_default:
                    btn.get_style_context().add_class("active")
                child = btn.get_child()
                if child is not None:
                    child.set_halign(Gtk.Align.START)
                btn.connect("clicked", self._on_select_source, src.name)
                self.sources_box.pack_start(btn, False, False, 0)
        self.sources_box.show_all()


def stop_pid_if_running(pid_file: Path, marker: str) -> bool:
    """指定 PID ファイルのプロセスが稼働中なら終了させ True を返す．"""
    if not pid_file.is_file():
        return False
    try:
        pid = int(pid_file.read_text(encoding="utf-8").strip())
        cmdline = Path(f"/proc/{pid}/cmdline").read_text(encoding="utf-8")
        if marker in cmdline:
            os.kill(pid, signal.SIGTERM)
            return True
    except (ValueError, OSError):
        pass
    pid_file.unlink(missing_ok=True)
    return False


def cleanup_pid_file() -> None:
    """自プロセスが作成した PID ファイルを安全に削除する．"""
    try:
        if PID_FILE.is_file() and PID_FILE.read_text(encoding="utf-8").strip() == str(
            os.getpid()
        ):
            PID_FILE.unlink(missing_ok=True)
    except OSError:
        pass


def main() -> int:
    """コマンドライン引数を処理し，ポップオーバーの起動・トグル・自己検証を行う．"""
    mode = sys.argv[1] if len(sys.argv) > 1 else "toggle"

    if mode == "--self-test":
        app = VolumePopupApp(self_test=True)
        app.close()
        print("self-test ok")
        return 0

    if mode == "toggle" and stop_pid_if_running(PID_FILE, "volume_popup.py"):
        return 0

    # カレンダーポップオーバーが開いていれば自動で閉じて重なりを防ぐ
    stop_pid_if_running(CALENDAR_PID_FILE, "calendar_popup.py")

    PID_FILE.write_text(str(os.getpid()), encoding="utf-8")
    atexit.register(cleanup_pid_file)

    app = VolumePopupApp(self_test=False)

    def _on_signal() -> bool:
        app.close()
        return False

    try:
        from gi.repository import GLibUnix  # ty: ignore[missing-module-member]

        GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, _on_signal)
        GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, _on_signal)
    except ImportError:
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, _on_signal)
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, _on_signal)

    Gtk.main()
    return 0


if __name__ == "__main__":
    sys.exit(main())
