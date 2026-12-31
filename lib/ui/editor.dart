import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../media.dart';
import '../workspace.dart';
import 'style.dart';

const _icons = [
  Icons.video_file_outlined,
  Icons.compress_rounded,
  Icons.content_cut_rounded,
  Icons.inventory_2_outlined,
  Icons.graphic_eq_rounded,
  Icons.volume_off_outlined,
  Icons.gif_box_outlined,
  Icons.photo_camera_outlined,
];

class Editor extends StatelessWidget {
  final Workspace model;
  const Editor(this.model, {super.key});
  @override
  Widget build(BuildContext context) {
    final job = model.selected;
    final o = model.options;
    final t = context.t;
    return Panel(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(t('处理方式', 'Tools', '處理方式'), style: heading),
                ),
                if (model.jobs.length > 1)
                  TextButton.icon(
                    icon: const Icon(Icons.copy_all_rounded, size: 17),
                    onPressed: model.running
                        ? null
                        : () {
                            model.applyAll();
                            message(
                              context,
                              t(
                                '已应用到未完成的任务',
                                'Applied to unfinished tasks',
                                '已套用至未完成的工作',
                              ),
                            );
                          },
                    label: Text(t('应用到全部', 'Apply to all', '套用至全部')),
                  )
                else
                  Text(
                    job == null
                        ? t('新任务默认配置', 'Defaults for new tasks', '新工作預設值')
                        : job.source.title,
                    style: context.small,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ).limited(220),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, bounds) {
                final columns = bounds.maxWidth < 460 ? 3 : 4;
                final width = (bounds.maxWidth - (columns - 1) * 10) / columns;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final a in ActionType.values)
                      SizedBox(
                        width: width,
                        height: 54,
                        child: Material(
                          color: o.action == a
                              ? context.tint
                              : context.colors.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                            side: BorderSide(
                              color: o.action == a
                                  ? context.colors.primary
                                  : context.colors.outlineVariant,
                              width: o.action == a ? 1.5 : 1,
                            ),
                          ),
                          child: InkWell(
                            hoverDuration: hoverDuration,
                            borderRadius: BorderRadius.circular(11),
                            onTap: model.running || o.action == a
                                ? null
                                : () => model.choose(a),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _icons[a.index],
                                  size: 20,
                                  color: o.action == a
                                      ? context.colors.primary
                                      : context.colors.onSurfaceVariant,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    context.actionName(a),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: label.copyWith(
                                      color: o.action == a
                                          ? context.colors.primary
                                          : null,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            gap,
            const Divider(),
            gap,
            Row(
              children: [
                Expanded(
                  child: Text(
                    t('输出设置', 'Output settings', '輸出設定'),
                    style: heading,
                  ),
                ),
                InkWell(
                  hoverDuration: hoverDuration,
                  borderRadius: BorderRadius.circular(6),
                  onTap: model.running ? null : () => model.choose(o.action),
                  child: Row(
                    children: [
                      Icon(
                        Icons.restart_alt_rounded,
                        size: 17,
                        color: context.colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 5),
                      Text(t('重置', 'Reset', '重設'), style: context.small),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ExcludeFocus(
              excluding: model.running,
              child: IgnorePointer(
                ignoring: model.running,
                child: _Settings(model, key: ObjectKey(o)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension on Widget {
  Widget limited(double width) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: width),
    child: this,
  );
}

class _Settings extends StatelessWidget {
  final Workspace model;
  const _Settings(this.model, {super.key});
  @override
  Widget build(BuildContext context) {
    final job = model.selected;
    final o = model.options;
    final t = context.t;
    final action = o.action;
    final original = t('保持原始', 'Original', '維持原始');
    final audio = action == ActionType.audio;
    final frame = action == ActionType.frame;
    final gif = action == ActionType.gif;
    final copy = t('复制原流', 'Copy stream', '複製原始串流');
    final edit = model.edit;
    final caps = model.capabilities;
    final codecs = {
      ...caps?.video ?? videoCodecs,
      o.encoder: videoCodecs[o.encoder]!,
    };
    final sounds = {
      if (o.sound == 'aac' || (caps?.encoders.contains('aac') ?? true))
        'aac': 'AAC',
      if (o.sound == 'libmp3lame' ||
          (caps?.encoders.contains('libmp3lame') ?? true))
        'libmp3lame': 'MP3',
      'copy': copy,
    };
    final formats = switch (action) {
      ActionType.audio => {
        o.format,
        ...?caps?.audio,
        if (caps == null) ...audioCodecs.keys,
      }.toList(),
      ActionType.gif => ['gif'],
      ActionType.frame => ['jpg', 'png', 'webp'],
      ActionType.remux => ['mkv', 'mp4', 'mov', 'ts', 'webm'],
      ActionType.mute => ['mp4', 'mkv', 'mov', 'webm'],
      _ => ['mp4', 'mkv', 'mov', 'flv'],
    };
    Widget field(
      String title,
      String value,
      String hint,
      ValueChanged<String> change, {
      String? suffix,
    }) => Field(
      title,
      TextFormField(
        key: ValueKey(title),
        initialValue: value,
        onChanged: (v) => edit(() => change(v)),
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(hintText: hint, suffixText: suffix),
      ),
    );
    Widget pick<T>(
      String title,
      T value,
      Map<T, String> items,
      ValueChanged<T> change,
    ) => Field(title, Choice(value, items, (v) => edit(() => change(v))));
    Widget numbers(
      String title,
      int value,
      List<int> items,
      ValueChanged<int> change, {
      String unit = '',
      String? zero,
    }) => pick(title, value, {
      for (final i in items) i: i == 0 && zero != null ? zero : '$i$unit',
    }, change);

    final timeFields = rowOf([
      field(
        frame
            ? t('截图时间', 'Frame time', '截圖時間')
            : t('开始时间', 'Start time', '開始時間'),
        o.start,
        '00:00:00',
        (v) => o.start = v,
      ),
      if (!frame)
        field(
          t('结束时间', 'End time', '結束時間'),
          o.end,
          t('直到结尾', 'Until end', '直到結尾'),
          (v) => o.end = v,
        ),
    ]);
    final sizeFields = _ResolutionFields(
      model,
      frameRate: frame
          ? null
          : numbers(
              t('帧率', 'Frame rate', '幀率'),
              o.fps,
              [if (!gif) 0, 10, 12, 15, 24, 25, 30, 50, 60],
              (v) => o.fps = v,
              unit: ' fps',
              zero: original,
            ),
    );
    final soundFields = rowOf([
      if (!{'wav', 'flac'}.contains(o.format))
        numbers(
          t('音频码率', 'Bit rate', '音訊位元率'),
          o.bitRate,
          [64, 96, 128, 160, 192, 256, 320],
          (v) => o.bitRate = v,
          unit: ' kbps',
        ),
      pick(t('声道', 'Channels', '聲道'), o.channels, {
        0: original,
        1: t('单声道', 'Mono', '單聲道'),
        2: t('立体声', 'Stereo', '立體聲'),
      }, (v) => o.channels = v),
      numbers(
        t('音量', 'Volume'),
        o.volume,
        [25, 50, 75, 100, 125, 150, 175, 200],
        (v) => o.volume = v,
        unit: '%',
      ),
    ]);
    final tracks = rowOf([
      if (!audio)
        numbers(
          t('视频轨道', 'Video track', '視訊軌道'),
          o.videoTrack,
          List.generate(16, (i) => i),
          (v) => o.videoTrack = v,
        ),
      if (audio || o.encodeVideo)
        numbers(
          t('音频轨道', 'Audio track', '音訊軌道'),
          o.audioTrack,
          List.generate(16, (i) => i),
          (v) => o.audioTrack = v,
        ),
    ]);
    final timeHelp = Text(
      t(
        '可输入秒数或 HH:MM:SS.sss',
        'Use seconds or HH:MM:SS.sss',
        '可輸入秒數或 HH:MM:SS.sss',
      ),
      style: context.small,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        rowOf([
          pick(t('输出格式', 'Format', '輸出格式'), o.format, {
            for (final f in formats) f: f.toUpperCase(),
          }, (v) => o.format = v),
          if (o.encodeVideo) ...[
            pick(
              t('视频编码', 'Video codec', '視訊編碼'),
              o.encoder,
              codecs,
              (v) => o.encoder = v,
            ),
            pick(
              t('音频编码', 'Audio codec', '音訊編碼'),
              o.sound,
              sounds,
              (v) => o.sound = v,
            ),
          ],
          if (job != null && !o.encodeVideo)
            field(
              t('输出名称', 'Filename', '輸出名稱'),
              job.name,
              t('沿用原名', 'Source name', '沿用原名'),
              (v) => job.name = v,
              suffix: '.${o.format}',
            ),
        ]),
        if (o.encodeVideo && o.software) ...[
          gap,
          rowOf([
            pick(t('画质 / CRF', 'Quality / CRF', '畫質 / CRF'), o.quality, {
              18: t('高画质 · 18', 'High · 18', '高畫質 · 18'),
              23: t('均衡 · 23', 'Balanced · 23'),
              28: t('小体积 · 28', 'Small · 28', '小體積 · 28'),
              32: t('更小 · 32', 'Smaller · 32'),
            }, (v) => o.quality = v),
            if (o.encoder != 'libaom-av1')
              pick(t('编码速度', 'Preset', '編碼速度'), o.preset, {
                'veryfast': 'Very fast',
                'fast': 'Fast',
                'medium': 'Medium',
                'slow': 'Slow',
                'veryslow': 'Very slow',
              }, (v) => o.preset = v),
          ]),
        ],
        if (o.encodeVideo && !o.software) ...[
          gap,
          Text(
            t(
              '硬件编码使用 4 Mbps，需本机和 FFmpeg 支持。',
              'Hardware encoding at 4 Mbps requires device and FFmpeg support.',
              '硬體編碼使用 4 Mbps，需本機及 FFmpeg 支援。',
            ),
            style: context.small,
          ),
        ],
        if (!o.visual && !audio) ...[
          gap,
          Text(
            action == ActionType.mute
                ? t(
                    '仅保留所选视频轨道，不重新编码。',
                    'Copies only the selected video track.',
                    '僅保留所選視訊軌道，不重新編碼。',
                  )
                : t(
                    '直接复制音视频和字幕轨道。目标格式需兼容原编码。',
                    'Copies video, audio and subtitle streams. The container must support their codecs.',
                    '直接複製影音和字幕軌道，目標格式需相容原編碼。',
                  ),
            style: context.small,
          ),
        ],
        if (audio) ...[gap, soundFields],
        if (frame || gif || action == ActionType.trim) ...[
          gap,
          timeFields,
          const SizedBox(height: 6),
          timeHelp,
        ],
        if (o.visual) ...[gap, sizeFields],
        if (o.encodeVideo && job != null) ...[
          gap,
          field(
            t('输出名称', 'Filename', '輸出名稱'),
            job.name,
            '',
            (v) => job.name = v,
            suffix: '.${o.format}',
          ),
        ],
        gap,
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            title: Text(t('高级设置', 'Advanced settings', '進階設定'), style: label),
            leading: const Icon(Icons.tune_rounded, size: 18),
            children: [
              if (!frame && !gif && action != ActionType.trim) ...[
                timeFields,
                const SizedBox(height: 6),
                Align(alignment: Alignment.centerLeft, child: timeHelp),
                gap,
              ],
              if (o.encodeVideo && o.encodeAudio) ...[soundFields, gap],
              if (action != ActionType.remux) ...[tracks, gap],
              if (o.encodeVideo) ...[
                rowOf([
                  pick(
                    t('烧录字幕', 'Burn subtitles', '燒錄字幕'),
                    o.subtitle != null
                        ? 1
                        : o.subtitleTrack != null
                        ? 2
                        : 0,
                    {
                      0: t('无', 'None', '無'),
                      1: t('外挂字幕', 'External file', '外掛字幕'),
                      if (job?.source.uri == null || o.subtitleTrack != null)
                        2: t('内嵌轨道', 'Embedded', '內嵌軌道'),
                    },
                    (v) {
                      o.subtitle = v == 1 ? '' : null;
                      o.subtitleTrack = v == 2 ? 0 : null;
                    },
                  ),
                  if (o.subtitleTrack != null)
                    numbers(
                      t('字幕轨道', 'Subtitle track', '字幕軌道'),
                      o.subtitleTrack!,
                      List.generate(16, (i) => i),
                      (v) => o.subtitleTrack = v,
                    ),
                  if (o.subtitle != null)
                    Field(
                      t('字幕文件', 'Subtitle file', '字幕檔案'),
                      OutlinedButton(
                        onPressed: () async {
                          final result = await FilePicker.platform.pickFiles(
                            type: FileType.custom,
                            allowedExtensions: ['srt', 'ass', 'ssa', 'vtt'],
                          );
                          if (result != null && context.mounted)
                            edit(() => o.subtitle = result.files.single.path);
                        },
                        child: Text(
                          o.subtitle!.isEmpty
                              ? t('选择文件', 'Choose file', '選擇檔案')
                              : o.subtitle!,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                ]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

enum _Resolution {
  original('', ''),
  uhd('3840', '2160'),
  qhd('2560', '1440'),
  fullHD('1920', '1080'),
  hd('1280', '720'),
  sd('854', '480'),
  custom('', '');

  final String width, height;
  const _Resolution(this.width, this.height);

  String title(BuildContext context) => switch (this) {
    original => context.t('原始尺寸', 'Original', '原始尺寸'),
    uhd => '4K',
    qhd => '1440p',
    fullHD => '1080p',
    hd => '720p',
    sd => '480p',
    custom => context.t('自定义', 'Custom', '自訂'),
  };
}

// The parent settings panel is keyed by Options, so switching tasks or
// resetting the form also gives these fields fresh controllers.
class _ResolutionFields extends StatefulWidget {
  final Workspace model;
  final Widget? frameRate;
  const _ResolutionFields(this.model, {this.frameRate});

  @override
  State<_ResolutionFields> createState() => _ResolutionFieldsState();
}

class _ResolutionFieldsState extends State<_ResolutionFields> {
  Options get options => widget.model.options;
  late final width = TextEditingController(text: options.width);
  late final height = TextEditingController(text: options.height);
  final widthFocus = FocusNode();
  bool custom = false;

  _Resolution get selected {
    if (custom) return _Resolution.custom;
    return _Resolution.values.firstWhere(
      (p) => p.width == options.width && p.height == options.height,
      orElse: () => _Resolution.custom,
    );
  }

  void select(_Resolution preset) {
    if (preset == _Resolution.custom) {
      setState(() => custom = true);
      widthFocus.requestFocus();
      width.selection = TextSelection(
        baseOffset: 0,
        extentOffset: width.text.length,
      );
      return;
    }
    widget.model.edit(() {
      custom = false;
      options.width = width.text = preset.width;
      options.height = height.text = preset.height;
    });
  }

  @override
  void dispose() {
    width.dispose();
    height.dispose();
    widthFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    Widget dimension(String title, TextEditingController controller) => Field(
      title,
      TextField(
        key: ValueKey(title),
        controller: controller,
        focusNode: controller == width ? widthFocus : null,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        keyboardType: TextInputType.number,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          hintText: t('自动', 'Auto', '自動'),
          suffixText: 'px',
        ),
        onChanged: (_) => widget.model.edit(() {
          custom = false;
          options.width = width.text;
          options.height = height.text;
        }),
      ),
    );
    return rowOf([
      Field(
        t('分辨率', 'Resolution', '解析度'),
        Choice(
          selected,
          {
            for (final preset in _Resolution.values)
              preset: preset.title(context),
          },
          select,
          key: const ValueKey('resolution'),
        ),
      ),
      dimension(t('宽度', 'Width', '寬度'), width),
      dimension(t('高度', 'Height'), height),
      ?widget.frameRate,
    ]);
  }
}
