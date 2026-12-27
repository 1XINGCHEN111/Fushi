# BUG-6400 有声书面板走时开销

本目录保留独立的 Flutter 测量入口、原始数据与汇总脚本。样本使用仓库自带图标作封面和合成的目录、句子、文件名。没有使用真实书库或音频。

## 读取结果

在 PowerShell 7 中进入本目录执行 `./summarize.ps1 | Format-Table`。原始数据在 `paired.json`。其中 `base` 为提交 `6da2a1be1340d141e953ed8331c2cfeb57afe83b` 的面板，`live` 为本次修改后的面板。表格分位数汇总每组 200 次原始微秒数，用最邻近秩法。每组后缀为 10 的列统计另外 10 次刷新，均按轮列出不同取值。

## 复测

在已按仓库说明初始化的独立工作树运行，Flutter 版本为 3.50.3。把本目录解压到仓库根下的 `.codex-test/audiobook6400/reproduce/`。在仓库根目录用 PowerShell 7 执行以下命令。

```powershell
$dir = 'fushi/test/reader/.codex-test'
New-Item -ItemType Directory -Force -Path $dir | Out-Null
Copy-Item -LiteralPath '.codex-test/audiobook6400/reproduce/panel_measure_test.dart' -Destination $dir
git show 6da2a1be1340d141e953ed8331c2cfeb57afe83b:fushi/lib/src/reader/reader_audiobook_panel.dart | Set-Content -Encoding utf8 -LiteralPath "$dir/reader_audiobook_panel_before.dart"
if ($LASTEXITCODE -ne 0) { throw 'Missing baseline revision' }
Push-Location fushi
try {
  dart tool/heavy.dart -- flutter test test/reader/.codex-test/panel_measure_test.dart --dart-define=COMPARE_PANELS=true --no-pub -r expanded --concurrency=1
  if ($LASTEXITCODE -ne 0) { throw 'Measurement failed' }
} finally {
  Pop-Location
}
./.codex-test/audiobook6400/reproduce/summarize.ps1 ./.codex-test/audiobook6400/paired.json | Format-Table
```

## 条件与局限

面板采用 600 × 1200 逻辑像素，DPR 1，80 章，关闭动画，预热封面。旧版与修改版在同一个 Flutter 测试进程中交替先后，各 5 轮。每轮、每场景先预热 10 次，再用 Stopwatch 计时 40 次 `WidgetTester.pump(Duration(seconds: 1))`，最后在关闭计时的情况下用 `debugOnRebuildDirtyWidget` 计数 10 次。播放场景每次让测试控制器的全书位置增加一秒，当前句不变。暂停时位置保持不变。空面板没有控制器。上一轮结果不参与下一轮的控件状态。

数字反映 Windows 调试测试环境中的框架处理耗时，包含测试框架自身开销。静止且没有请求帧时，测得的耗时主要来自计时器和测试框架。没有测试真实音频解码、系统合成、发布版帧时间或用户设备上的耗电量。可重复性主要看组件重建次数，绝对毫秒数会受 JIT 和机器负载影响。
