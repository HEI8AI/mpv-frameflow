# FrameFlow for mpv

**轻量视频播放器，也是随手可用的精确剪辑工具。**  
Windows 上基于 mpv + uosc 的播放器增强配置，无需在审阅视频时反复切换剪辑软件。

[安装](#安装) · [快速上手](#快速上手) · [快捷键](#快捷键) · [导出规则](#导出规则) · [原理与依赖](#原理与依赖) · [排错与卸载](#排错与卸载)

> FrameFlow is an independent mpv configuration overlay for Windows, offering precise multi-range trimming, hold-to-scrub gestures and FFmpeg-based export. It is not a standalone player or an official mpv/uosc release.

## 功能

| 功能 | 说明 |
| --- | --- |
| 边看边剪 | Q/E 设置片段边界，W 独立切分，不需要额外打开剪辑软件 |
| 多片段管理 | 互不重叠的片段，支持鼠标单选、多选、删除、撤销、重做 |
| 精确定位 | 逐帧前进/后退、分割线点击跳转、底部 25% 扩展拖动区 |
| 画面手势 | 单击播放/暂停，按住左右移动持续快进/后退；松开时按播放/剪辑模式处理 |
| 导出 | 1 合并、2 逐段，按选区导出；未切割时整片导出 |
| 倍速与静音 | S 进入变速模式，双击倍速控件恢复 1x；R 切换静音 |
| 多文件合并 | 管理窗口支持拖入多个文件、调整顺序和逐个裁剪 |
| 中文界面 | 基于 uosc 的简洁布局和中文菜单 |

**输出为新 MP4，保留原始视频。** 裁剪、变速和合并使用 FFmpeg 重新编码，不是无损流复制工具。

## 安装

### 1. 准备环境

当前测试环境：Windows 11、mpv 0.42.0、uosc 5.13.0、Windows PowerShell 5.1。其他系统和版本未进行完整兼容性验证。

| 依赖 | 下载 / 作用 |
| --- | --- |
| mpv 0.42.0 | [官方安装指南](https://mpv.io/installation/)；[Windows 构建](https://github.com/shinchiro/mpv-winbuild-cmake/releases) |
| uosc **5.13.0** | [固定版本发行页](https://github.com/tomasklaen/uosc/releases/tag/5.13.0)，下载 uosc.zip |
| FFmpeg / FFprobe | [FFmpeg 官方下载页](https://ffmpeg.org/download.html#build-windows)，使用含 libx264 的 Windows 构建 |
| Quick Cut（可选） | [wha4up/quick_cut](https://github.com/wha4up/quick_cut)，独立剪辑台；不安装也能使用 FrameFlow 核心功能 |

安装 mpv 后，将 FFmpeg 的 bin 目录加入用户 PATH，重新打开 PowerShell，验证：

~~~powershell
ffmpeg -version
ffprobe -version
ffmpeg -hide_banner -encoders | Select-String libx264
~~~

### 2. 安装 uosc

打开 mpv 配置目录（按 Win+R 输入）：

~~~text
%APPDATA%\mpv
~~~

如目录不存在，先创建。将 uosc 5.13.0 的 uosc.zip 解压到此目录，保留压缩包原始目录结构，确认存在：

~~~text
mpv/
  scripts/uosc/main.lua
  scripts/uosc/elements/
  scripts/uosc/lib/
  fonts/
~~~

如果使用便携版 mpv，配置目录通常为 mpv.exe 旁的 portable_config 文件夹。建议先确认原始 uosc 正常工作。

### 3. 下载并安装 FrameFlow

从 [项目主页](https://github.com/HEI8AI/mpv-frameflow) 选择 Code → Download ZIP，或下载 [main 分支 ZIP](https://github.com/HEI8AI/mpv-frameflow/archive/refs/heads/main.zip)。解压后完全退出 mpv，在项目目录中打开 PowerShell。

~~~powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
~~~

便携版示例（将路径换成实际配置目录）：

~~~powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -ConfigDir "D:\Apps\mpv\portable_config"
~~~

安装器检查 uosc 固定版本和编码器，复制配置覆盖层，记录备份与新增文件。不会下载或替换 mpv.exe，不需要管理员权限。mpv.conf、input.conf 与 script-opts/uosc.conf 会被替换为 FrameFlow 配置，旧文件均备份。建议已有复杂个人配置的用户先用独立配置目录试用。

启动 mpv 并打开本地视频，即可使用。

## 快速上手

### 剪出两个不连续的片段

1. 在播放头位于所需起点时按 Q，建立一个自动延伸到尾帧（或下一片段之前）的范围。
2. 到所需终点按 E，只调整该段终点。Q/E 在已有范围内只修边，不会切分。
3. 在空白时间区再次按 Q，创建另一段；也可按 E 从上一片段之后或首帧创建前缀范围。
4. 如需从现有片段中间分成两段，将播放头定位到该处按 W。
5. 不选中任何片段，按 1 将全部范围拼成一个 MP4，或按 2 输出多个 MP4。

例如一段 12 秒视频，保留 [2s, 4s) 和 [8s, 12s)，按 1 输出约 6 秒合并视频；按 2 分别输出约 2 秒和 4 秒的视频。

### 播放与定位

- 普通播放时，拖动时间轴或画面，松开后恢复原播放状态。
- 剪辑模式下拖动定位后停在当前帧；Q 成功设置起点后主动播放，E/W 操作后暂停。
- 空格主动开始播放时退出剪辑模式，Ctrl+空格可以手动切换。
- 中央画面：短按释放切换播放/暂停；横向拖动超过阈值后开始持续移动，位移越远速度越快，回到起点附近停住。松开才结束手势。
- 底部约 25% 区域保留绝对位置拖动，点击分割线快速跳转且不选择导出片段。

## 快捷键

| 按键 | 功能 |
| --- | --- |
| Space | 播放/暂停，播放结束后从头播放 |
| Ctrl+Space | 切换播放/剪辑模式 |
| Q | 设置起点；空白区创建范围至下一段之前或尾帧 |
| W | 从播放头处切分，保留两侧 |
| E | 设置终点；空白区创建范围从上一段之后或首帧开始 |
| S | 进入/退出变速模式 |
| A / D（变速模式） | 减速 / 加速 0.1x |
| A / D（普通模式） | 前进 / 后退一帧（A 前进、D 后退，保留原映射） |
| 左 / 右方向键 | 后退 / 前进一帧 |
| 上 / 下方向键 | 后退 / 前进 3 秒 |
| 小键盘 4 / 6 | 后退 / 前进一帧；变速模式时减速 / 加速 |
| 小键盘 8 / 2 | 前进 / 后退 3 秒 |
| 小键盘 7 / 9 | 上一个 / 下一个文件 |
| R | 静音 / 恢复声音 |
| 1 | 合并导出 |
| 2 | 按序逐段导出 |
| Backspace / Delete | 删除当前片段 |
| Ctrl+Z / Ctrl+X | 撤销 / 恢复 |
| Esc | 取消片段选区 |
| C | 可选 Quick Cut 剪辑台（需要另装插件） |
| F9 / 鼠标右键 | uosc 菜单 |
| Ctrl+Alt+P / L | 播放结束停留尾帧 / 单文件循环 |

| 鼠标 | 功能 |
| --- | --- |
| 画面单击 | 播放/暂停 |
| 画面按住左右拖 | 向左持续快退 / 向右持续快进 |
| 时间轴拖动 | 精确定位，不自动选择导出片段 |
| 分割线单击 | 跳到精确边界并暂停 |
| 片段单击 | 单选或取消；点击另一片段替换选区 |
| Ctrl+片段单击 | 加入或移除指定片段 |
| 倍速器双击 | 恢复 1.0x |

## 导出规则

| 主动选区 | 按 1 | 按 2 |
| --- | --- | --- |
| 未创建片段 | 整片导出 | 整片导出 |
| 已创建片段，无选中 | 合并全部范围 | 逐段导出全部范围 |
| 单选 | 仅该片段 | 仅该片段 |
| 多选 | 合并选中范围 | 逐段导出选中范围 |

播放头所在范围仅是编辑目标，不会自动变成导出选区。导出应用当前播放倍速和静音设置，默认按时间顺序；若在管理窗口中重新排序，则按保存顺序。单源多段导出使用 H.264/AAC（静音时无音轨），文件名只加一个处理方式前缀，重名自动追加序号，输出位于源文件目录。多文件合并使用独立合并器，具体输出参数与单源导出不同。不会覆盖输入文件。

## 原理与依赖

- **mpv**：播放、时间位置、帧步进、倍速以及 Lua 脚本接口。
- **uosc 5.13.0**：界面与鼠标事件。FrameFlow 修改 Timeline.lua、Speed.lua 和 utils.lua，增加手势分类模块。
- **自定义 Lua 脚本**：不重叠的片段管理、导出选区、撤销/恢复、快捷键、播放状态与目录导航。
- **FFmpeg / FFprobe**：执行 trim、变速、concat 和编码；导出后校验时长。
- **Windows PowerShell / WinForms**：多片段排序和多文件合并管理窗口。
- **Quick Cut 1.2（可选）**：另一个独立剪辑插件。FrameFlow 核心 Q/E/W 和 1/2 导出不依赖它。

~~~text
profile/
  mpv.conf, input.conf
  script-opts/uosc.conf
  scripts/                  自定义 Lua、uosc 覆盖层
  brocin-tools/             按需启动的管理器
  brocin_merge_trim_preview.lua
tests/                      手势与实际导出测试
install.ps1                 安装与备份
uninstall.ps1               从指定备份恢复
~~~

部分内部脚本保留历史 brocin_ 命名，属于模块标识，并非外部业务依赖。

## 排错与卸载

| 现象 | 检查 |
| --- | --- |
| 没有界面或时间轴 | 检查 uosc 5.13.0 的完整目录和字体是否正确解压；确认使用的是安装目标配置目录 |
| 1/2 导出失败 | 检查 PATH 中的 ffmpeg/ffprobe、libx264、源文件目录写权限 |
| 快捷键冲突 | 暂时停用第三方同键绑定；检查 input.conf 和其它自动加载脚本 |
| 更新 uosc 后异常 | 重新安装固定版 uosc 5.13.0，再安装 FrameFlow；不要直接覆盖为其他版本 |
| C 无法打开 | Quick Cut 未安装时不影响核心功能 |
| 需要诊断日志 | 用 mpv.exe --log-file=frameflow.log "sample.mp4" 启动；分享日志前移除个人路径和其他隐私信息 |

卸载或恢复旧配置：退出 mpv，在项目目录中执行（使用安装时打印的备份路径）：

~~~powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1 -BackupDir "实际备份目录"
~~~

卸载器根据安装清单恢复原有文件，仅移除本次安装新增且未被修改的文件；遇到后续手工修改会停止，避免覆盖。建议保留备份目录。

## 验证与反馈

已在上述 Windows 环境测试：播放器加载与 GPU-next 渲染、Q/E/W 边界、模式切换、选区与实际编码导出，以及手势事件模拟。测试生成的 MP4 会在结束后清理。物理鼠标、其他编解码格式、不同版本和不同系统仍需要用户验证。

开发测试运行方式见 [tests/README.md](../tests/README.md)。遇到问题欢迎通过 Issues 提交版本、复现步骤及去除隐私后的日志。

## 许可与鸣谢

采用 GNU LGPL 2.1，保留 uosc 上游作者及许可说明。详见 [LICENSE](../LICENSE) 和 [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md)。项目为独立增强配置，不包含上游二进制、字体、媒体、账号凭据或用户历史记录。

感谢 [mpv](https://github.com/mpv-player/mpv)、[uosc](https://github.com/tomasklaen/uosc)、[FFmpeg](https://ffmpeg.org/) 和 [Quick Cut](https://github.com/wha4up/quick_cut) 的开发者及贡献者。