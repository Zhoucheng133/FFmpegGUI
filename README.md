# FFmpeg GUI

<img src="assets/icon.svg" width=100 />

[English](documents/en.md) · [MIT](LICENSE)

基于 Flutter 的桌面音视频处理工具。调用本机 FFmpeg，不捆绑可执行文件，也不需要 FFprobe 或站点下载器。

> [!NOTE]
> 本项目主要由 **Vibe Coding** 完成。如果你发现问题，欢迎提交 Issue 或 PR。

![任务队列和输出设置](demo/cn/2.png)

## 使用

1. 安装 FFmpeg。应用会从 PATH、常用安装目录和用户目录下的 ffmpeg 文件夹查找。右上角显示检测到的版本，也可在「设置」中选择可执行文件。
2. 拖入文件或文件夹，或选择「添加链接」。文件夹只扫描第一层。空队列时调整的参数将作为新任务的默认配置。
3. 选中任务并设置输出参数。可用「应用到全部」统一未完成任务的配置。输出名称无需填写扩展名。
4. 选择输出目录，点击「开始处理」。任务按顺序执行，点击任务旁的菜单可单独运行、查看日志或打开结果。重名文件自动编号。停止会丢弃当前未完成的输出，已完成的文件保留。

| 功能 | 说明 |
| --- | --- |
| 视频转码、压缩 | 可选 4K、1440p、1080p、720p、480p 或手动输入宽高。只填一边时按比例缩放，选择「原始尺寸」可清除宽高。压缩预设使用 CRF 28 和 128 kbps 音频，最终体积取决于素材 |
| 片段剪辑 | 输入秒数或 HH:MM:SS.sss，结束时间是相对原片开头的时间点 |
| 转封装、去除声音 | 复制原流。转封装保留音视频和字幕，去除声音只保留所选视频轨道。目标容器需要兼容原编码，裁切受关键帧限制 |
| 提取音频 | MP3、M4A、AAC、WAV、FLAC、Opus，可调声道、音量及有损输出码率 |
| 制作 GIF、截取画面 | 调色板 GIF 默认取前 5 秒。可按指定时间导出 JPG、PNG 或 WebP |

高级设置中可选择轨道（从 0 开始）并烧录字幕。内嵌字幕仅用于本地输入，外挂文本字幕支持 SRT、ASS、SSA、VTT，需要 FFmpeg 支持 subtitles 滤镜。硬件编码还需设备和驱动支持。

## 网页和媒体链接

- 每行输入一个 HTTP(S) 地址。自动模式直接处理常见媒体扩展名、HLS 和 DASH，其余地址按响应类型识别。可手动选择「媒体直链」避免对签名链接预先发起请求。
- 网页模式从静态 HTML 的 video、audio、source 或 Open Graph 媒体字段选择首个匹配地址，支持相对路径。网页上限 2 MiB。不会运行网页脚本，不支持登录态、DRM 或站点专用解析。
- HLS、DASH 以及可选编码器取决于本机的 FFmpeg 构建。直播请先设置结束时间。没有总时长时进度条以不定进度显示。
- 链接及队列只保存在当前会话中。请仅处理有权访问和保存的媒体。

## 开发和验证

项目包含 macOS、Windows、Linux 桌面工程。macOS 最低版本为 12.0，使用 CocoaPods。开发时使用 Flutter 3.41.6、Dart 3.11.4 和 FFmpeg 7.1。

```sh
flutter pub get
flutter run -d macos
flutter analyze
flutter test
dart run tool/smoke.dart --offline
```

移除最后一条命令的 --offline 选项，可用临时回环 HTTP 服务验证直链、网页和 HLS。脚本使用临时目录，要求 FFmpeg 支持 libx264、AAC、libmp3lame、HLS 和字幕滤镜。
