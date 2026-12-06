#!/usr/bin/env python3
"""Waybar 時計・カレンダーピル直上に表示するグラスモーフィズム Google Calendar ポップオーバー．

Hyprland 上で GTK3 + gtk-layer-shell を用いて Catppuccin Mocha 調のすりガラス
月間カレンダー＆予定アジェンダを描画し，vdirsyncer + khal で同期した Google Calendar
(および AtCoder ABC 等の購読カレンダー) の予定を即座に確認・同期・追加できる．
"""

from __future__ import annotations

import atexit
import calendar
import html
import json
import os
import re
import signal
import subprocess
import sys
import threading
from dataclasses import dataclass
from datetime import date, datetime, timedelta
from pathlib import Path
from typing import Any

import cairo
import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, GLib, Gtk, GtkLayerShell  # ty: ignore[missing-module-member]

CARD_WIDTH = 456
MARGIN_BOTTOM = 48
MARGIN_EDGE = 16

RUNTIME_DIR = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
PID_FILE = RUNTIME_DIR / "calendar_popup.pid"
VOLUME_PID_FILE = RUNTIME_DIR / "volume_popup.pid"
SYNC_STATE_FILE = (
    Path(os.environ.get("XDG_STATE_HOME", str(Path.home() / ".local" / "state")))
    / "calendar-sync-status"
)

WEEKDAY_JP = ("月", "火", "水", "木", "金", "土", "日")
URL_RE = re.compile(r"https?://[^\s<>\"']+")

CALENDAR_COLORS_FILE = (
    Path(os.environ.get("XDG_CONFIG_HOME", str(Path.home() / ".config")))
    / "khal"
    / "colors.json"
)
DEFAULT_CALENDAR_COLORS: dict[str, str] = {
    "その他": "#f9e2af",
    "日本の祝日": "#f5c2e7",
    "AtCoder ABC": "#74c7ec",
}
DEFAULT_CAL_COLOR = "#b4befe"


def load_calendar_colors(path: Path = CALENDAR_COLORS_FILE) -> dict[str, str]:
    """外部 JSON ファイルからカレンダー名ごとの配色設定を読み込む．"""
    colors = dict(DEFAULT_CALENDAR_COLORS)
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return colors
    if isinstance(raw, dict):
        for key, val in raw.items():
            if isinstance(key, str) and isinstance(val, str):
                colors[key] = val
    return colors


CALENDAR_COLORS: dict[str, str] = load_calendar_colors()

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

.sync-badge {
    background-color: rgba(166, 227, 161, 0.16);
    color: #a6e3a1;
    border: 1px solid rgba(166, 227, 161, 0.35);
    border-radius: 99px;
    padding: 2px 8px;
    font-size: 10px;
    font-weight: 700;
}

.sync-badge.syncing {
    background-color: rgba(137, 180, 250, 0.18);
    color: #89b4fa;
    border-color: rgba(137, 180, 250, 0.45);
}

.sync-badge.warn {
    background-color: rgba(249, 226, 175, 0.16);
    color: #f9e2af;
    border-color: rgba(249, 226, 175, 0.45);
}

.sync-badge.err {
    background-color: rgba(243, 139, 168, 0.20);
    color: #f38ba8;
    border-color: rgba(243, 139, 168, 0.50);
}

.action-btn {
    background-color: rgba(49, 50, 68, 0.85);
    color: #cdd6f4;
    border: 1px solid rgba(180, 190, 254, 0.25);
    border-radius: 99px;
    padding: 3px 10px;
    font-size: 11px;
    font-weight: 600;
    min-height: 24px;
    box-shadow: none;
    background-image: none;
}

.action-btn:hover {
    background-color: rgba(203, 166, 247, 0.22);
    border-color: #f5c2e7;
    color: #f5c2e7;
}

.action-btn.primary {
    background-color: rgba(203, 166, 247, 0.20);
    border-color: rgba(203, 166, 247, 0.55);
    color: #f5c2e7;
}

.section-card {
    background-color: rgba(24, 24, 37, 0.70);
    border: 1px solid rgba(69, 71, 90, 0.65);
    border-radius: 14px;
    padding: 11px 12px;
}

.month-label {
    color: #cdd6f4;
    font-size: 14px;
    font-weight: 700;
}

.nav-btn {
    background-color: rgba(49, 50, 68, 0.70);
    color: #cdd6f4;
    border: 1px solid rgba(69, 71, 90, 0.55);
    border-radius: 8px;
    padding: 2px 9px;
    font-size: 12px;
    min-height: 24px;
    min-width: 28px;
    box-shadow: none;
    background-image: none;
}

.nav-btn:hover {
    background-color: rgba(203, 166, 247, 0.22);
    border-color: #cba6f7;
    color: #f5c2e7;
}

.weekday-label {
    color: #a6adc8;
    font-size: 11px;
    font-weight: 700;
    padding: 2px 0;
}

.weekday-label.sun {
    color: #f38ba8;
}

.weekday-label.sat {
    color: #89b4fa;
}

.day-btn {
    background-color: transparent;
    color: #cdd6f4;
    border: 1px solid transparent;
    border-radius: 10px;
    padding: 3px 2px;
    min-height: 36px;
    min-width: 40px;
    box-shadow: none;
    background-image: none;
}

.day-btn:hover {
    background-color: rgba(49, 50, 68, 0.75);
    border-color: rgba(137, 180, 250, 0.45);
}

.day-btn.other-month {
    color: #585b70;
}

.day-btn.sunday,
.day-btn.holiday {
    color: #f38ba8;
}

.day-btn.saturday {
    color: #89b4fa;
}

.day-btn.today {
    background-color: rgba(203, 166, 247, 0.26);
    border: 1px solid rgba(245, 194, 231, 0.70);
    color: #f5e0dc;
    font-weight: 700;
}

.day-btn.selected {
    background-color: rgba(137, 180, 250, 0.22);
    border: 2px solid #cba6f7;
    color: #ffffff;
    font-weight: 700;
}

.section-title {
    color: #a6adc8;
    font-size: 11px;
    font-weight: 700;
}

.event-row {
    background-color: rgba(49, 50, 68, 0.52);
    border: 1px solid rgba(69, 71, 90, 0.50);
    border-radius: 10px;
    padding: 7px 10px;
}

.event-row.ongoing {
    background-color: rgba(203, 166, 247, 0.16);
    border-color: rgba(203, 166, 247, 0.65);
}

.event-time {
    color: #89b4fa;
    font-size: 11px;
    font-weight: 700;
}

.event-title {
    color: #cdd6f4;
    font-size: 12px;
    font-weight: 600;
}

.event-meta {
    color: #a6adc8;
    font-size: 11px;
}

.live-pill {
    background-color: rgba(166, 227, 161, 0.22);
    color: #a6e3a1;
    border: 1px solid rgba(166, 227, 161, 0.55);
    border-radius: 99px;
    padding: 1px 6px;
    font-size: 10px;
    font-weight: 700;
}

.link-btn {
    background-color: rgba(137, 180, 250, 0.18);
    color: #89b4fa;
    border: 1px solid rgba(137, 180, 250, 0.45);
    border-radius: 99px;
    padding: 2px 8px;
    font-size: 10px;
    font-weight: 700;
    min-height: 20px;
    box-shadow: none;
    background-image: none;
}

.link-btn:hover {
    background-color: rgba(137, 180, 250, 0.32);
    color: #cdd6f4;
}

.upcoming-btn {
    background-color: rgba(49, 50, 68, 0.34);
    border: 1px solid rgba(69, 71, 90, 0.35);
    border-radius: 9px;
    padding: 5px 9px;
    box-shadow: none;
    background-image: none;
}

.upcoming-btn:hover {
    background-color: rgba(69, 71, 90, 0.65);
    border-color: rgba(203, 166, 247, 0.55);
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
class CalendarEvent:
    """khal から取得した単一カレンダー予定情報．"""

    start_date: date
    end_date: date
    start_time: str
    end_time: str
    calendar_name: str
    title: str
    location: str
    url: str

    @property
    def is_all_day(self) -> bool:
        """終日イベントかどうかを返す．"""
        return not self.start_time and not self.end_time

    @property
    def color(self) -> str:
        """カレンダー名に対応する Catppuccin Mocha 色コードを返す．"""
        return CALENDAR_COLORS.get(self.calendar_name, DEFAULT_CAL_COLOR)

    @property
    def action_url(self) -> str:
        """会議 URL またはイベント関連 URL が含まれる場合に返す．"""
        for candidate in (self.url, self.location):
            match = URL_RE.search(candidate)
            if match is not None:
                return match.group(0)
        return ""

    def covers_date(self, day: date) -> bool:
        """指定日にこの予定が含まれるかを判定する．"""
        return self.start_date <= day <= self.end_date

    def is_ongoing_now(self, now: datetime) -> bool:
        """現在時刻に進行中の予定かどうかを判定する．"""
        if self.is_all_day or self.start_date != now.date():
            return False
        try:
            sh, sm = (int(v) for v in self.start_time.split(":"))
            eh, em = (int(v) for v in self.end_time.split(":"))
        except ValueError:
            return False
        start_dt = now.replace(hour=sh, minute=sm, second=0, microsecond=0)
        end_dt = now.replace(hour=eh, minute=em, second=0, microsecond=0)
        if end_dt <= start_dt:
            end_dt += timedelta(days=1)
        return start_dt <= now <= end_dt


def parse_iso_date(raw: str) -> date | None:
    """YYYY-MM-DD 文字列を date へ変換する．"""
    try:
        return date.fromisoformat(raw.strip())
    except ValueError:
        return None


def query_khal_events(start_day: date, span_days: int) -> list[CalendarEvent]:
    """khal list で指定期間の予定一覧を取得する．"""
    fmt = (
        "{start-date}|||{end-date}|||{start-time}|||{end-time}|||"
        "{calendar}|||{title}|||{location}|||{url}"
    )
    try:
        out = subprocess.check_output(
            [
                "khal",
                "list",
                "--day-format",
                "",
                "--format",
                fmt,
                start_day.isoformat(),
                f"{span_days}d",
            ],
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=5.0,
        )
    except (subprocess.SubprocessError, OSError):
        return []

    events: list[CalendarEvent] = []
    seen: set[tuple[str, str, str, str, str]] = set()
    for line in out.splitlines():
        if "|||" not in line:
            continue
        parts = line.split("|||")
        if len(parts) < 8:
            continue
        s_date = parse_iso_date(parts[0])
        e_date = parse_iso_date(parts[1]) or s_date
        if s_date is None or e_date is None:
            continue
        s_time = parts[2].strip()
        e_time = parts[3].strip()
        cal_name = parts[4].strip() or "その他"
        title = parts[5].strip() or "(無題)"
        location = parts[6].strip()
        url = parts[7].strip()

        dedup_key = (s_date.isoformat(), s_time, e_time, cal_name, title)
        if dedup_key in seen:
            continue
        seen.add(dedup_key)

        events.append(
            CalendarEvent(
                start_date=s_date,
                end_date=e_date,
                start_time=s_time,
                end_time=e_time,
                calendar_name=cal_name,
                title=title,
                location=location,
                url=url,
            )
        )

    events.sort(
        key=lambda ev: (
            ev.start_date,
            0 if ev.is_all_day else 1,
            ev.start_time,
            ev.title,
        )
    )
    return events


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
    return 0, 0, 1920, 1920 - CARD_WIDTH // 2 - 40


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


def truncate_text(text: str, limit: int = 36) -> str:
    """長すぎるタイトルや場所を省略記号付きで丸める．"""
    return text if len(text) <= limit else f"{text[: limit - 1]}…"


def open_url(url: str) -> None:
    """既定ブラウザで URL を非同期に開く．"""
    try:
        subprocess.Popen(
            ["xdg-open", url],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    except OSError:
        pass


def is_timer_active() -> bool:
    """vdirsyncer.timer が有効稼働中かを確認する．"""
    try:
        out = subprocess.check_output(
            ["systemctl", "--user", "is-active", "vdirsyncer.timer"],
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=1.5,
        ).strip()
        return out == "active"
    except (subprocess.SubprocessError, OSError):
        return False


def read_sync_state() -> str:
    """前回の同期ステータス文字列を読み込む．"""
    try:
        if SYNC_STATE_FILE.is_file():
            return SYNC_STATE_FILE.read_text(encoding="utf-8").strip()
    except OSError:
        pass
    return "ok" if is_timer_active() else "idle"


def write_sync_state(status: str) -> None:
    """同期ステータスを状態ファイルへ保存する．"""
    try:
        SYNC_STATE_FILE.parent.mkdir(parents=True, exist_ok=True)
        SYNC_STATE_FILE.write_text(f"{status}\n", encoding="utf-8")
    except OSError:
        pass


class CalendarPopupApp:
    """グラスモーフィズム Google Calendar ポップオーバー本体クラス．"""

    def __init__(self, self_test: bool = False) -> None:
        """ウィンドウ・CSS・カレンダーグリッドおよび予定一覧を初期化する．"""
        self._self_test = self_test
        self._closing = False
        self._syncing = False
        self._auth_needed = read_sync_state() == "auth_needed"

        today = date.today()
        self.view_year = today.year
        self.view_month = today.month
        self.selected_date = today
        self._events: list[CalendarEvent] = []

        self._load_css()

        self.win = Gtk.Window()
        self.win.set_title("Google Calendar")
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
            GtkLayerShell.set_namespace(self.win, "calendar-popup")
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

        self.card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=11)
        self.card.set_name("popup-card")
        self.card.set_size_request(CARD_WIDTH, -1)
        card_wrapper.add(self.card)
        overlay.add_overlay(card_wrapper)
        self.win.add(overlay)

        self._build_layout()
        self._reload_events_and_render()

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

    @staticmethod
    def _load_css() -> None:
        """Catppuccin Mocha GTK3 CSS を適用する．"""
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
        """ポップオーバー外側クリックで閉じる．"""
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
        if not self._self_test:
            Gtk.main_quit()

    def close(self) -> None:
        """ポップオーバーを安全に閉じる．"""
        if self._closing:
            return
        self._closing = True
        self.win.destroy()

    @staticmethod
    def _clear_container(container: Any) -> None:
        """コンテナ内の子ウィジェットをすべて削除する．"""
        for child in container.get_children():
            container.remove(child)

    def _build_layout(self) -> None:
        """ヘッダー・月間カレンダー・予定一覧の各セクションを構築する．"""
        # ヘッダー
        header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        title = Gtk.Label(label="󰃭  Calendar")
        title.get_style_context().add_class("header-title")
        header.pack_start(title, False, False, 0)

        self.sync_badge = Gtk.Label(label="")
        self.sync_badge.get_style_context().add_class("sync-badge")
        self.sync_badge.set_valign(Gtk.Align.CENTER)
        header.pack_start(self.sync_badge, False, False, 2)

        web_btn = Gtk.Button(label="󰖟")
        web_btn.get_style_context().add_class("action-btn")
        web_btn.set_tooltip_text("Google Calendar をブラウザで開く")
        web_btn.connect("clicked", self._on_open_web)
        header.pack_end(web_btn, False, False, 0)

        add_btn = Gtk.Button(label="＋ 追加")
        add_btn.get_style_context().add_class("action-btn")
        add_btn.get_style_context().add_class("primary")
        add_btn.set_tooltip_text("選択中の日付で Google Calendar に予定を作成")
        add_btn.connect("clicked", self._on_add_event)
        header.pack_end(add_btn, False, False, 0)

        self.sync_btn = Gtk.Button(label="󰑐 同期")
        self.sync_btn.get_style_context().add_class("action-btn")
        self.sync_btn.set_tooltip_text("Google Calendar と今すぐ同期する")
        self.sync_btn.connect("clicked", self._on_sync_click)
        header.pack_end(self.sync_btn, False, False, 0)

        self.card.pack_start(header, False, False, 0)
        self._update_sync_badge()

        # 月間カレンダーカード
        cal_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        cal_card.get_style_context().add_class("section-card")

        nav_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        prev_btn = Gtk.Button(label="◀")
        prev_btn.get_style_context().add_class("nav-btn")
        prev_btn.connect("clicked", self._on_prev_month)
        nav_row.pack_start(prev_btn, False, False, 0)

        self.month_label = Gtk.Label(label="")
        self.month_label.get_style_context().add_class("month-label")
        nav_row.pack_start(self.month_label, True, True, 0)

        today_btn = Gtk.Button(label="今日")
        today_btn.get_style_context().add_class("nav-btn")
        today_btn.connect("clicked", self._on_jump_today)
        nav_row.pack_start(today_btn, False, False, 0)

        next_btn = Gtk.Button(label="▶")
        next_btn.get_style_context().add_class("nav-btn")
        next_btn.connect("clicked", self._on_next_month)
        nav_row.pack_start(next_btn, False, False, 0)
        cal_card.pack_start(nav_row, False, False, 0)

        self.cal_grid = Gtk.Grid()
        self.cal_grid.set_column_homogeneous(True)
        self.cal_grid.set_row_spacing(3)
        self.cal_grid.set_column_spacing(3)
        cal_card.pack_start(self.cal_grid, False, False, 0)

        self.card.pack_start(cal_card, False, False, 0)

        # 予定アジェンダカード
        agenda_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        agenda_card.get_style_context().add_class("section-card")

        self.agenda_scroll = Gtk.ScrolledWindow()
        self.agenda_scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        self.agenda_scroll.set_propagate_natural_height(True)
        self.agenda_scroll.set_max_content_height(240)

        self.agenda_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=7)
        self.agenda_scroll.add(self.agenda_box)
        agenda_card.pack_start(self.agenda_scroll, False, False, 0)

        self.card.pack_start(agenda_card, False, False, 0)

    def _update_sync_badge(self, custom_text: str | None = None, cls: str = "") -> None:
        """同期ステータスバッジと同期ボタンの表示を更新する．"""
        ctx = self.sync_badge.get_style_context()
        for name in ("syncing", "warn", "err"):
            ctx.remove_class(name)

        if custom_text is not None:
            self.sync_badge.set_text(custom_text)
            if cls:
                ctx.add_class(cls)
            return

        if self._auth_needed:
            self.sync_badge.set_text("要再認証")
            ctx.add_class("err")
            self.sync_btn.set_label("󰌆 再認証")
        elif is_timer_active():
            self.sync_badge.set_text("自動同期 ON")
            self.sync_btn.set_label("󰑐 同期")
        else:
            self.sync_badge.set_text("ローカル")
            ctx.add_class("warn")
            self.sync_btn.set_label("󰑐 同期")

    def _reload_events_and_render(self) -> None:
        """表示月と選択日周辺 (前後含む 56 日間) の予定を読み込んで描画する．"""
        first_of_month = date(self.view_year, self.view_month, 1)
        range_start = first_of_month - timedelta(days=7)
        range_end = max(
            first_of_month + timedelta(days=45),
            self.selected_date + timedelta(days=10),
        )
        span_days = max(45, (range_end - range_start).days + 1)
        self._events = query_khal_events(range_start, span_days)
        self._render_calendar_grid()
        self._render_agenda()

    def _events_on(self, day: date) -> list[CalendarEvent]:
        """指定日に該当する予定リストを返す．"""
        return [ev for ev in self._events if ev.covers_date(day)]

    def _render_calendar_grid(self) -> None:
        """6×7 の月間カレンダーグリッドと各日のカラードットを描画する．"""
        self.month_label.set_text(f"{self.view_year}年 {self.view_month}月")
        self._clear_container(self.cal_grid)

        headers = (
            ("日", "sun"),
            ("月", ""),
            ("火", ""),
            ("水", ""),
            ("木", ""),
            ("金", ""),
            ("土", "sat"),
        )
        for col, (text, extra_cls) in enumerate(headers):
            lbl = Gtk.Label(label=text)
            lbl.get_style_context().add_class("weekday-label")
            if extra_cls:
                lbl.get_style_context().add_class(extra_cls)
            self.cal_grid.attach(lbl, col, 0, 1, 1)

        today = date.today()
        cal = calendar.Calendar(firstweekday=6)
        weeks = cal.monthdatescalendar(self.view_year, self.view_month)

        for row_idx, week in enumerate(weeks, start=1):
            for col_idx, day in enumerate(week):
                day_events = self._events_on(day)
                is_holiday = any(ev.calendar_name == "日本の祝日" for ev in day_events)

                # カレンダー別の重複なしドット色 (最大 4 色)
                dot_colors: list[str] = []
                for ev in day_events:
                    if ev.color not in dot_colors:
                        dot_colors.append(ev.color)
                    if len(dot_colors) >= 4:
                        break

                if dot_colors:
                    dots = "".join(
                        f"<span foreground='{color}'>●</span>" for color in dot_colors
                    )
                    markup = f"{day.day}\n<span size='6500'>{dots}</span>"
                else:
                    markup = f"{day.day}\n<span size='6500'> </span>"

                lbl = Gtk.Label()
                lbl.set_markup(markup)
                lbl.set_justify(Gtk.Justification.CENTER)

                btn = Gtk.Button()
                btn.add(lbl)
                ctx = btn.get_style_context()
                ctx.add_class("day-btn")

                if day.month != self.view_month:
                    ctx.add_class("other-month")
                elif is_holiday:
                    ctx.add_class("holiday")
                elif col_idx == 0:
                    ctx.add_class("sunday")
                elif col_idx == 6:
                    ctx.add_class("saturday")

                if day == today:
                    ctx.add_class("today")
                if day == self.selected_date:
                    ctx.add_class("selected")

                btn.connect("clicked", self._on_select_day, day)
                self.cal_grid.attach(btn, col_idx, row_idx, 1, 1)

        self.cal_grid.show_all()

    def _render_agenda(self) -> None:
        """選択日の詳細予定と向こう 7 日間の予定を描画する．"""
        self._clear_container(self.agenda_box)
        now = datetime.now()
        sel = self.selected_date
        wd = WEEKDAY_JP[sel.weekday()]

        sel_header = Gtk.Label(label=f"{sel.month}月{sel.day}日 ({wd}) の予定")
        sel_header.get_style_context().add_class("section-title")
        sel_header.set_halign(Gtk.Align.START)
        self.agenda_box.pack_start(sel_header, False, False, 0)

        day_events = self._events_on(sel)
        if not day_events:
            empty = Gtk.Label(label="予定はありません")
            empty.get_style_context().add_class("empty-label")
            empty.set_halign(Gtk.Align.START)
            self.agenda_box.pack_start(empty, False, False, 0)
        else:
            for ev in day_events:
                self.agenda_box.pack_start(
                    self._build_event_row(ev, now), False, False, 0
                )

        # 今後の予定 (選択日の翌日〜7日後)
        up_header = Gtk.Label(label="今後の予定 (7日間)")
        up_header.get_style_context().add_class("section-title")
        up_header.set_halign(Gtk.Align.START)
        up_header.set_margin_top(6)
        self.agenda_box.pack_start(up_header, False, False, 0)

        upcoming: list[tuple[date, CalendarEvent]] = []
        for offset in range(1, 8):
            target_day = sel + timedelta(days=offset)
            for ev in self._events_on(target_day):
                # 複数日イベントは開始日のみ一覧表示して重複を避ける
                if ev.start_date == target_day or offset == 1:
                    upcoming.append((target_day, ev))

        if not upcoming:
            empty_up = Gtk.Label(label="今後 7 日間の予定はありません")
            empty_up.get_style_context().add_class("empty-label")
            empty_up.set_halign(Gtk.Align.START)
            self.agenda_box.pack_start(empty_up, False, False, 0)
        else:
            for target_day, ev in upcoming[:10]:
                self.agenda_box.pack_start(
                    self._build_upcoming_row(target_day, ev), False, False, 0
                )

        self.agenda_box.show_all()

    def _build_event_row(self, ev: CalendarEvent, now: datetime) -> Any:
        """選択日の予定 1 件分のカードウィジェットを作成する．"""
        ongoing = ev.is_ongoing_now(now)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
        ctx = box.get_style_context()
        ctx.add_class("event-row")
        if ongoing:
            ctx.add_class("ongoing")

        top_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)

        time_text = "終日" if ev.is_all_day else f"{ev.start_time} – {ev.end_time}"
        time_lbl = Gtk.Label()
        time_lbl.set_markup(
            f"<span foreground='{ev.color}'>●</span>  {html.escape(time_text)}"
        )
        time_lbl.get_style_context().add_class("event-time")
        top_row.pack_start(time_lbl, False, False, 0)

        cal_lbl = Gtk.Label()
        cal_lbl.set_markup(
            f"<span foreground='{ev.color}' size='9500'>{html.escape(ev.calendar_name)}</span>"
        )
        top_row.pack_start(cal_lbl, False, False, 2)

        if ongoing:
            live_lbl = Gtk.Label(label="開催中")
            live_lbl.get_style_context().add_class("live-pill")
            top_row.pack_start(live_lbl, False, False, 2)

        action_url = ev.action_url
        if action_url:
            is_meeting = any(
                host in action_url
                for host in ("meet.google.com", "zoom.us", "teams.microsoft.com")
            )
            btn_label = "󰍫 参加" if is_meeting else "󰖟 開く"
            link_btn = Gtk.Button(label=btn_label)
            link_btn.get_style_context().add_class("link-btn")
            link_btn.connect("clicked", self._on_open_event_url, action_url)
            top_row.pack_end(link_btn, False, False, 0)

        box.pack_start(top_row, False, False, 0)

        title_lbl = Gtk.Label(label=truncate_text(ev.title, 44))
        title_lbl.get_style_context().add_class("event-title")
        title_lbl.set_halign(Gtk.Align.START)
        box.pack_start(title_lbl, False, False, 0)

        if ev.location and not ev.location.startswith("http"):
            loc_lbl = Gtk.Label(label=f"󰍎  {truncate_text(ev.location, 42)}")
            loc_lbl.get_style_context().add_class("event-meta")
            loc_lbl.set_halign(Gtk.Align.START)
            box.pack_start(loc_lbl, False, False, 0)

        return box

    def _build_upcoming_row(self, target_day: date, ev: CalendarEvent) -> Any:
        """今後 7 日間セクションのクリック可能なコンパクト予定行を作成する．"""
        wd = WEEKDAY_JP[target_day.weekday()]
        time_str = "終日  " if ev.is_all_day else f"{ev.start_time} "
        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)

        date_lbl = Gtk.Label()
        date_lbl.set_markup(
            f"<span foreground='{ev.color}'>●</span> "
            f"<span foreground='#89b4fa'>{target_day.month:02d}/{target_day.day:02d}({wd})</span> "
            f"<span foreground='#a6adc8'>{html.escape(time_str)}</span>"
        )
        row.pack_start(date_lbl, False, False, 0)

        title_lbl = Gtk.Label(label=truncate_text(ev.title, 26))
        title_lbl.get_style_context().add_class("event-title")
        title_lbl.set_halign(Gtk.Align.START)
        row.pack_start(title_lbl, True, True, 0)

        btn = Gtk.Button()
        btn.add(row)
        btn.get_style_context().add_class("upcoming-btn")
        btn.connect("clicked", self._on_select_day, target_day)
        return btn

    def _on_select_day(self, _btn: Any, day: date) -> None:
        """カレンダー上または予定行から日付を選択する．"""
        month_changed = (day.year != self.view_year) or (day.month != self.view_month)
        self.selected_date = day
        self.view_year = day.year
        self.view_month = day.month
        if month_changed:
            self._reload_events_and_render()
        else:
            self._render_calendar_grid()
            self._render_agenda()

    def _on_prev_month(self, _btn: Any) -> None:
        """前月へ移動する．"""
        if self.view_month == 1:
            self.view_year -= 1
            self.view_month = 12
        else:
            self.view_month -= 1
        self._reload_events_and_render()

    def _on_next_month(self, _btn: Any) -> None:
        """翌月へ移動する．"""
        if self.view_month == 12:
            self.view_year += 1
            self.view_month = 1
        else:
            self.view_month += 1
        self._reload_events_and_render()

    def _on_jump_today(self, _btn: Any) -> None:
        """今日へ戻る．"""
        today = date.today()
        self.view_year = today.year
        self.view_month = today.month
        self.selected_date = today
        self._reload_events_and_render()

    def _on_open_web(self, _btn: Any) -> None:
        """Google Calendar Web を開いてポップオーバーを閉じる．"""
        open_url("https://calendar.google.com")
        self.close()

    def _on_open_event_url(self, _btn: Any, url: str) -> None:
        """予定に含まれる会議・イベント URL を開いてポップオーバーを閉じる．"""
        open_url(url)
        self.close()

    def _on_add_event(self, _btn: Any) -> None:
        """選択日を入力済みにして Google Calendar の予定作成画面を開く．"""
        start_str = self.selected_date.strftime("%Y%m%d")
        end_str = (self.selected_date + timedelta(days=1)).strftime("%Y%m%d")
        url = (
            "https://calendar.google.com/calendar/u/0/r/eventedit"
            f"?dates={start_str}/{end_str}"
        )
        open_url(url)
        self.close()

    def _on_sync_click(self, _btn: Any) -> None:
        """Google Calendar と非同期同期を実行するか，要再認証時は端末を起動する．"""
        if self._auth_needed:
            try:
                subprocess.Popen(
                    [
                        "ghostty",
                        "--class=com.yoshimi.dict_popup",
                        "-e",
                        "bash",
                        "-lc",
                        (
                            "vdirsyncer discover && vdirsyncer sync && "
                            "systemctl --user enable --now vdirsyncer.timer; "
                            'echo; read -rp "完了しました．Enter で閉じます..."'
                        ),
                    ],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    start_new_session=True,
                )
            except OSError:
                pass
            self.close()
            return

        if self._syncing:
            return
        self._syncing = True
        self._update_sync_badge("同期中…", "syncing")

        def _worker() -> None:
            status = "ok"
            try:
                proc = subprocess.run(
                    ["vdirsyncer", "sync"],
                    capture_output=True,
                    text=True,
                    stdin=subprocess.DEVNULL,
                    timeout=30.0,
                    check=False,
                )
                combined = f"{proc.stdout}\n{proc.stderr}".lower()
                if proc.returncode == 0:
                    status = "ok"
                elif any(
                    k in combined
                    for k in ("invalid_grant", "unauthorized", "401", "oauth")
                ):
                    status = "auth_needed"
                elif "completely emptied" in combined:
                    status = "partial"
                else:
                    status = "error"
            except (subprocess.SubprocessError, OSError):
                status = "error"

            write_sync_state("auth_needed" if status == "auth_needed" else "ok")
            GLib.idle_add(self._on_sync_done, status)

        threading.Thread(target=_worker, daemon=True).start()

    def _on_sync_done(self, status: str) -> bool:
        """同期完了後にバッジと予定表示を更新する．"""
        self._syncing = False
        if self._closing:
            return False

        self._auth_needed = status == "auth_needed"
        if status == "ok":
            self._update_sync_badge("同期完了")
        elif status == "partial":
            self._update_sync_badge("同期完了", "warn")
        elif status == "auth_needed":
            self._update_sync_badge()
        else:
            self._update_sync_badge("同期失敗", "err")

        self._reload_events_and_render()
        return False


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
    """コマンドライン引数を処理し，カレンダーポップオーバーの起動・トグル・自己検証を行う．"""
    mode = sys.argv[1] if len(sys.argv) > 1 else "toggle"

    if mode == "--self-test":
        app = CalendarPopupApp(self_test=True)
        app.close()
        print("self-test ok")
        return 0

    if mode == "toggle" and stop_pid_if_running(PID_FILE, "calendar_popup.py"):
        return 0

    # 音量ポップオーバーが開いていれば自動で閉じて重なりを防ぐ
    stop_pid_if_running(VOLUME_PID_FILE, "volume_popup.py")

    PID_FILE.write_text(str(os.getpid()), encoding="utf-8")
    atexit.register(cleanup_pid_file)

    app = CalendarPopupApp(self_test=False)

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
