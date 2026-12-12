#!/usr/bin/env python3
"""Desktop trainer UI for PUKEY_GODDESS_SHOT_TRICK.

Communicates with the BCSTrainer UE4SS Lua mod through sequence-numbered
command files in the game's Saved directory. Status is read back from a
plain key=value file written by the mod.
"""

import tkinter as tk

from ipc import TrainerIpc, read_status, parse_glasses, glass_list_text

APP_TITLE = "酒鬼女神的酒诡 · 修改器"

BG = "#17171b"
PANEL = "#202027"
PANEL_2 = "#2b2b34"
FG = "#e8e8ee"
MUTED = "#9a9aa8"
BORDER = "#3a3a45"
ACCENT = "#e0447a"
ACCENT_ACTIVE = "#c93b6d"
GREEN = "#5fbf8f"
RED = "#e05a5a"

FONT = ("Microsoft YaHei UI", 10)
FONT_SMALL = ("Microsoft YaHei UI", 9)
FONT_TITLE = ("Microsoft YaHei UI", 14, "bold")


class TrainerUI:
    def __init__(self, root):
        self.root = root
        self.updating = False
        self.ipc = TrainerIpc()
        self.glass_count = 0
        self._build()
        self.root.after(400, self._poll)

    # -- UI ----------------------------------------------------------------

    def _build(self):
        root = self.root
        root.title(APP_TITLE)
        root.configure(bg=BG)
        root.geometry("590x880")
        root.minsize(560, 830)
        root.attributes("-topmost", True)

        header = tk.Frame(root, bg=BG)
        header.pack(fill="x", padx=16, pady=(14, 4))
        tk.Label(header, text="酒鬼女神的酒诡", bg=BG, fg=FG, font=FONT_TITLE).pack(side="left")
        self.conn_label = tk.Label(header, text="未连接", bg=BG, fg=MUTED, font=FONT_SMALL)
        self.conn_label.pack(side="right", pady=(10, 0))

        tk.Label(root, text="单机修改器 · 通过 UE4SS 反射接口调整",
                 bg=BG, fg=MUTED, font=FONT_SMALL).pack(fill="x", padx=18, pady=(0, 8))

        status = self._panel(root)
        self.player_label = tk.Label(status, text="玩家醉度：- / -", bg=PANEL, fg=FG,
                                     font=FONT, anchor="w")
        self.player_label.pack(fill="x", padx=12, pady=(10, 2))
        self.fam_label = tk.Label(status, text="恶魔醉度：- / -", bg=PANEL, fg=FG,
                                  font=FONT, anchor="w")
        self.fam_label.pack(fill="x", padx=12, pady=2)
        self.progress_label = tk.Label(status, text="金币 - ｜ 生命 - / - ｜ 等级 - ｜ 回合 -",
                                       bg=PANEL, fg=FG, font=FONT, anchor="w")
        self.progress_label.pack(fill="x", padx=12, pady=2)
        self.details_label = tk.Label(status, text="手牌：-\n酒杯：-", bg=PANEL, fg=MUTED,
                                      font=FONT_SMALL, anchor="nw", justify="left",
                                      wraplength=520)
        self.details_label.pack(fill="x", padx=12, pady=(6, 10))

        features = self._panel(root)
        self.var_never = tk.BooleanVar()
        self.var_sober = tk.BooleanVar()
        self.var_esp = tk.BooleanVar()
        self.var_coinlock = tk.BooleanVar()
        self.chk_never = self._check(features, "玩家永不醉倒（酒量上限 9999）",
                                     self.var_never, "neverBust")
        self.chk_sober = self._check(features, "玩家保持清醒（醉度持续清零）",
                                     self.var_sober, "sober")
        self.chk_esp = self._check(features, "酒杯 / 手牌透视（自动揭示度数）",
                                   self.var_esp, "esp")
        self.chk_coinlock = self._check(features, "硬币锁定（低于 999 自动补满）",
                                        self.var_coinlock, "coinLock")
        self.chk_never.pack(fill="x", padx=12, pady=(10, 3))
        self.chk_sober.pack(fill="x", padx=12, pady=3)
        self.chk_esp.pack(fill="x", padx=12, pady=3)
        self.chk_coinlock.pack(fill="x", padx=12, pady=(3, 8))

        row = tk.Frame(features, bg=PANEL)
        row.pack(fill="x", padx=12, pady=3)
        self.btn_fam_bust = self._button(row, "恶魔立即醉倒", lambda: self._action("famBust"), accent=True)
        self.btn_fam_bust.pack(side="left", expand=True, fill="x", padx=(0, 5))
        self.btn_fam_fill = self._button(row, "恶魔醉度拉满", lambda: self._action("famFill"))
        self.btn_fam_fill.pack(side="left", expand=True, fill="x", padx=(5, 0))

        row = tk.Frame(features, bg=PANEL)
        row.pack(fill="x", padx=12, pady=3)
        self.btn_coins = self._button(row, "金币 +1000", lambda: self._action("coins"))
        self.btn_coins.pack(side="left", expand=True, fill="x", padx=(0, 5))
        self.btn_lp = self._button(row, "生命 +1", lambda: self._action("lp"))
        self.btn_lp.pack(side="left", expand=True, fill="x", padx=(5, 0))

        self.btn_disable = self._button(features, "关闭全部功能", lambda: self._action("disableAll"))
        self.btn_disable.pack(fill="x", padx=12, pady=(6, 10))

        settings = self._panel(root)
        settings.columnconfigure(1, weight=1)
        tk.Label(settings, text="玩家酒量上限", bg=PANEL, fg=FG, font=FONT).grid(
            row=0, column=0, sticky="w", padx=(12, 8), pady=(10, 4))
        self.var_player_max = tk.StringVar(value="9999")
        tk.Entry(settings, textvariable=self.var_player_max, width=10, bg=PANEL_2, fg=FG,
                 insertbackground=FG, relief="flat", font=FONT).grid(
            row=0, column=1, sticky="w", pady=(10, 4))
        self._small_button(settings, "应用", lambda: self._apply_number("playerMax", self.var_player_max)).grid(
            row=0, column=2, sticky="e", padx=(8, 12), pady=(10, 4))

        tk.Label(settings, text="金币增加量", bg=PANEL, fg=FG, font=FONT).grid(
            row=1, column=0, sticky="w", padx=(12, 8), pady=(4, 10))
        self.var_coin = tk.StringVar(value="1000")
        tk.Entry(settings, textvariable=self.var_coin, width=10, bg=PANEL_2, fg=FG,
                 insertbackground=FG, relief="flat", font=FONT).grid(
            row=1, column=1, sticky="w", pady=(4, 10))
        self._small_button(settings, "应用", lambda: self._apply_number("coinAmount", self.var_coin)).grid(
            row=1, column=2, sticky="e", padx=(8, 12), pady=(4, 10))

        self.var_topmost = tk.BooleanVar(value=True)
        tk.Checkbutton(settings, text="窗口置顶", variable=self.var_topmost,
                       command=self._apply_topmost, bg=PANEL, fg=MUTED,
                       selectcolor=PANEL_2, activebackground=PANEL,
                       activeforeground=FG, font=FONT_SMALL, bd=0,
                       highlightthickness=0).grid(row=2, column=0, columnspan=3,
                                                  sticky="w", padx=10, pady=(0, 8))

        glasses = self._panel(root)
        glasses.columnconfigure(1, weight=1)
        tk.Label(glasses, text="酒杯序号", bg=PANEL, fg=FG, font=FONT).grid(
            row=0, column=0, sticky="w", padx=(12, 8), pady=(10, 4))
        self.var_glass_index = tk.StringVar(value="1")
        tk.Spinbox(glasses, from_=1, to=9, textvariable=self.var_glass_index,
                   width=5, bg=PANEL_2, fg=FG, insertbackground=FG,
                   buttonbackground=PANEL_2, relief="flat", font=FONT).grid(
            row=0, column=1, sticky="w", pady=(10, 4))
        tk.Label(glasses, text="对应桌上从左到右第几个酒杯", bg=PANEL, fg=MUTED,
                 font=FONT_SMALL).grid(row=0, column=2, sticky="w",
                                       padx=(8, 12), pady=(10, 4))

        tk.Label(glasses, text="酒杯度数", bg=PANEL, fg=FG, font=FONT).grid(
            row=1, column=0, sticky="w", padx=(12, 8), pady=4)
        self.var_glass_value = tk.StringVar(value="0")
        tk.Entry(glasses, textvariable=self.var_glass_value, width=8, bg=PANEL_2,
                 fg=FG, insertbackground=FG, relief="flat", font=FONT).grid(
            row=1, column=1, sticky="w", pady=4)
        buttons = tk.Frame(glasses, bg=PANEL)
        buttons.grid(row=1, column=2, sticky="e", padx=(8, 12), pady=4)
        self.btn_glass_set = self._small_button(
            buttons, "设置", lambda: self._apply_glass(""))
        self.btn_glass_set.pack(side="left", padx=2)
        self.btn_glass_add = self._small_button(
            buttons, "累加", lambda: self._apply_glass("Add"))
        self.btn_glass_add.pack(side="left", padx=2)
        self.btn_glass_reset = self._small_button(
            buttons, "还原", lambda: self._apply_glass("Reset"))
        self.btn_glass_reset.pack(side="left", padx=2)

        self.glass_list_label = tk.Label(glasses, text=glass_list_text([]),
                                         bg=PANEL, fg=MUTED, font=FONT_SMALL,
                                         anchor="nw", justify="left",
                                         wraplength=520)
        self.glass_list_label.grid(row=2, column=0, columnspan=3, sticky="w",
                                   padx=12, pady=(6, 10))

        tk.Label(root, text="提示：先启动游戏；模组加载后此处会自动连接。",
                 bg=BG, fg=MUTED, font=FONT_SMALL).pack(fill="x", padx=18, pady=(6, 10))

    def _panel(self, parent):
        frame = tk.Frame(parent, bg=PANEL, highlightbackground=BORDER,
                         highlightthickness=1)
        frame.pack(fill="x", padx=16, pady=6)
        return frame

    def _check(self, parent, text, variable, name):
        return tk.Checkbutton(
            parent, text=text, variable=variable,
            command=lambda: self._toggle(name, variable),
            bg=PANEL, fg=FG, selectcolor=PANEL_2, activebackground=PANEL,
            activeforeground=FG, anchor="w", font=FONT, bd=0,
            highlightthickness=0, cursor="hand2")

    def _button(self, parent, text, command, accent=False):
        background = ACCENT if accent else PANEL_2
        active = ACCENT_ACTIVE if accent else "#3a3a45"
        return tk.Button(parent, text=text, command=command, bg=background,
                         fg=FG, activebackground=active, activeforeground=FG,
                         relief="flat", bd=0, font=FONT, cursor="hand2",
                         padx=12, pady=7)

    def _small_button(self, parent, text, command):
        return tk.Button(parent, text=text, command=command, bg=PANEL_2, fg=FG,
                         activebackground="#3a3a45", activeforeground=FG,
                         relief="flat", bd=0, font=FONT_SMALL, cursor="hand2",
                         padx=10, pady=4)

    # -- actions -----------------------------------------------------------

    def _toggle(self, name, variable):
        if self.updating:
            return
        self.ipc.send("setstate %s %d" % (name, 1 if variable.get() else 0))

    def _action(self, name):
        self.ipc.send("action %s" % name)

    def _apply_number(self, key, variable):
        try:
            value = int(variable.get().strip())
        except ValueError:
            return
        if value <= 0:
            return
        self.ipc.send("set %s %d" % (key, value))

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

    def _apply_topmost(self):
        self.root.attributes("-topmost", bool(self.var_topmost.get()))

    # -- status loop -------------------------------------------------------

    def _poll(self):
        data = read_status()
        connected = data is not None
        self.conn_label.configure(
            text="已连接" if connected else "未连接（请先启动游戏）",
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

        player_current = as_int("player_current")
        player_max = as_int("player_max")
        player_busted = as_int("player_busted") == 1
        fam_current = as_int("fam_current")
        fam_max = as_int("fam_max")
        fam_busted = as_int("fam_busted") == 1

        self.player_label.configure(
            text="玩家醉度：%d / %d%s" % (player_current, player_max,
                                         "（已醉倒）" if player_busted else ""),
            fg=RED if player_busted else FG)
        self.fam_label.configure(
            text="恶魔醉度：%d / %d%s" % (fam_current, fam_max,
                                         "（已醉倒）" if fam_busted else ""),
            fg=RED if fam_busted else FG)
        self.progress_label.configure(
            text="金币 %d ｜ 生命 %d / %d ｜ 等级 %d ｜ 回合 %d" % (
                as_int("coins"), as_int("lp_current"), as_int("lp_max"),
                as_int("player_level"), as_int("round")))
        hand = data.get("hand", "-") or "-"
        glasses = data.get("glasses", "-") or "-"
        self.details_label.configure(text="手牌：%s\n酒杯：%s" % (hand, glasses))
        glass_entries = parse_glasses(data)
        self.glass_count = len(glass_entries)
        self.glass_list_label.configure(text=glass_list_text(glass_entries))

        self.updating = True
        try:
            self.var_never.set(as_int("toggle_neverBust") == 1)
            self.var_sober.set(as_int("toggle_sober") == 1)
            self.var_esp.set(as_int("toggle_esp") == 1)
            self.var_coinlock.set(as_int("toggle_coinLock") == 1)
        finally:
            self.updating = False


def main():
    root = tk.Tk()
    TrainerUI(root)
    root.mainloop()


if __name__ == "__main__":
    main()
