import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';
import 'media.dart';
import 'capabilities.dart';
import 'workspace.dart';
import 'ui/style.dart';
import 'ui/queue.dart';
import 'ui/dialogs.dart';
import 'ui/editor.dart';
import 'ui/window_controls.dart';

const _appTitle = 'FFmpeg GUI';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  final model = Workspace(await SharedPreferences.getInstance());
  model.capabilities = await Capabilities.inspect(model.binary);
  model.adapt(model.defaults);
  await windowManager.waitUntilReadyToShow(
    const WindowOptions(
      size: Size(1140, 800),
      minimumSize: Size(850, 620),
      center: true,
      title: _appTitle,
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: true,
    ),
    () async {
      await windowManager.show();
      await windowManager.focus();
    },
  );
  runApp(MainApp(model));
}

class MainApp extends StatefulWidget {
  final Workspace model;
  const MainApp(this.model, {super.key});

  static final light = theme(Brightness.light);
  static final dark = theme(Brightness.dark);

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  final dialogs = _DialogObserver();
  Workspace get model => widget.model;

  @override
  void dispose() {
    dialogs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => MaterialApp(
      title: _appTitle,
      debugShowCheckedModeBanner: false,
      theme: MainApp.light,
      darkTheme: MainApp.dark,
      navigatorObservers: [dialogs],
      locale: locales[model.language],
      supportedLocales: locales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Keep the title bar usable while a route or dialog covers the studio.
      builder: (context, child) => Column(
        children: [
          ListenableBuilder(
            listenable: dialogs,
            child: const _TitleBar(),
            builder: (context, child) => Stack(
              children: [
                child!,
                if (dialogs.active.isNotEmpty)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ColoredBox(
                        key: const ValueKey('title-bar-scrim'),
                        color: dialogs.color,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: child!),
        ],
      ),
      home: Studio(model),
    ),
  );
}

// The caption sits outside the Navigator. Mirror its dialog barriers, including
// their reverse transitions, without intercepting native window gestures.
class _DialogObserver extends NavigatorObserver with ChangeNotifier {
  final active = <RawDialogRoute<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! RawDialogRoute || route.barrierColor == null) return;
    active.add(route);
    route.animation!.addListener(notifyListeners);
    route.completed.then((_) {
      if (active.remove(route)) notifyListeners();
    });
    notifyListeners();
  }

  Color get color {
    var result = Colors.transparent;
    for (final route in active) {
      final tint = route.barrierColor!;
      final opacity = route.barrierCurve.transform(route.animation!.value);
      result = Color.alphaBlend(
        tint.withValues(alpha: tint.a * opacity),
        result,
      );
    }
    return result;
  }

  @override
  void dispose() {
    for (final route in active) {
      route.animation?.removeListener(notifyListeners);
    }
    active.clear();
    super.dispose();
  }
}

class _TitleBar extends StatelessWidget {
  const _TitleBar();

  @override
  Widget build(BuildContext context) {
    final title = Text(
      _appTitle,
      key: const ValueKey('window-title'),
      style: label.copyWith(color: context.colors.onSurface),
    );
    return Material(
      color: context.colors.surface,
      child: SizedBox(
        height: kWindowCaptionHeight,
        child: switch (defaultTargetPlatform) {
          TargetPlatform.windows || TargetPlatform.linux => Row(
            children: [
              Expanded(
                child: DragToMoveArea(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: title,
                    ),
                  ),
                ),
              ),
              const WindowControls(),
            ],
          ),
          // macOS retains the native controls in the top left.
          _ => DragToMoveArea(child: Center(child: title)),
        },
      ),
    );
  }
}

class Studio extends StatefulWidget {
  final Workspace model;
  const Studio(this.model, {super.key});
  @override
  State<Studio> createState() => _StudioState();
}

class _StudioState extends State<Studio> with WindowListener {
  Workspace get model => widget.model;
  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    if (Platform.isMacOS) _menu.setMethodCallHandler(_handleMenu);
  }

  static const _menu = MethodChannel('ffmpeg_gui/menu');

  Future<void> _handleMenu(MethodCall call) async {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    switch (call.method) {
      case 'about':
        about();
      case 'settings':
        if (!model.running) preferences();
      default:
        throw MissingPluginException(call.method);
    }
  }

  @override
  void dispose() {
    if (Platform.isMacOS) _menu.setMethodCallHandler(null);
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowClose() async {
    if (!model.running) return;
    if (await confirm(
      context,
      context.t('停止当前任务并退出？', 'Stop the current task and quit?', '停止目前工作並退出？'),
      context.t('退出', 'Quit', '結束'),
    )) {
      if (model.running) {
        model.stop();
        while (model.running) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }
      await windowManager.destroy();
    }
  }

  Future<void> about() =>
      showDialog<void>(context: context, builder: (_) => const ProjectDialog());

  Future<void> preferences() =>
      showDialog(context: context, builder: (_) => PreferencesDialog(model));

  Future<void> start([Job? only]) async {
    if (model.running || model.jobs.isEmpty) return;
    if (model.capabilities == null ||
        model.binary.isEmpty ||
        !File(model.binary).existsSync()) {
      message(context, context.problem(Problem.executable));
      await preferences();
      return;
    }
    if (!Directory(model.folder).existsSync()) {
      message(context, context.problem(Problem.output));
      await pickOutput();
      return;
    }
    final queue = only == null
        ? model.jobs.where((j) => j.state != JobState.done).toList()
        : [only];
    if (queue.isEmpty) return;
    for (final job in queue) {
      try {
        if (!validName(job.name)) throw Problem.name;
        job.options.validate();
      } on Problem catch (p) {
        model.select(job);
        message(context, context.problem(p));
        return;
      }
    }
    FocusScope.of(context).unfocus();
    final run = model.run(only: only);
    try {
      await windowManager.setPreventClose(true);
      await run;
    } finally {
      await windowManager.setPreventClose(false);
    }
    if (!mounted || model.pauseAfter) return;
    final count = queue.where((j) => j.state == JobState.done).length;
    final summary =
        '${context.t("已完成", "Completed")}  $count / ${queue.length}';
    message(context, summary);
    if (Platform.isMacOS && model.notifications) {
      await const MethodChannel(
        'ffmpeg_gui/notifications',
      ).invokeMethod('finished', summary);
    }
  }

  Future<void> pickOutput() async {
    final path = await FilePicker.platform.getDirectoryPath();
    if (path != null && !model.running) model.setFolder(path);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final ready = model.capabilities != null;
    final toolbarStyle = TextButton.styleFrom(
      foregroundColor: context.colors.onSurface,
      minimumSize: const Size(64, 34),
      visualDensity: VisualDensity.standard,
      padding: const EdgeInsets.symmetric(horizontal: 12),
    );
    final running = model.running;
    final hasJobs = model.jobs.any((j) => j.state != JobState.done);
    return Scaffold(
      body: Column(
        children: [
          ColoredBox(
            color: context.colors.surface,
            child: Row(
              children: [
                Expanded(
                  child: DragToMoveArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 14, 12, 14),
                      child: Row(
                        children: [
                          Image.asset(
                            'assets/icon.png',
                            width: 36,
                            height: 36,
                            cacheWidth:
                                (36 * MediaQuery.devicePixelRatioOf(context))
                                    .round(),
                            excludeFromSemantics: true,
                          ),
                          gap,
                          const Text(
                            _appTitle,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.5,
                            ),
                          ),
                          const Spacer(),
                          Tooltip(
                            message: model.binary,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.circle,
                                  size: 8,
                                  color: ready
                                      ? const Color(0xff16b47b)
                                      : Colors.orange,
                                ),
                                const SizedBox(width: 8),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 250,
                                  ),
                                  child: Text(
                                    ready
                                        ? 'FFmpeg ${model.capabilities!.version}'
                                        : t(
                                            '未找到 FFmpeg',
                                            'FFmpeg missing',
                                            '找不到 FFmpeg',
                                          ),
                                    style: context.small,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          space,
                          SizedBox(
                            height: 20,
                            child: VerticalDivider(
                              color: context.colors.outlineVariant,
                              width: 1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: running ? null : preferences,
                  icon: const Icon(Icons.settings_outlined, size: 19),
                  style: toolbarStyle,
                  label: Text(t('设置', 'Settings', '設定')),
                ),
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: about,
                  icon: const Icon(Icons.info_outline_rounded, size: 19),
                  style: toolbarStyle,
                  label: Text(t('关于', 'About', '關於')),
                ),
                const SizedBox(width: 24),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: LayoutBuilder(
              builder: (context, bounds) {
                final compact = bounds.maxWidth < 970;
                final padding = compact ? 12.0 : 20.0;
                return Padding(
                  padding: EdgeInsets.all(padding),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: (bounds.maxWidth * .325).clamp(290, 430),
                        child: QueuePanel(model, start),
                      ),
                      SizedBox(width: padding),
                      Expanded(child: Editor(model)),
                    ],
                  ),
                );
              },
            ),
          ),
          const Divider(),
          ColoredBox(
            color: context.colors.surface,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Row(
                children: [
                  Icon(
                    Icons.folder_outlined,
                    color: context.colors.primary,
                    size: 23,
                  ),
                  gap,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t('输出目录', 'Output folder', '輸出目錄'),
                          style: context.small,
                        ),
                        const SizedBox(height: 3),
                        Tooltip(
                          message: model.folder,
                          child: Text(
                            model.folder.isEmpty
                                ? t('选择文件夹', 'Select folder', '選擇資料夾')
                                : model.folder,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: label,
                          ),
                        ),
                      ],
                    ),
                  ),
                  gap,
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(40, 34),
                      visualDensity: VisualDensity.standard,
                    ),
                    onPressed: running ? null : pickOutput,
                    child: Text(t('更改目录', 'Change folder', '變更目錄')),
                  ),
                  IconButton(
                    tooltip: t('打开目录', 'Open folder', '開啟目錄'),
                    onPressed: () async {
                      try {
                        if (!await launchUrl(Uri.directory(model.folder)))
                          throw Problem.output;
                      } catch (_) {
                        if (context.mounted)
                          message(context, context.problem(Problem.output));
                      }
                    },
                    icon: const Icon(Icons.open_in_new_rounded),
                  ),
                  space,
                  if (running) ...[
                    if (model.jobs.length > 1)
                      OutlinedButton(
                        onPressed: model.pause,
                        child: Text(
                          model.pauseAfter
                              ? t('继续队列', 'Resume queue', '繼續佇列')
                              : t('本项后暂停', 'Pause after task', '本項後暫停'),
                        ),
                      ),
                    gap,
                    FilledButton.icon(
                      style: ButtonStyle(
                        backgroundColor: WidgetStatePropertyAll(
                          context.colors.error,
                        ),
                        foregroundColor: WidgetStatePropertyAll(
                          context.colors.onError,
                        ),
                      ),
                      onPressed: model.stop,
                      icon: const Icon(Icons.stop_rounded),
                      label: Text(t('停止', 'Stop')),
                    ),
                  ] else
                    SizedBox(
                      width: 170,
                      height: 46,
                      child: FilledButton.icon(
                        onPressed: hasJobs ? () => start() : null,
                        icon: const Icon(Icons.play_arrow_rounded, size: 23),
                        label: Text(
                          t('开始处理', 'Start queue', '開始處理'),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
