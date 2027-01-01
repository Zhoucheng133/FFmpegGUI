# FFmpeg GUI

[中文](../README.md) · [MIT](../LICENSE)

A Flutter desktop interface for a locally installed FFmpeg executable. No separate FFprobe or site-specific downloader is required.

> [!NOTE]
> This project was mainly built through **vibe coding**. If you find an issue, feel free to open an Issue or PR.

![Queue and output settings](../demo/en/2.png)

## Workflow

1. Install FFmpeg. The app searches PATH and common installation folders. Choose the executable in Settings if the version is missing.
2. Add files, drop a folder or paste HTTP(S) links, one per line. Folder imports scan the top level only.
3. Choose conversion, compression, trimming, remuxing, audio extraction, muting, GIF creation or frame capture. Settings in the empty queue become defaults. Apply to all copies the current options to unfinished tasks.
4. Select the output directory and start the queue. Existing filenames receive a numeric suffix. Stopping discards the unfinished file. The task menu provides individual runs, logs and access to completed files.

Choose 4K, 1440p, 1080p, 720p or 480p, or type the dimensions directly. Leave one dimension blank to keep the aspect ratio. Select Original to clear both fields.

Times accept seconds or HH:MM:SS.sss. End times refer to the original timeline. Set an end time for live streams. Track indices start at zero. Remux and mute use stream copy, so container compatibility and keyframe boundaries matter. Subtitle burning requires the subtitles filter. Embedded subtitle selection is limited to local input.

## Links

Auto mode sends common media URLs directly to FFmpeg and checks the response type for other addresses. Use direct mode for single-use URLs. Web page mode checks video, audio, source and Open Graph tags in static HTML up to 2 MiB. Script-based players, authentication and DRM are unsupported. HLS, DASH and available encoders depend on your FFmpeg build. Hardware encoding also requires a compatible device and drivers.

## Development

The repository includes macOS, Windows and Linux targets. macOS requires 12.0 or later and CocoaPods. Tested with Flutter 3.41.6, Dart 3.11.4 and FFmpeg 7.1.

```sh
flutter pub get
flutter run -d macos
flutter analyze
flutter test
dart run tool/smoke.dart --offline
```

Omit --offline to additionally exercise direct URLs, HTML and HLS through a temporary loopback HTTP server. The smoke test requires libx264, AAC, libmp3lame, HLS and subtitle support.
