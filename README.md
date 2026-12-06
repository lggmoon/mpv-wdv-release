# mpv-wdv 静态包

本仓库只做一件事：发布 **mpv-wdv** 的最新静态构建。旧版本不保留，下载地址永远指向最新一版。

## 下载

每次只保留最新一版，文件名与 [mpv-wdv](https://github.com/lggmoon/mpv-wdv) 的静态包一致：`mpv-wdv-x86_64-<构建日期>-g<提交>.zip`。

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

## 关于 DV

- 包内若有 `mpv-wdv-clean.exe`，DV 退出走"播放器 + helper"双进程链；缺失时降级为进程内 `SET SDR`，驱动账本可能残留 mode 7，下次进入会自动清掉。
- 杜比视界输出依赖显卡驱动和电视端能力，仅 Windows 10/11 + HDR 链路可用。SDR/HDR10 播放不受影响。

## 许可

GPLv2+，与 mpv 一致。源码、问题反馈：[lggmoon/mpv-wdv](https://github.com/lggmoon/mpv-wdv)。
