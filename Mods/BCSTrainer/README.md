# BCSTrainer - 酒鬼女神的酒诡 修改器

适用于 `PUKEY_GODDESS_SHOT_TRICK` 1.0.1（UE 5.8 Shipping，Steam AppID 4150720）。
仅用于单机模式；游戏本身没有反作弊组件，修改不会影响多人环境。

## 安装

1. 安装 UE4SS v4.0.0（https://github.com/UE4SS-RE/RE-UE4SS/releases）到游戏
   `Binaries/Win64`（`dwmapi.dll` + `ue4ss/`）。
2. 在仓库根目录运行 `Mods/install.ps1`（自动定位 Steam 库；
   `-GameDir <路径>` 指定；`-Uninstall` 卸载）。
3. 启动游戏，UE4SS 会自动加载本模组。

## 运行方式

修改器以 UE4SS Lua 模组形式运行：

- 游戏启动时由 UE4SS 自动加载 `ue4ss/Mods/BCSTrainer`。
- 启动游戏后会额外出现一个 UE4SS 控制台窗口，修改器的开关提示会打印在这里。
- 热键仅在游戏窗口或 UE4SS 控制台窗口处于前台时生效。

## 热键

| 按键 | 功能 |
|------|------|
| F1 | 开关：玩家永不醉倒（酒量上限改为 9999，可以正常醉酒但不会爆；关闭时恢复开启前的上限） |
| F2 | 开关：玩家保持清醒（醉度持续清零） |
| F3 | 恶魔立即醉倒（调用游戏自身的 Bust，对局中直接判胜） |
| F4 | 恶魔醉度拉满（下一次判定时自然醉倒） |
| F5 | 金币增加 1000（游戏内上限 999） |
| F6 | 生命点 +1 |
| F7 | 打印当前状态（玩家/恶魔醉度、金币、生命、回合、酒杯与手牌度数） |
| F8 | 关闭所有开关 |
| F9 | 开关：酒杯透视（揭示桌上所有酒杯，并持续列出手牌/酒杯的酒精度数） |

F1 / F2 / F9 是开关，再按一次关闭；其余为一次性动作。

### 酒杯透视说明

- 开启后每 0.5 秒对桌上每个 `BCS_Glass` 调用游戏自身的 `OpenToPlayer()`，让游戏 UI
  显示真实度数；同时把 `bIsKnownToPlayer` 置为 true。
- 手牌（`MainGameSubsystem.PlayerDrinkHand`）和桌上酒杯的 `Alcohol` / `FinalAlcohol`
  会输出到 UE4SS 控制台（按 F7 或打开 F9 时）。
- 若游戏允许屏幕调试文字，F9 开启期间会在屏幕左上角持续显示汇总；否则只写控制台。

## 单杯度数修改（IPC）

桌面/注入 UI 通过文件 IPC 调用，命令格式与既有 action 相同：

| 命令 | 作用 |
|------|------|
| `action glassAlcohol <序号> <值>` | 把桌上第 <序号> 个酒杯的度数改为 <值>（0..999） |
| `action glassAlcoholAdd <序号> <值>` | 在第 <序号> 个酒杯当前度数上 +<值> |
| `action glassAlcoholReset <序号>` | 还原该杯度数：优先撤销本修改器对它的改动（记住首次编辑前的值） |

说明：

- 序号 = 桌上从左到右第几个：按游戏摆放组件 `GlassPlacementHandler.GlassesOnBoard` 的数组顺序枚举（F9 透视同序）。
- 写入的是该酒杯 `DrinkData` 资产的 `Alcohol` / `FinalAlcohol` / `ResultAlcohol`，
  三个字段保持一致，喝下这杯时按新度数计入醉度。
- 状态文件新增 `glass_count` 与 `glass_<n>` 明细行
  （`序号|label|alcohol|final|result|opened|known|资产名`），UI 据此显示列表。
- 常规对局每个酒杯是独立资产；若日志出现 `shared by N glass(es)`，
  说明这杯资产被 N 个杯子共用，改动会同时影响它们。
- 度数上限 999；不在对局中或序号越界时模组会打印提示并跳过。
- 实测（2026-12-12）：每杯是子系统复制的独立资产（`BCS_DrinkDataAsset_xxx`），修改互不影响；
  游戏自身的 `ResetToDefault()` 只恢复 `Alcohol` 模板值、不恢复 `FinalAlcohol`，
  因此「还原」改为撤销修改器的改动（按酒杯实例记录编辑前三字段的值，上限 128 杯缓存）。

## 桌面悬浮修改器（推荐）


路径：Release 分发包里的 `Overlay-Desktop\BCSOverlayDir\BCSOverlayDir.exe`
（源码：`UI/overlay.py`，仓库：https://github.com/KaguyaRing/GoddessShotTrainer → Releases）

1. 先启动游戏（建议无边框或窗口模式）。
2. 运行 `BCSOverlayDir.exe`，修改器面板会浮在游戏上方。
3. `INSERT` 显示/隐藏面板；按住标题拖动位置；`✕` 关闭。

面板功能：

- 开关：玩家永不醉倒、玩家保持清醒、酒杯/手牌透视、硬币锁定（低于 999 自动补满）。
- 单杯度数：对应 IPC `action glassAlcohol/glassAlcoholAdd/glassAlcoholReset`。
- 按钮：恶魔立即醉倒、恶魔醉度拉满、金币 +1000、生命 +1、关闭全部功能。
- 状态区实时显示玩家/恶魔醉度、金币、生命、等级、回合、手牌与酒杯度数。

通信方式：面板与 UE4SS 模组通过
`%LOCALAPPDATA%\PUKEY_GODDESS_SHOT_TRICK\Saved\BCSTrainer_*` 文件交换命令和状态。
面板本身不注入游戏、不读写游戏内存；游戏窗口失去焦点时也能操作。

注意：全屏独占模式下置顶窗口可能不可见，请使用无边框/窗口模式。

## 游戏内叠加层（DXGI + ImGui）

源码：https://github.com/KaguyaRing/GoddessOverlay；产物在 Release
分发包的 `Overlay-InGame\`（`GoddessOverlay.dll` + `GoddessInjector.exe`）。

1. 启动游戏（默认 D3D11，无边框/窗口模式）。
2. **以管理员身份运行** `GoddessInjector.exe`（Steam/游戏是提权进程，必须 UAC）。
3. 叠加层默认显示，渲染在游戏帧缓冲内；`INSERT` 显隐，拖动标题移动。

功能与悬浮窗一致，并额外提供醉度输入框：

- 输入数值 + `恶魔醉度` / `玩家醉度`：把对应醉酒度设为该值（会自动抬高上限，避免被游戏钳制/立即醉倒）。
- 勾选 `累加` 后同样按钮变为“当前醉度 + 数值”。
- 快捷预设 10 / 50 / 100 / 500；数值限制 0..666，累加超过后硬钳制在 666/667
  （实测连续加到 10000 会导致游戏崩溃，故设上限）。
- 等级输入 + `恶魔等级`/`玩家等级`：直接设置状态组件的 `Level`（当前醉度不等于经验）。
- 勾选 `模拟真实饮用` 后，醉度按钮会同时累计 `TotalAlcoholConsumed`、本局饮酒量，
  并按等级阈值提升 `Level`，让游戏按真实饮用记账。

每次重启游戏后需要重新运行一次注入器。日志：
`%LOCALAPPDATA%\PUKEY_GODDESS_SHOT_TRICK\Saved\GoddessOverlay.log`。
卸载：退出游戏后删除注入器与 DLL 即可；不修改游戏文件。

> 说明：尝试过把该 DLL 作为 UE4SS C++ 模组加载，但 UE4SS v4 在加载不符合其 SDK ABI 的
> DLL 时会崩溃，因此已禁用 `GoddessOverlayCpp`（mods.txt 中为 0），改用提权注入器。

## 配置

编辑 `ue4ss/Mods/BCSTrainer/Scripts/config.lua` 可修改热键、玩家酒量上限、金币增加量、
生命增加量和轮询间隔。修改后需重启游戏生效。

## 卸载

1. 删除游戏目录下的 `PUKEY_GODDESS_SHOT_TRICK/Binaries/Win64/ue4ss/Mods/BCSTrainer`。
2. 如需完全移除 UE4SS，删除同目录下的 `dwmapi.dll` 和 `ue4ss` 文件夹。
3. 存档、pak 和游戏本体不会被修改。

## 说明

- 修改器只通过 UE4SS 的反射接口读写 UObject 属性，不直接扫描或修补内存。
- 所有功能在对象不存在（例如不在对局中）时会安全跳过并在控制台提示。
- F3 依赖游戏自身的 `Bust()` 流程；请在对局中按，回合结束后会自动进入结算。
- 日志与控制台输出均为 ASCII，便于在 Windows 控制台中阅读。
