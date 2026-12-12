# 酒鬼女神的酒诡 · 修改器（GoddessShotTrainer）

PUKEY_GODDESS_SHOT_TRICK（Steam AppID 4150720，UE 5.8 Shipping）的单机修改器。
包含三部分：**UE4SS Lua 模组**（所有修改逻辑）、**桌面修改器窗口**（Python）、
**游戏内覆盖层**（ImGui 注入，源码在 [GoddessOverlay](https://github.com/KaguyaRing/GoddessOverlay)）。

不修改游戏文件、不破坏存档；通过 UE4SS 反射读写 UObject 属性。

## 功能

| 分组 | 内容 |
|------|------|
| 开关 | 玩家永不醉倒（酒量上限 9999）、玩家保持清醒、酒杯/手牌透视（自动揭示度数）、硬币锁定 |
| 按钮 | 恶魔立即醉倒、恶魔醉度拉满、金币 +1000、生命 +1、关闭全部 |
| 醉度/等级 | 设置/累加酒魄（玩家/恶魔）、等级设置、快捷预设 10/50/100/500、模拟真实饮用（计入经验） |
| 单杯度数 | 把桌上某一个酒杯的度数改掉（设置/累加/还原），序号 = 从左到右 |
| 状态 | 双方醉度/等级/金币/生命/回合、手牌与酒杯明细实时回显 |

## 安装（一来一套）

1. **安装 UE4SS**（一次性）：到 [UE4SS Releases](https://github.com/UE4SS-RE/RE-UE4SS/releases)
   下载 v4.0.0，把 `dwmapi.dll` 和 `ue4ss/` 解压到：
   `<游戏目录>\PUKEY_GODDESS_SHOT_TRICK\Binaries\Win64\`
2. **安装模组**：在本仓库根目录执行

```powershell
powershell -ExecutionPolicy Bypass -File Mods\install.ps1
```

   脚本会自动定位 Steam 库；也可 `-GameDir "游戏路径"` 指定。
   卸载：`-Uninstall`。
3. **选一个面板**：
   - 桌面惰浮窗（推荐，无需注入/无需管理员）：运行 `Overlay-Desktop\BCSOverlayDir\BCSOverlayDir.exe`
   - 游戏内面板（画进游戏）：管理员身份运行 `Overlay-InGame\GoddessInjector.exe`，`INSERT` 显隐

## 使用要点

- 单杯度数：**序号就是桌上从左到右第几杯**（与透视列表一致），填度数点设置；
  “还原”撤销本次修改。每杯是独立资产，不会污染其他酒杯。
- 酒魄/等级等值有硬上限（酒魄 666、单杯 999），写入后立即读回校验。
- 所有功能在对局外安全跳过（没有酒杯时点“设置”仅打日志）。

## 从源码构建

```powershell
# C++ 覆盖层（需 VS2022 + CMake 3.21+）
git clone https://github.com/KaguyaRing/GoddessOverlay.git GoddessOverlay
cmake -S GoddessOverlay -B GoddessOverlay/build -G "Visual Studio 17 2022" -A x64
cmake --build GoddessOverlay/build --config Release

# 桌面面板（Python 3.13 + PyInstaller）
pip install pyinstaller
pyinstaller --noconfirm --onedir --windowed --name BCSOverlayDir UI/overlay.py
```

## 演示日志

- 给任一仓库推 `v*` 标签即可触发 CI，自动构建并发布搪好的分发包。

## 免责声明

仅用于单机。请支持原作；不得将其用于联机环境。
软件按“原样”提供，不作任何担保。

## 许可证

MIT，见 [LICENSE](./LICENSE)。第三方声明见 [THIRD-PARTY-NOTICES.md](./THIRD-PARTY-NOTICES.md)。
