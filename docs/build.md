# 编译和维护

在 Windows 64 位下，从仓库根目录运行：

~~~powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\installer\build.ps1
~~~

使用系统 .NET Framework C# 编译器生成 dist/FrameFlow-Setup-x64.exe 和 SHA256SUMS.txt，不需要 Inno Setup 或其他打包工具。EXE 内嵌项目配置和安装脚本；安装时从固定版本的官方/上游发行地址获取播放器、uosc、FFmpeg，并按 installer/dependencies.json 校验 SHA-256。

应用安装到当前用户 LocalAppData/Programs/FrameFlow。FrameFlow.exe 启动独立配置的 mpv，并为该进程设置本地 FFmpeg PATH；不改系统 PATH 或默认应用。右键打开方式通过 HKCU 的 Applications、OpenWithProgids 和 RegisteredApplications 注册。卸载只处理 FrameFlow 自己的目录和注册项。

不在仓库或发行资产中重新分发第三方程序、字体或媒体。构建缓存和输出目录不提交 Git。

原来的配置覆盖安装方式仍可使用：参见 [详细说明](manual.md)。它与一键安装版的独立目录不同。

验证：已经下载并核对三个固定版本依赖，使用已校验缓存完成完整安装，检查文件关联和原默认应用，实际通过 FrameFlow.exe 打开测试视频并使用安装目录内 FFmpeg 导出；测试文件自动删除。未模拟真实资源管理器鼠标点击或 Windows 10 环境。安装包暂未代码签名。