# FrameFlow

基于 mpv 的播放器，顺手就能剪视频。

平时看素材，遇到想留的片段，按 Q、E 标记一下，按 1 或 2 就能导出。省得再打开剪辑软件。

## 怎么装

**[直接下载 FrameFlow 安装包（Windows 64 位）](https://github.com/HEI8AI/mpv-frameflow/releases/download/v0.2.0/FrameFlow-Setup-x64.exe)**

1. 下载 EXE，双击，点「一键安装」。
2. 装好后，右键视频 → 打开方式 → FrameFlow。
3. 如果想以后都用它打开，可以在 Windows 的打开方式里自行设为默认。

mpv、uosc、FFmpeg 都会自动装好，不用自己配置。第一次安装需要联网下载约 76 MB，之后播放本地视频不需要联网。不覆盖原来的播放器和 mpv 配置。

如果打开方式里暂时没显示 FrameFlow，点「选择其他应用」→「在电脑上选择应用」，选择：

    %LOCALAPPDATA%\Programs\FrameFlow\FrameFlow.exe

安装包暂未签名。可在 [发行页](https://github.com/HEI8AI/mpv-frameflow/releases/tag/v0.2.0) 下载 SHA-256 校验文件；请仅从本项目发行页下载，不需要关闭系统安全保护。

## 怎么用

### Q、E 不用成对按

- 想保留视频后半段？找到起点按 Q，终点自动设到视频末尾。
- 想保留前半段？找到终点按 E，起点自动设到视频开头。
- 中间已经有其他片段时，会自动以相邻片段的边界为限，不会重叠。
- 在已有片段里再按 Q 或 E，只改这段的起点或终点；想切成两段才按 W。
- Q 标完起点后继续播放，E 标完终点后暂停，方便接着剪。

比如一个 10 秒的视频，想留最后 3 秒，拖到第 7 秒按 Q，再按 1 就行。不用再拖到末尾按 E。


| 按键 | 干什么 |
| --- | --- |
| 空格 | 播放 / 暂停 |
| Q | 设置起点，空白处自动补上终点 |
| E | 设置终点，空白处自动补上起点 |
| W | 从当前位置切一刀 |
| 1 / 2 | 合并导出 / 按顺序分开导出 |
| R | 静音 / 恢复声音 |
| S | 进入或退出变速模式 |
| A / D（变速模式） | 减速 / 加速 0.1 倍 |
| ← / → | 后退 / 前进一帧 |
| ↑ / ↓ | 后退 / 前进 3 秒 |
| Backspace | 删除当前片段 |
| Ctrl+Z / Ctrl+X | 撤销 / 恢复 |
| Ctrl+空格 | 切换播放和剪辑模式 |

鼠标也能操作：点画面播放或暂停；按住画面向左、向右拖，可以持续快退、快进；点分割线直接跳过去。点片段选中，Ctrl+点击多选。双击倍速控件回到 1 倍。

**没选片段就导出全部，选了就只导出选中的。** 没剪过的视频按 1 或 2 就是整片导出。导出生成新的 MP4，不覆盖原文件。

还有小键盘操作、多文件合并、片段排序等功能，见 [详细说明](docs/manual.md)。

## 用了什么

- [mpv](https://mpv.io/)：播放视频
- [uosc 5.13.0](https://github.com/tomasklaen/uosc)：播放器界面和时间轴
- [FFmpeg](https://ffmpeg.org/)：裁剪、变速、合并和导出

在这些基础上加了剪辑和鼠标操作。Quick Cut 是可选的独立插件，这个安装包不需要它。

## 其他

目前在 Windows 11 64 位上测试通过。Windows 10 需要支持 tar.exe，其他系统暂未验证。卸载在 Windows 设置 → 应用 → 已安装的应用里找 FrameFlow。

遇到问题可以在 [Issues](https://github.com/HEI8AI/mpv-frameflow/issues) 留言。自己改源码或编译安装包看 [开发说明](docs/build.md)。

许可证：[LGPL-2.1](LICENSE) · [第三方声明](THIRD_PARTY_NOTICES.md)