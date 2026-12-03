# 测试

关闭正在使用的 mpv；确保 ffmpeg/ffprobe 在 PATH。先安装配置，再从项目根目录运行。

~~~powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\verify-gesture-events.ps1 -MpvPath "C:\path\to\mpv.exe"
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\verify-export.ps1 -MpvPath "C:\path\to\mpv.exe"
~~~

便携版可追加 -ConfigDir 指定实际配置目录。若 mpv 已加入 PATH，则无需 -MpvPath。

第一个测试使用模拟鼠标事件验证单击、持续拖动、边界跳转、暂停恢复和双击倍速复位，不需要生成视频。第二个在临时目录创建测试视频，调用实际 mpv 和 FFmpeg 编码合并与分段输出，校验时长及源文件完整性；在 finally 中清理测试 MP4。日志可用于诊断，分享前检查隐私。

这些测试不替代实际鼠标、图形界面和各种媒体格式的人工测试。
另可运行 tests/verify-export-names.ps1，验证 8 种真实导出文件名、前缀优先级、重名保护及原视频完整性。

tests/verify-eof-replay.ps1：验证自然播放结束、单击重播、快速二次点击暂停及手动尾部定位。测试视频自动清理。

tests/verify-export-guard.ps1：模拟进度 HUD、退出确认、等待成功后退出、失败留在播放器和重复确认保护。

tests/verify-export-hud.ps1：检查横屏、竖屏、小窗口和准备、编码、校验、成功、失败状态，使用 FFmpeg/libass 渲染验证圆角进度界面。

tests/verify-notice-ui.ps1：验证大字操作提示、横竖屏布局、导出卡片避让、重复提示过滤、自动消失，以及 libass 渲染。
