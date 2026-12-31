import 'dart:io';
import 'dart:math' as math;
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../media.dart';
import '../workspace.dart';
import 'dialogs.dart';
import 'style.dart';

class QueuePanel extends StatefulWidget {
  final Workspace model;
  final void Function(Job) run;
  const QueuePanel(this.model, this.run, {super.key});
  @override
  State<QueuePanel> createState() => _QueuePanelState();
}

class _QueuePanelState extends State<QueuePanel> {
  bool dragging = false;
  Workspace get model => widget.model;

  Future<void> addPaths(Iterable<String> paths) async {
    final files = <String>[];
    for (final path in paths) {
      if (await FileSystemEntity.isDirectory(path)) {
        await for (final file in Directory(path).list(followLinks: false)) {
          if (file is File && mediaExtensions.contains(extension(file.path)))
            files.add(file.path);
        }
      } else if (await FileSystemEntity.isFile(path)) {
        files.add(path);
      }
    }
    files.sort();
    if (!mounted || model.running) return;
    if (model.add(files.map(Source.file)) == 0)
      message(
        context,
        context.t('未发现新媒体文件', 'No new media files found', '找不到新的媒體檔案'),
      );
  }

  Future<void> pick({bool directory = false}) async {
    try {
      if (directory) {
        final path = await FilePicker.platform.getDirectoryPath();
        if (path != null) await addPaths([path]);
      } else {
        final result = await FilePicker.platform.pickFiles(allowMultiple: true);
        if (result != null) await addPaths(result.paths.whereType<String>());
      }
    } catch (e) {
      if (mounted) message(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final empty = model.jobs.isEmpty;
    final ready = !model.running;
    return DropTarget(
      enable: ready && ModalRoute.isCurrentOf(context) == true,
      onDragEntered: (_) => setState(() => dragging = true),
      onDragExited: (_) => setState(() => dragging = false),
      onDragDone: (data) async {
        setState(() => dragging = false);
        try {
          await addPaths(data.files.map((e) => e.path));
        } catch (e) {
          if (context.mounted) message(context, e.toString());
        }
      },
      child: Panel(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 12, 10),
              child: Row(
                children: [
                  Text(t('任务队列', 'Queue', '工作佇列'), style: heading),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: context.tint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${model.jobs.length}',
                      style: label.copyWith(color: context.colors.primary),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: t('清空队列', 'Clear queue', '清空佇列'),
                    onPressed: ready && !empty
                        ? () async {
                            if (await confirm(
                                  context,
                                  t('清空全部任务？', 'Clear all tasks?', '清空全部工作？'),
                                  t('清空', 'Clear'),
                                ) &&
                                mounted)
                              model.remove(null);
                          }
                        : null,
                    icon: const Icon(Icons.delete_sweep_outlined),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: ready ? () => pick() : null,
                      icon: const Icon(Icons.add_rounded, size: 19),
                      label: Text(t('添加文件', 'Files', '加入檔案')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: ready ? () => pick(directory: true) : null,
                    child: Tooltip(
                      message: t('添加文件夹', 'Add folder', '加入資料夾'),
                      child: const Icon(
                        Icons.create_new_folder_outlined,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(40, 42),
                      ),
                      onPressed: ready
                          ? () => showDialog(
                              context: context,
                              builder: (_) => LinksDialog(model),
                            )
                          : null,
                      icon: const Icon(Icons.link_rounded, size: 19),
                      label: Text(t('添加链接', 'Links', '加入連結')),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: empty || dragging
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: TweenAnimationBuilder<double>(
                        duration: hoverDuration,
                        curve: Curves.easeOut,
                        tween: Tween(begin: 0, end: dragging ? 1 : 0),
                        builder: (context, value, child) => Material(
                          color: Color.lerp(
                            context.colors.surfaceContainerLow,
                            Color.alphaBlend(
                              Theme.of(context).hoverColor,
                              context.colors.surfaceContainerLow,
                            ),
                            value,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            hoverDuration: hoverDuration,
                            onTap: ready ? () => pick() : null,
                            borderRadius: BorderRadius.circular(12),
                            child: CustomPaint(
                              painter: _Dashed(
                                Color.lerp(
                                  context.colors.outlineVariant,
                                  Colors.grey,
                                  value,
                                )!,
                              ),
                              child: child,
                            ),
                          ),
                        ),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const _MediaArtwork(),
                                space,
                                Text(
                                  dragging
                                      ? t('松开以添加', 'Drop to add', '放開以加入')
                                      : t(
                                          '拖放文件到这里',
                                          'Drop files here',
                                          '拖放檔案到這裡',
                                        ),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  t(
                                    '支持批量导入文件和文件夹',
                                    'Add multiple files or folders',
                                    '支援批次加入檔案和資料夾',
                                  ),
                                  style: context.small,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      itemCount: model.jobs.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 5),
                      itemBuilder: (context, index) => tile(model.jobs[index]),
                    ),
            ),
            if (!empty)
              Padding(
                padding: const EdgeInsets.all(15),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline_rounded,
                      size: 16,
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${t("已完成", "Completed")}  ${model.jobs.where((j) => j.state == JobState.done).length} / ${model.jobs.length}',
                      style: context.small,
                    ),
                    const Spacer(),
                    if (model.selected != null)
                      TextButton.icon(
                        onPressed: () =>
                            showLog(context, model, model.selected!),
                        icon: const Icon(Icons.terminal_rounded, size: 17),
                        label: Text(t('日志', 'Log', '日誌')),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget tile(Job job) {
    final selected = model.selected == job;
    final colors = context.colors;
    final t = context.t;
    final state = job.state;
    final color = switch (state) {
      JobState.failed => colors.error,
      JobState.done => colors.primary,
      JobState.running || JobState.resolving => colors.primary,
      _ => colors.onSurfaceVariant,
    };
    final progress = job.progress;
    final source = job.source;
    return Material(
      color: selected ? context.tint : colors.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        hoverDuration: hoverDuration,
        borderRadius: BorderRadius.circular(10),
        onTap: () => model.select(job),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 11, 4, 11),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(
                    source.uri != null
                        ? Icons.language_rounded
                        : source.audioOnly
                        ? Icons.audio_file_outlined
                        : Icons.movie_outlined,
                    color: selected ? colors.primary : colors.onSurfaceVariant,
                    size: 21,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Tooltip(
                          message: source.uri == null
                              ? source.path
                              : redactedTitle(source),
                          child: Text(
                            source.title,
                            style: label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${context.actionName(job.options.action)}  ·  ${job.options.format.toUpperCase()}  ·  ${state == JobState.running && progress != null ? "${(progress * 100).floor()}%  ${job.speed}" : context.status(state)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.small.copyWith(color: color),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_horiz_rounded, size: 19),
                    onSelected: (value) async {
                      switch (value) {
                        case 'run':
                          widget.run(job);
                        case 'log':
                          showLog(context, model, job);
                        case 'remove':
                          model.remove(job);
                        case 'open':
                          try {
                            if (!await launchUrl(Uri.file(job.output!)))
                              throw Problem.output;
                          } catch (_) {
                            if (mounted)
                              message(
                                context,
                                t('无法打开文件', 'Cannot open file', '無法開啟檔案'),
                              );
                          }
                      }
                    },
                    itemBuilder: (_) => [
                      if (!model.running)
                        PopupMenuItem(
                          value: 'run',
                          child: Text(t('仅运行此任务', 'Run this task', '僅執行此工作')),
                        ),
                      if (job.output != null)
                        PopupMenuItem(
                          value: 'open',
                          child: Text(t('打开输出文件', 'Open result', '開啟輸出檔')),
                        ),
                      PopupMenuItem(
                        value: 'log',
                        child: Text(t('查看日志', 'Show log', '查看日誌')),
                      ),
                      if (!model.running)
                        PopupMenuItem(
                          value: 'remove',
                          child: Text(t('移除', 'Remove')),
                        ),
                    ],
                  ),
                ],
              ),
              if (job == model.current)
                Padding(
                  padding: const EdgeInsets.only(top: 9, right: 10),
                  child: LinearProgressIndicator(value: progress),
                ),
              if (state == JobState.failed)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => showLog(context, model, job),
                    child: Text(
                      context.problem(job.error!),
                      style: context.small.copyWith(color: colors.error),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String redactedTitle(Source source) =>
      '${source.uri!.host} / ${source.title}';
}

class _MediaArtwork extends StatelessWidget {
  const _MediaArtwork();
  @override
  Widget build(BuildContext context) {
    Widget card(double angle, Color color, IconData icon) => Transform.rotate(
      angle: angle,
      child: Container(
        width: 55,
        height: 68,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: context.colors.surface, width: 2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Icon(icon, color: Colors.white, size: 28),
      ),
    );
    return SizedBox(
      width: 156,
      height: 105,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 14,
            top: 22,
            child: card(
              -.28,
              const Color(0xff77be79),
              Icons.music_note_rounded,
            ),
          ),
          Positioned(
            right: 14,
            top: 22,
            child: card(.28, const Color(0xff53ba97), Icons.image_outlined),
          ),
          Positioned(
            top: 9,
            child: card(0, brandGreen, Icons.play_circle_fill_rounded),
          ),
          Positioned(
            bottom: 7,
            child: CircleAvatar(
              radius: 14,
              backgroundColor: context.colors.surface,
              child: Icon(
                Icons.add_rounded,
                color: context.colors.primary,
                size: 19,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Dashed extends CustomPainter {
  final Color color;
  _Dashed(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    for (final metric in path.computeMetrics()) {
      for (double i = 0; i < metric.length; i += 10) {
        canvas.drawPath(
          metric.extractPath(i, math.min(i + 5, metric.length)),
          line,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Dashed oldDelegate) => color != oldDelegate.color;
}
