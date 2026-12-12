#!/usr/bin/env python3
"""Floating in-game overlay for the BCS trainer.

A borderless, semi-transparent, always-on-top panel that sits above the
game window. Commands go through the same file IPC as the full window.
"""

import ctypes
import ctypes.wintypes as wintypes
import threading
import time
import tkinter as tk

from ipc import TrainerIpc, read_status, parse_glasses, glass_list_text

VK_INSERT = 0x2D
WM_HOTKEY = 0x0312
MOD_NOREPEAT = 0x4000


class HotkeyListener(threading.Thread):
    """Listens for a global INSERT hotkey and raises a flag on the main loop."""

    def __init__(self, on_hotkey):
        super().__init__(daemon=True)
        self._on_hotkey = on_hotkey

    def run(self):
        user32 = ctypes.WinDLL("user32", use_last_error=True)
        if not user32.RegisterHotKey(None, 1, MOD_NOREPEAT, VK_INSERT):
            return
        message = wintypes.MSG()
        try:
            while user32.GetMessageW(ctypes.byref(message), None, 0, 0) != 0:
                if message.message == WM_HOTKEY:
                    self._on_hotkey()
        finally:
            user32.UnregisterHotKey(None, 1)

BG = "#17171b"
HEADER = "#232329"
PANEL = "#202027"
PANEL_2 = "#2b2b34"
FG = "#e8e8ee"
MUTED = "#9a9aa8"
BORDER = "#4a4a58"
ACCENT = "#e0447a"
ACCENT_ACTIVE = "#c93b6d"
GREEN = "#5fbf8f"
RED = "#e05a5a"

FONT = ("Microsoft YaHei UI", 9)
FONT_SMALL = ("Microsoft YaHei UI", 8)
FONT_HEAD = ("Microsoft YaHei UI", 9, "bold")

EXPANDED_HEIGHT = 560
COLLAPSED_HEIGHT = 32
WIDTH = 436


def shorten(text, limit=110):
    text = (text or "").strip()
    if len(text) <= limit:
        return text
    return text[: limit - 1] + "…"


class Overlay:
    def __init__(self, root):
        self.root = root
        self.updating = False
        self.collapsed = False
        self.ipc = TrainerIpc()
        self._drag_x = 0
        self._drag_y = 0
        self._toggle_pending = False
        self.pending = {}
        self.glass_count = 0
        self._build()
        HotkeyListener(self._request_toggle).start()
        self.root.after(120, self._watch_hotkey)
        self.root.after(400, self._poll)

    def _build(self):
        root = self.root
        root.overrideredirect(True)
        root.attributes("-topmost", True)
        root.attributes("-alpha", 0.94)
        root.configure(bg=BG)
        root.geometry("%dx%d+30+90" % (WIDTH, EXPANDED_HEIGHT))

        outer = tk.Frame(root, bg=BG, highlightbackground=BORDER, highlightthickness=1)
        outer.pack(fill="both", expand=True)

        header = tk.Frame(outer, bg=HEADER)
        header.pack(fill="x")
        title = tk.Label(header, text="酒鬼女神的酒诡 · 修改器", bg=HEADER, fg=FG,
                         font=FONT_HEAD, cursor="fleur")
        title.pack(side="left", padx=10, pady=6)

        close_button = tk.Label(header, text="✕", bg=HEADER, fg=MUTED, font=FONT_HEAD,
                                cursor="hand2", padx=6)
        close_button.pack(side="right", padx=(0, 6))
        close_button.bind("<Button-1>", lambda _event: root.destroy())

        self.collapse_button = tk.Label(header, text="–", bg=HEADER, fg=MUTED,
                                        font=FONT_HEAD, cursor="hand2", padx=6)
        self.collapse_button.pack(side="right")
        self.collapse_button.bind("<Button-1>", lambda _event: self._toggle_collapse())

        for widget in (header, title):
            widget.bind("<Button-1>", self._start_drag)
            widget.bind("<B1-Motion>", self._drag)

        self.body = tk.Frame(outer, bg=BG)
        self.body.pack(fill="both", expand=True, padx=10, pady=(4, 8))

        self.conn_label = tk.Label(self.body, text="● 未连接", bg=BG, fg=MUTED,
                                   font=FONT_SMALL, anchor="w")
        self.conn_label.pack(fill="x")

        self.player_label = tk.Label(self.body, text="玩家  - / -", bg=BG, fg=FG,
                                     font=FONT, anchor="w")
        self.player_label.pack(fill="x", pady=(2, 0))
        self.fam_label = tk.Label(self.body, text="恶魔  - / -", bg=BG, fg=FG,
                                  font=FONT, anchor="w")
        self.fam_label.pack(fill="x")
        self.progress_label = tk.Label(self.body, text="金币 - · 生命 - / - · 回合 -",
                                       bg=BG, fg=FG, font=FONT, anchor="w")
        self.progress_label.pack(fill="x", pady=(0, 4))

        self.var_never = tk.BooleanVar()
        self.var_sober = tk.BooleanVar()
        self.var_esp = tk.BooleanVar()
        self.var_coinlock = tk.BooleanVar()
        self.chk_never = self._check(self.body, "玩家永不醉倒（酒量上限 9999）",
                                     self.var_never, "neverBust")
        self.chk_sober = self._check(self.body, "玩家保持清醒（醉度清零）",
                                     self.var_sober, "sober")
        self.chk_esp = self._check(self.body, "酒杯 / 手牌透视",
                                   self.var_esp, "esp")
        self.chk_coinlock = self._check(self.body, "硬币锁定（低于 999 自动补满）",
                                        self.var_coinlock, "coinLock")
        self.chk_never.pack(fill="x", pady=1)
        self.chk_sober.pack(fill="x", pady=1)
        self.chk_esp.pack(fill="x", pady=1)
        self.chk_coinlock.pack(fill="x", pady=(1, 4))

        row = tk.Frame(self.body, bg=BG)
        row.pack(fill="x", pady=2)
        self.btn_fam_bust = self._button(row, "恶魔立即醉倒",
                                         lambda: self._action("famBust"), accent=True)
        self.btn_fam_bust.pack(side="left", expand=True, fill="x", padx=(0, 3))
        self.btn_fam_fill = self._button(row, "恶魔醉度拉满",
                                         lambda: self._action("famFill"))
        self.btn_fam_fill.pack(side="left", expand=True, fill="x", padx=(3, 0))

        row = tk.Frame(self.body, bg=BG)
        row.pack(fill="x", pady=2)
        self.btn_coins = self._button(row, "金币 +1000", lambda: self._action("coins"))
        self.btn_coins.pack(side="left", expand=True, fill="x", padx=(0, 3))
        self.btn_lp = self._button(row, "生命 +1", lambda: self._action("lp"))
        self.btn_lp.pack(side="left", expand=True, fill="x", padx=(3, 0))

        self.btn_disable = self._button(self.body, "关闭全部功能",
                                        lambda: self._action("disableAll"))
        self.btn_disable.pack(fill="x", pady=(2, 4))

        row = tk.Frame(self.body, bg=BG)
        row.pack(fill="x", pady=(2, 2))
        tk.Label(row, text="醉度", bg=BG, fg=MUTED, font=FONT_SMALL).pack(side="left")
        self.var_alcohol = tk.StringVar(value="117")
        self.alcohol_entry = tk.Entry(row, textvariable=self.var_alcohol, width=6,
                                      bg=PANEL_2, fg=FG, insertbackground=FG,
                                      relief="flat", font=FONT_SMALL)
        self.alcohol_entry.pack(side="left", padx=(4, 6))
        self.var_accumulate = tk.BooleanVar()
        self.chk_accumulate = tk.Checkbutton(row, text="累加", variable=self.var_accumulate,
                                             bg=BG, fg=MUTED, selectcolor=PANEL_2,
                                             activebackground=BG, activeforeground=FG,
                                             font=FONT_SMALL, bd=0, highlightthickness=0)
        self.chk_accumulate.pack(side="left", padx=(0, 4))
        self.btn_fam_alc = self._small_button(row, "恶魔", lambda: self._apply_alcohol(False))
        self.btn_fam_alc.pack(side="left", expand=True, fill="x", padx=2)
        self.btn_player_alc = self._small_button(row, "玩家", lambda: self._apply_alcohol(True))
        self.btn_player_alc.pack(side="left", expand=True, fill="x", padx=2)

        row = tk.Frame(self.body, bg=BG)
        row.pack(fill="x", pady=2)
        tk.Label(row, text="杯", bg=BG, fg=MUTED, font=FONT_SMALL).pack(side="left")
        self.var_glass_index = tk.StringVar(value="1")
        self.glass_index_entry = tk.Entry(row, textvariable=self.var_glass_index,
                                          width=3, bg=PANEL_2, fg=FG,
                                          insertbackground=FG, relief="flat",
                                          font=FONT_SMALL)
        self.glass_index_entry.pack(side="left", padx=(2, 4))
        tk.Label(row, text="度", bg=BG, fg=MUTED, font=FONT_SMALL).pack(side="left")
        self.var_glass_value = tk.StringVar(value="0")
        self.glass_value_entry = tk.Entry(row, textvariable=self.var_glass_value,
                                          width=4, bg=PANEL_2, fg=FG,
                                          insertbackground=FG, relief="flat",
                                          font=FONT_SMALL)
        self.glass_value_entry.pack(side="left", padx=(2, 4))
        self.btn_glass_set = self._small_button(row, "设", lambda: self._apply_glass(""))
        self.btn_glass_set.pack(side="left", expand=True, fill="x", padx=1)
        self.btn_glass_add = self._small_button(row, "加", lambda: self._apply_glass("Add"))
        self.btn_glass_add.pack(side="left", expand=True, fill="x", padx=1)
        self.btn_glass_reset = self._small_button(row, "还", lambda: self._apply_glass("Reset"))
        self.btn_glass_reset.pack(side="left", expand=True, fill="x", padx=1)

        self.glass_list_label = tk.Label(self.body, text=glass_list_text([]),
                                         bg=BG, fg=MUTED, font=FONT_SMALL,
                                         anchor="nw", justify="left",
                                         wraplength=WIDTH - 30)
        self.glass_list_label.pack(fill="x")

        separator = tk.Frame(self.body, bg=BORDER, height=1)
        separator.pack(fill="x", pady=(0, 4))

        self.details_label = tk.Label(self.body, text="手牌：-\n酒杯：-", bg=BG, fg=MUTED,
                                      font=FONT_SMALL, anchor="nw", justify="left",
                                      wraplength=WIDTH - 30)
        self.details_label.pack(fill="x")

        tk.Label(self.body, text="按住标题拖动 · INSERT 显隐 · ✕ 关闭", bg=BG, fg=MUTED,
                 font=FONT_SMALL, anchor="w").pack(fill="x", pady=(4, 0))

    def _check(self, parent, text, variable, name):
        return tk.Checkbutton(
            parent, text=text, variable=variable,
            command=lambda: self._toggle(name, variable),
            bg=BG, fg=FG, selectcolor=PANEL_2, activebackground=BG,
            activeforeground=FG, anchor="w", font=FONT, bd=0,
            highlightthickness=0, cursor="hand2")

    def _button(self, parent, text, command, accent=False):
        background = ACCENT if accent else PANEL_2
        active = ACCENT_ACTIVE if accent else "#3a3a45"
        return tk.Button(parent, text=text, command=command, bg=background,
                         fg=FG, activebackground=active, activeforeground=FG,
                         relief="flat", bd=0, font=FONT, cursor="hand2",
                         padx=8, pady=5)

    def _small_button(self, parent, text, command):
        return tk.Button(parent, text=text, command=command, bg=PANEL_2, fg=FG,
                         activebackground="#3a3a45", activeforeground=FG,
                         relief="flat", bd=0, font=FONT_SMALL, cursor="hand2",
                         padx=8, pady=3)

    # -- window behaviour --------------------------------------------------

    def _request_toggle(self):
        self._toggle_pending = True

    def _watch_hotkey(self):
        if self._toggle_pending:
            self._toggle_pending = False
            self._toggle_visible()
        self.root.after(120, self._watch_hotkey)

    def _toggle_visible(self):
        try:
            if self.root.state() == "withdrawn":
                self.root.deiconify()
                self.root.attributes("-topmost", True)
            else:
                self.root.withdraw()
        except tk.TclError:
            pass

    def _start_drag(self, event):
        self._drag_x = event.x_root - self.root.winfo_x()
        self._drag_y = event.y_root - self.root.winfo_y()

    def _drag(self, event):
        x = event.x_root - self._drag_x
        y = event.y_root - self._drag_y
        self.root.geometry("+%d+%d" % (x, y))

    def _toggle_collapse(self):
        self.collapsed = not self.collapsed
        if self.collapsed:
            self.body.pack_forget()
            self.root.geometry("%dx%d" % (WIDTH, COLLAPSED_HEIGHT))
            self.collapse_button.configure(text="+")
        else:
            self.body.pack(fill="both", expand=True, padx=10, pady=(4, 8))
            self.root.geometry("%dx%d" % (WIDTH, EXPANDED_HEIGHT))
            self.collapse_button.configure(text="–")

    # -- actions -----------------------------------------------------------

    def _toggle(self, name, variable):
        if self.updating:
            return
        value = 1 if variable.get() else 0
        self.pending[name] = time.monotonic() + 1.2
        self.ipc.send("setstate %s %d" % (name, value))

    def _action(self, name):
        self.ipc.send("action %s" % name)

    def _apply_glass(self, suffix):
        if self.updating:
            return
        try:
            index = int(self.var_glass_index.get().strip())
        except (ValueError, AttributeError):
            return
        try:
            value = int(self.var_glass_value.get().strip())
        except ValueError:
            return
        if index < 1 or value < 0:
            return
        self.ipc.send("action glassAlcohol%s %d %d" % (suffix, index, value))

    def _apply_alcohol(self, is_player):
        try:
            value = int(self.var_alcohol.get().strip())
        except ValueError:
            return
        if value <= 0:
            return
        prefix = "player" if is_player else "fam"
        suffix = "Add" if self.var_accumulate.get() else ""
        self.ipc.send("action %sAlcohol%s %d" % (prefix, suffix, value))

    # -- status loop -------------------------------------------------------

    def _poll(self):
        data = read_status()
        connected = data is not None
        self.conn_label.configure(
            text="● 已连接" if connected else "● 未连接（等待游戏）",
            fg=GREEN if connected else MUTED)
        self._set_features_enabled(connected)
        if data:
            self._apply_status(data)
        self.root.after(400, self._poll)

    def _set_features_enabled(self, enabled):
        state = "normal" if enabled else "disabled"
        for widget in (self.chk_never, self.chk_sober, self.chk_esp, self.chk_coinlock,
                       self.btn_fam_bust, self.btn_fam_fill,
                       self.btn_coins, self.btn_lp, self.btn_disable,
                       self.alcohol_entry, self.chk_accumulate,
                       self.btn_fam_alc, self.btn_player_alc,
                       self.glass_index_entry, self.glass_value_entry,
                       self.btn_glass_set, self.btn_glass_add,
                       self.btn_glass_reset):
            try:
                widget.configure(state=state)
            except tk.TclError:
                pass

    def _apply_status(self, data):
        def as_int(key, default=-1):
            try:
                return int(data.get(key, default))
            except (TypeError, ValueError):
                return default

        player_busted = as_int("player_busted") == 1
        fam_busted = as_int("fam_busted") == 1

        self.player_label.configure(
            text="玩家  %d / %d%s" % (
                as_int("player_current"), as_int("player_max"),
                "（已醉倒）" if player_busted else ""),
            fg=RED if player_busted else FG)
        self.fam_label.configure(
            text="恶魔  %d / %d%s" % (
                as_int("fam_current"), as_int("fam_max"),
                "（已醉倒）" if fam_busted else ""),
            fg=RED if fam_busted else FG)
        self.progress_label.configure(
            text="金币 %d · 生命 %d / %d · 等级 %d · 回合 %d" % (
                as_int("coins"), as_int("lp_current"), as_int("lp_max"),
                as_int("player_level"), as_int("round")))
        self.details_label.configure(
            text="手牌：%s\n酒杯：%s" % (
                shorten(data.get("hand", "-")),
                shorten(data.get("glasses", "-"))))
        glass_entries = parse_glasses(data)
        self.glass_count = len(glass_entries)
        self.glass_list_label.configure(text=glass_list_text(glass_entries))

        now = time.monotonic()

        def sync(name, key, variable):
            desired = as_int(key) == 1
            if desired == variable.get():
                self.pending.pop(name, None)
                variable.set(desired)
            elif now >= self.pending.get(name, 0):
                variable.set(desired)

        self.updating = True
        try:
            sync("neverBust", "toggle_neverBust", self.var_never)
            sync("sober", "toggle_sober", self.var_sober)
            sync("esp", "toggle_esp", self.var_esp)
            sync("coinLock", "toggle_coinLock", self.var_coinlock)
        finally:
            self.updating = False


def main():
    root = tk.Tk()
    Overlay(root)
    root.mainloop()


if __name__ == "__main__":
    main()
