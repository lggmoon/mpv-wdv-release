# mpv-wdv

**mpv-wdv** 是基于 [mpv](https://github.com/mpv-player/mpv) 的 Windows 分支，专门解决一件事：把片子正确地送到电视上——杜比视界、HDR10、SDR 之间自动切换，不靠手动改系统设置。

上游 mpv 在 Windows 上的 HDR 输出只做到"让 Windows 开 HDR"，DV 则完全没有。mpv-wdv 在播放器内部接管了 HDMI 输出模式：识别片源类型和电视能力，选一套输出模板，进入时声明 HDR/DV 元数据，退出时把显示链路完整还原。项目代号里的 `wdv` 就是 Windows + Dolby Vision。

实现上刻意不侵入上游：所有新逻辑都放在 `dv/` 目录，对 mpv 主干的改动收敛成少量接缝，因此可以持续跟随 mpv 官方仓库更新，而不是另起一份越走越远的分支。

本仓库只做分发：发布 mpv-wdv 的最新静态构建，旧版本不保留。源码和问题反馈在 [lggmoon/mpv-wdv](https://github.com/lggmoon/mpv-wdv)。

## 主要特性

- **杜比视界**：走 TV-led 路径，支持 profile 5/7/8 的常见片源
- **逐帧决策**：`dv/out/out_plan.c` 每帧根据片源、窗口状态、电视能力，从四套模板（`SDR-Reset`、`HDR-SDR`、`HDR-Passthrough`、`Dolby-Vision`）里选一套，作为单次事务应用，不依赖 `profile-cond` 猜测
- **干净的退出链**：退出时先写回进入前的 HDR 快照，再由 `mpv-wdv-clean.exe` 及其子进程各写一次 SDR，让驱动按正确顺序做进程退出清理，最后撤 timing、还原色彩；崩溃残留的 mode 7 会在下次进场时自动清掉，避免后续 HDR10 片源紫屏
- **HDR10 / SDR 自动切换**：HDR10 走 Windows HDR 开关 + PQ 直通，SDR 回到系统默认，不做多余的 tone map
- **电视友好的交互**：独占全屏、`Alt+1/2/3/4` 窗口尺寸（`Alt+2` 回到 autofit 尺寸）、右键菜单、原生打开文件/添加外挂音轨对话框、外挂字幕与音轨
- **最小代码入侵**：DV 和电视输出的新逻辑全部集中在 `dv/` 目录，对上游 mpv 只保留必要的接缝改动（约 15 个文件），CI 的 `ci/check-seams.sh` 用预算表守住这条线，接缝只减不增
- **跟随 mpv 上游更新**：正因为接缝收敛且受预算约束，上游 mpv 的改动可以直接 merge/rebase，不必长期维护一份和主干漂移的分支
- **便携**：静态包自带 `portable_config`，解压即用，不写注册表、不依赖系统 DLL

## 下载

每次只保留最新一版，文件名与源码仓库的静态包一致：`mpv-wdv-x86_64-<构建日期>-g<提交>.zip`。

<!-- latest:start -->
| 项 | 值 |
| --- | --- |
| 版本 | `20261205-g8786a5a32` |
| 文件 | [`mpv-wdv-x86_64-20261205-g8786a5a32.zip`](https://github.com/lggmoon/mpv-wdv-release/releases/download/20261205-g8786a5a32/mpv-wdv-x86_64-20261205-g8786a5a32.zip) |
| 大小 | 64 MB |
| SHA-256 | `0f7573ef412743642a8566b3d17241a0cf2cd6e803ba9c0bcc5888c7fd78ba74` |
<!-- latest:end -->

历史版本不保留；[全部 Release](https://github.com/lggmoon/mpv-wdv-release/releases)。

## 使用

1. 解压到任意目录。不要放在 `C:\Program Files` 这类需要管理员权限的位置，否则 `portable_config` 写不进去。
2. 双击 `mpv.exe`，或把视频文件拖到窗口上。
3. `portable_config\` 随包附带：`mpv.conf`（DV/HDR 输出模板）、`input.conf`、`menu.conf`、`scripts\dialog.lua`（右键菜单的文件对话框）。
4. 需要命令行输出时用 `mpv.com`。

## 系统要求

- Windows 10/11 x64
- NVIDIA 显卡，HDMI 2.0 及以上，直连电视（经过不支持 HDR 的功放/分配器会失去 HDR/DV）
- 杜比视界需要电视端支持；没有 DV 能力的电视会自动走 HDR10/SDR
- 静态包不依赖任何外部 DLL，也不需要安装运行库

## 已知限制

- 独占全屏下，右键菜单的文件对话框（WinForms 子进程）无法显示在交换链之上，需要先退出全屏，或在窗口模式下添加文件
- `mpv-wdv-clean.exe` 必须和 `mpv.exe` 放在同一目录；缺失时 DV 退出降级为进程内 `SET SDR`，驱动账本可能残留，下次进场会自清，代价是多一帧黑
- 没有连接电视、或系统未开启 HDR 时，会降级到 SDR 输出，这是预期行为

## 文档

设计取舍、驱动行为、运行与交互说明都在源码仓库的 `docs/` 下：TV 输出框架设计（v2）、DV 驱动手册、NV-API 接口手册、运行与交互手册、fork 说明。

## 许可

GPLv2+，与 mpv 一致。随包附带的 `LICENSE.GPL` 为许可证全文。
