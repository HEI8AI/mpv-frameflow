# mpv Quick Edit

Windows 上基于 mpv 0.42.0、uosc 的轻量视频审阅与精确剪辑配置。此仓库是定制层，不重新打包 mpv、FFmpeg、uosc 的上游二进制文件和字体。Quick Cut v1.2 为可选的独立剪辑台，保留 C 键入口，不包含其原始插件或用户会话。

## 安装

1. 安装 mpv 和兼容的 uosc，确保原始 uosc 已在 mpv 配置目录的 scripts/uosc 内正常运行。需要 uosc 的完整 Lua 模块、翻译、字体与辅助程序。
2. 将 FFmpeg 和 FFprobe 加入 PATH。
3. 完全退出 mpv，在 PowerShell 中运行：

    powershell -ExecutionPolicy Bypass -File .\install.ps1

默认安装至当前用户 AppData/Roaming/mpv；可通过 -ConfigDir 指定路径。安装前自动备份被替换的文件，原始视频不修改。安装器不自动下载或覆盖 mpv 程序。

## 操作

- 视频中央：单击播放/暂停，按住左右移动持续快退/快进，回到按下位置停止，释放恢复当前模式。底部 25% 为精确定位区。
- Space 播放/暂停；Ctrl+Space 切换播放/剪辑模式。播放模式定位恢复原状态，剪辑模式定位后暂停。
- Q 起点，E 终点；已有片段内只修边，空白处自动匹配邻段边界或首尾帧，不允许重叠。W 独立切分。
- 点击分割线跳转，单击片段切换选中，Ctrl+单击多选。
- 1 合并导出，2 按序导出；未主动选中时使用全部片段，未裁剪时整片导出。R 静音/恢复。
- S 倍速模式：A/D 或小键盘左右调节 0.1x；双击速度控件恢复 1x。
- Backspace 删除当前片段，Ctrl+Z 撤销，Ctrl+X 恢复。
- 合并器支持多文件拖入、调整顺序和单文件范围裁剪。
- 导出为新 MP4 文件，原视频保留。

## 源码及依赖

profile/ 为安装覆盖层，brocin-tools/ 下 PowerShell 工具按需调用，不进入 mpv 的自动加载脚本目录。修改的 uosc 模块保留上游代码结构，须与本机版本兼容。上游项目及各自许可见 https://github.com/mpv-player/mpv 和 https://github.com/tomasklaen/uosc 。不包含媒体、字体、账号凭据、历史会话、日志和业务工作区。

## 验证

已在 Windows 11 的 mpv 0.42.0 上进行键盘、选区、FFmpeg 导出与 GUI 渲染验证。tests/ 中的手势测试为模拟事件测试，不替代实际鼠标验收。测试视频应在每次验证后自动清理。