import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../media.dart';
import '../capabilities.dart';
import '../workspace.dart';
import '../runner.dart';
import 'style.dart';

Future<bool> confirm(BuildContext context, String title, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title, style: heading),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(c.t('取消', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

class LinksDialog extends StatefulWidget {
  final Workspace model;
  const LinksDialog(this.model, {super.key});
  @override
  State<LinksDialog> createState() => _LinksDialogState();
}

class _LinksDialogState extends State<LinksDialog> {
  final input = TextEditingController();
  LinkMode mode = LinkMode.auto;
  String? error;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void submit() {
    try {
      final sources = input.text
          .split('\n')
          .where((v) => v.trim().isNotEmpty)
          .map((v) => Source.link(v, mode))
          .toList();
      if (sources.isEmpty) throw Problem.link;
      final added = widget.model.add(sources);
      if (added == 0) {
        setState(
          () => error = context.t('链接已在队列中', 'Already in queue', '連結已在佇列中'),
        );
      } else {
        Navigator.pop(context);
      }
    } on Problem catch (e) {
      setState(() => error = context.problem(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final formats = widget.model.capabilities?.demuxers;
    final types = [
      'HTTP(S)',
      if (formats?.contains('hls') ?? true) 'HLS',
      if (formats?.contains('dash') ?? true) 'DASH',
    ].join(' / ');
    return AlertDialog(
      title: Text(t('添加链接', 'Add links', '加入連結'), style: heading),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t(
                  '支持 $types 媒体链接和包含音视频标签的网页。每行一个链接。',
                  '$types media or pages with video/audio tags. One URL per line.',
                  '支援 $types 媒體連結及含影音標籤的網頁。每行一個連結。',
                ),
                style: context.small,
              ),
              gap,
              HoverField(
                child: TextField(
                  controller: input,
                  autofocus: true,
                  minLines: 4,
                  maxLines: 6,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText:
                        'https://example.com/video.mp4\nhttps://example.com/live.m3u8',
                    errorText: error,
                  ),
                ),
              ),
              gap,
              Choice(mode, {
                LinkMode.auto: t('自动识别', 'Auto detect', '自動辨識'),
                LinkMode.direct: t(
                  '媒体直链 · 直接交给 FFmpeg',
                  'Direct media · send to FFmpeg',
                  '媒體直連 · 直接交給 FFmpeg',
                ),
                LinkMode.page: t(
                  '网页 · 查找音视频标签',
                  'Web page · find media tags',
                  '網頁 · 尋找影音標籤',
                ),
              }, (v) => setState(() => mode = v)),
              if (formats != null && !formats.contains('dash')) ...[
                gap,
                Text(
                  t(
                    '当前 FFmpeg 不支持 DASH（.mpd）。',
                    'This FFmpeg build lacks DASH (.mpd).',
                    '目前 FFmpeg 不支援 DASH（.mpd）。',
                  ),
                  style: context.small,
                ),
              ],
              gap,
              Text(
                t(
                  '直播流请在输出设置中指定结束时间。',
                  'For live streams, set an end time in output settings.',
                  '直播請在輸出設定中指定結束時間。',
                ),
                style: context.small,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: submit,
          child: Text(t('加入队列', 'Add to queue', '加入佇列')),
        ),
      ],
    );
  }
}

class PreferencesDialog extends StatefulWidget {
  final Workspace model;
  const PreferencesDialog(this.model, {super.key});
  @override
  State<PreferencesDialog> createState() => _PreferencesDialogState();
}

class _PreferencesDialogState extends State<PreferencesDialog> {
  late final input = TextEditingController(text: widget.model.binary);
  late int language = widget.model.language;
  late bool notify = widget.model.notifications;
  bool checking = false;
  String? error;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      title: Text(t('设置', 'Settings', '設定'), style: heading),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Field(
                t('FFmpeg 可执行文件', 'FFmpeg executable', 'FFmpeg 執行檔'),
                TextField(
                  controller: input,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    errorText: error,
                    hintText: '/opt/homebrew/bin/ffmpeg',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.folder_open_rounded),
                      onPressed: () async {
                        final path = (await FilePicker.platform.pickFiles())
                            ?.files
                            .single
                            .path;
                        if (path != null && mounted) input.text = path;
                      },
                    ),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => input.text = discoverFFmpeg(),
                child: Text(t('自动查找', 'Auto-detect', '自動尋找')),
              ),
              gap,
              Field(
                t('界面语言', 'Language', '介面語言'),
                Choice(language, {
                  0: 'English',
                  1: '简体中文',
                  2: '繁體中文',
                }, (v) => setState(() => language = v)),
              ),
              if (Platform.isMacOS)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    t('任务完成时通知', 'Notify on completion', '工作完成時通知'),
                    style: label,
                  ),
                  value: notify,
                  onChanged: (v) => setState(() => notify = v),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: checking
              ? null
              : () async {
                  final binary = input.text.trim();
                  setState(() => checking = true);
                  final caps = await Capabilities.inspect(binary);
                  if (!context.mounted) return;
                  setState(() => checking = false);
                  if (binary != input.text.trim()) return;
                  if (binary.isNotEmpty && caps == null) {
                    setState(() => error = context.problem(Problem.executable));
                    return;
                  }
                  widget.model.settings(
                    binary,
                    language,
                    notify,
                    detected: caps,
                  );
                  Navigator.pop(context);
                },
          child: Text(t('保存', 'Save', '儲存')),
        ),
      ],
    );
  }
}

void showLog(BuildContext context, Workspace model, Job job) => showDialog(
  context: context,
  builder: (c) => ListenableBuilder(
    listenable: model,
    builder: (c, _) {
      final text = job.log.join('\n');
      return AlertDialog(
        title: Text(c.t('运行日志', 'Task log', '執行日誌'), style: heading),
        content: SizedBox(
          width: 680,
          height: 340,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                job.output ?? job.source.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: label,
              ),
              if (job.error != null)
                Text(
                  c.problem(job.error!),
                  style: TextStyle(color: c.colors.error),
                ),
              gap,
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    color: c.colors.surfaceContainerLow,
                  ),
                  child: SingleChildScrollView(
                    reverse: true,
                    child: SelectableText(
                      text.isEmpty ? c.status(job.state) : text,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: text.isEmpty
                ? null
                : () => Clipboard.setData(ClipboardData(text: text)),
            icon: const Icon(Icons.copy, size: 16),
            label: Text(c.t('复制日志', 'Copy log', '複製日誌')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c),
            child: Text(c.t('关闭', 'Close', '關閉')),
          ),
        ],
      );
    },
  ),
);
