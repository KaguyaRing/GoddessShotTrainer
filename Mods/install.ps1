# BCSTrainer 模组安装 / 卸载脚本
# 用法：
#   powershell -ExecutionPolicy Bypass -File Mods\install.ps1
#   powershell -ExecutionPolicy Bypass -File Mods\install.ps1 -GameDir "D:\SteamLibrary\steamapps\common\PUKEY_GODDESS_SHOT_TRICK"
#   powershell -ExecutionPolicy Bypass -File Mods\install.ps1 -Uninstall

param(
    [string]$GameDir = "",
    [switch]$Uninstall
)

$ErrorActionPreference = "Stop"

$ModName = "BCSTrainer"
$GameFolder = "PUKEY_GODDESS_SHOT_TRICK"
$ModsRoot = Join-Path $PSScriptRoot $ModName

# 遍历 Steam 库（包括其他硬盘上的库），找到游戏目录
function Find-GameDir {
    $steamRoots = @()
    # 优先从注册表读 Steam 安装位置（不依赖环境变量）
    foreach ($rp in @("HKLM:\SOFTWARE\WOW6432Node\Valve\Steam", "HKLM:\SOFTWARE\Valve\Steam", "HKCU:\SOFTWARE\Valve\Steam")) {
        $v = (Get-ItemProperty -Path $rp -Name InstallPath -ErrorAction SilentlyContinue).InstallPath
        if ($v) { $steamRoots += $v }
    }
    $steamRoots += "${env:ProgramFiles(x86)}\Steam", "${env:ProgramFiles}\Steam", "D:\Steam", "E:\Steam"
    $steamRoots = $steamRoots | Where-Object { $_ } | Select-Object -Unique
    $candidates = @()
    foreach ($root in $steamRoots) {
        if (-not (Test-Path $root)) { continue }
        $candidates += Join-Path $root "steamapps\common\$GameFolder"
        $vdf = Join-Path $root "steamapps\libraryfolders.vdf"
        if (Test-Path $vdf) {
            $content = Get-Content $vdf -Raw
            foreach ($m in [regex]::Matches($content, """path""s+""([^""]+)""")) {
                $lib = $m.Groups[1].Value -replace '\\\\', '\'
                $candidates += Join-Path $lib "steamapps\common\$GameFolder"
            }
        }
    }
    foreach ($c in $candidates) {
        if (Test-Path (Join-Path $c "$GameFolder\Binaries\Win64")) { return $c }
    }
    return $null
}

if (-not $GameDir) {
    $GameDir = Find-GameDir
}

if (-not $GameDir) {
    Write-Host ""
    Write-Host "[!] 未找到游戏目录。请指定："
    Write-Host "    powershell -ExecutionPolicy Bypass -File Mods\install.ps1 -GameDir ""<游戏路径>"""
    exit 1
}

$win64 = Join-Path $GameDir "$GameFolder\Binaries\Win64"
$ue4ss = Join-Path $win64 "ue4ss"

if (-not (Test-Path (Join-Path $win64 "$GameFolder-Win64-Shipping.exe"))) {
    Write-Error "指定目录不像游戏目录：$win64"
    exit 1
}

if ($Uninstall) {
    $target = Join-Path $ue4ss "Mods\$ModName"
    if (Test-Path $target) {
        Remove-Item $target -Recurse -Force
        Write-Host "[ok] 已卸载：$target"
    } else {
        Write-Host "未安装，无需卸载。"
    }
    exit 0
}

if (-not (Test-Path (Join-Path $ue4ss "UE4SS.dll"))) {
    Write-Host ""
    Write-Host "[!] 未检测到 UE4SS（$ue4ss\UE4SS.dll）"
    Write-Host "    请先安装：https://github.com/UE4SS-RE/RE-UE4SS/releases 下载 v4.0.0，"
    Write-Host "    将 dwmapi.dll 和 ue4ss\ 解压到 $win64，再运行本脚本。"
    exit 2
}

$dest = Join-Path $ue4ss "Mods\$ModName"
New-Item -ItemType Directory -Force -Path $dest | Out-Null
Copy-Item (Join-Path $ModsRoot "*") $dest -Recurse -Force

# 开启模组；同时确保对其他模组的启用状态不破坏
$modsTxt = Join-Path $ue4ss "Mods\mods.txt"
if (Test-Path $modsTxt) {
    $text = Get-Content $modsTxt -Raw
    if ($text -notmatch "(?m)^\s*$ModName\s*:") {
        Add-Content $modsTxt "`r`n$ModName : 1"
    }
    $text = Get-Content $modsTxt -Raw
    $text = [regex]::Replace($text, "(?m)^\s*GoddessOverlayCpp\s*:\s*1", "GoddessOverlayCpp : 0")
    Set-Content $modsTxt $text -NoNewline
}

Write-Host ""
Write-Host "[ok] 已安装到 $dest"
Write-Host "     重新启动游戏，UE4SS 会自动加载该模组。"
