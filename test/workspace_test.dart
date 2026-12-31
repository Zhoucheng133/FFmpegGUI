import 'dart:io';
import 'package:ffmpeg_gui/main.dart';
import 'package:ffmpeg_gui/media.dart';
import 'package:ffmpeg_gui/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

Future<Workspace> workspace() async {
  SharedPreferences.setMockInitialValues({'langIndex': 1});
  return Workspace(await SharedPreferences.getInstance());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('macOS menu opens About and Settings once', (tester) async {
    final model = await workspace();
    await tester.pumpWidget(MainApp(model));
    await tester.pumpAndSettle();
    Future<void> send(String method) async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'ffmpeg_gui/menu',
        const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    await send('about');
    await send('about');
    expect(find.text('在 GitHub 上查看'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded).hitTestable().last);
    await tester.pumpAndSettle();
    expect(find.text('在 GitHub 上查看'), findsNothing);
    model.running = true;
    await send('settings');
    expect(find.byType(AlertDialog), findsNothing);
    model.running = false;
    await send('settings');
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
  }, skip: !Platform.isMacOS);

  testWidgets('custom about dialog and repository fallback', (tester) async {
    await tester.pumpWidget(MainApp(await workspace()));
    await tester.pumpAndSettle();
    expect(find.text('FFmpeg GUI'), findsNWidgets(2));
    for (final name in ['设置', '关于', '更改目录']) {
      final button = find.ancestor(
        of: find.text(name),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      );
      expect(tester.getSize(button).height, equals(34.0));
    }
    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();
    expect(find.byType(AboutDialog), findsNothing);
    expect(find.text('v2.0.0'), findsOneWidget);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async => false,
    );
    await tester.tap(find.text('在 GitHub 上查看'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SelectableText>(find.byType(SelectableText)).data,
      'https://github.com/Zhoucheng133/FFmpegGUI',
    );
    await tester.tap(find.byIcon(Icons.close_rounded).hitTestable().last);
    await tester.pumpAndSettle();
    expect(find.text('v2.0.0'), findsNothing);
  });

  testWidgets(
    'Windows caption controls and title gestures',
    (tester) async {
      final calls = <String>[];
      var maximized = false;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('window_manager'),
        (call) async {
          calls.add(call.method);
          return call.method == 'isMaximized' && maximized;
        },
      );
      await tester.pumpWidget(MainApp(await workspace()));
      await tester.pumpAndSettle();
      final controls = find.descendant(
        of: find.byKey(const ValueKey('window-controls')),
        matching: find.byType(IconButton),
      );
      expect(controls, findsNWidgets(3));
      await tester.tap(controls.at(0));
      await tester.pumpAndSettle();
      await tester.tap(controls.at(1));
      maximized = true;
      for (final listener in windowManager.listeners) {
        listener.onWindowMaximize();
      }
      await tester.pumpAndSettle();
      await tester.tap(controls.at(1));
      await tester.tap(controls.at(2));
      await tester.pumpAndSettle();
      expect(
        calls,
        containsAllInOrder(['minimize', 'maximize', 'unmaximize', 'close']),
      );

      calls.clear();
      maximized = false;
      final title = find.byKey(const ValueKey('window-title'));
      await tester.drag(title, const Offset(60, 20));
      await tester.pumpAndSettle();
      await tester.tap(title);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(calls, containsAllInOrder(['startDragging', 'maximize']));

      calls.clear();
      await tester.drag(find.text('FFmpeg GUI').last, const Offset(32, 22));
      await tester.pumpAndSettle();
      expect(calls.where((s) => s == 'startDragging'), hasLength(1));
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(calls.where((s) => s == 'startDragging'), hasLength(1));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'macOS leaves room for native controls above dialogs',
    (tester) async {
      await tester.pumpWidget(MainApp(await workspace()));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('window-controls')),
          matching: find.byType(IconButton),
        ),
        findsNothing,
      );
      final title = find.byKey(const ValueKey('window-title'));
      expect(
        tester.getCenter(title).dx,
        tester.getCenter(find.byType(Scaffold)).dx,
      );
      expect(tester.getTopLeft(find.byType(Scaffold)).dy, kWindowCaptionHeight);
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(title.hitTestable(), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('presets, manual dimensions, reset and per-job settings', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1140, 800);
    final model = await workspace();
    model.add([Source.file('a.mp4'), Source.file('b.mp4')]);
    await tester.pumpWidget(MainApp(model));
    await tester.pumpAndSettle();
    final preset = find.byKey(const ValueKey('resolution'));
    final width = find.byKey(const ValueKey('宽度'));
    final height = find.byKey(const ValueKey('高度'));
    Future<void> choose(String title) async {
      await tester.tap(preset);
      await tester.pumpAndSettle();
      await tester.tap(find.text(title).hitTestable().last);
      await tester.pumpAndSettle();
    }

    for (final (name, w, h) in [
      ('4K', '3840', '2160'),
      ('1440p', '2560', '1440'),
      ('1080p', '1920', '1080'),
      ('720p', '1280', '720'),
      ('480p', '854', '480'),
    ]) {
      await choose(name);
      expect(tester.widget<TextField>(width).controller!.text, w);
      expect(tester.widget<TextField>(height).controller!.text, h);
      expect(
        arguments(model.options, 'src', 'dest').join(' '),
        contains('scale=$w:$h:'),
      );
    }
    await choose('自定义');
    expect(find.text('自定义'), findsOneWidget);
    await tester.enterText(width, '1024');
    await tester.enterText(height, '');
    await tester.pumpAndSettle();
    expect(find.text('自定义'), findsOneWidget);
    expect(
      arguments(model.options, 'src', 'dest').join(' '),
      contains('scale=1024:-2:'),
    );
    model.select(model.jobs.last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(width).controller!.text, isEmpty);
    model.select(model.jobs.first);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(width).controller!.text, '1024');
    await choose('原始尺寸');
    expect(model.options.width, isEmpty);
    expect(model.options.height, isEmpty);
    expect(
      arguments(model.options, 'src', 'dest').join(' '),
      isNot(contains('scale=')),
    );
  });

  test(
    'both themes keep muted neutral hover separate from green selection',
    () {
      for (final theme in [MainApp.light, MainApp.dark]) {
        final tint = theme.hoverColor;
        expect(tint.r, tint.g);
        expect(tint.g, tint.b);
        expect(tint.a, inInclusiveRange(.03, .065));
        final accent = theme.colorScheme.primary;
        expect(accent.g, greaterThan(accent.r));
        expect(accent.g, greaterThan(accent.b));
      }
    },
  );

  testWidgets('hover tint fades in and out on buttons and fields', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1140, 800);
    await tester.pumpWidget(MainApp(await workspace()));
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    for (final target in [
      find.text('添加文件'),
      find.byKey(const ValueKey('宽度')),
    ]) {
      final animated = find
          .ancestor(of: target, matching: find.byType(AnimatedContainer))
          .first;
      double alpha() {
        final container = tester.widget<Container>(
          find.descendant(of: animated, matching: find.byType(Container)).first,
        );
        return ((container.foregroundDecoration ?? container.decoration)
                as BoxDecoration)
            .color!
            .a;
      }

      expect(alpha(), 0);
      await mouse.moveTo(tester.getCenter(target));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final mid = alpha();
      await tester.pumpAndSettle();
      final full = alpha();
      expect(mid, greaterThan(0));
      expect(mid, lessThan(full));
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(alpha(), greaterThan(0));
      expect(alpha(), lessThan(full));
      await tester.pumpAndSettle();
      expect(alpha(), 0);
    }
  });

  testWidgets(
    'title bar tracks the modal barrier through opening and dismissal',
    (tester) async {
      await tester.pumpWidget(MainApp(await workspace()));
      await tester.pumpAndSettle();
      final scrim = find.byKey(const ValueKey('title-bar-scrim'));
      final title = find.byKey(const ValueKey('window-title'));
      void checkBarrier() {
        final barrier = tester.widget<AnimatedModalBarrier>(
          find.byType(AnimatedModalBarrier).last,
        );
        final tint = tester.widget<ColoredBox>(scrim).color;
        expect(tint.a, greaterThan(0));
        expect(tint.a, closeTo(barrier.color.value!.a, 1 / 255));
        expect(tester.getRect(scrim).contains(tester.getCenter(title)), isTrue);
        expect(title.hitTestable(), findsOneWidget);
      }

      for (final label in ['设置', '添加链接']) {
        expect(scrim, findsNothing);
        await tester.tap(find.text(label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        checkBarrier();
        await tester.pumpAndSettle();
        checkBarrier();
        await tester.tap(find.text('取消'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        checkBarrier();
        await tester.pumpAndSettle();
        expect(scrim, findsNothing);
      }
    },
  );

  test('batch deduplication, presets and independent settings', () async {
    final w = await workspace();
    w.choose(ActionType.compress);
    expect(
      w.add([Source.file('a.mp4'), Source.file('a.mp4'), Source.file('b.mp3')]),
      2,
    );
    expect(w.jobs.first.options.quality, 28);
    expect(w.jobs.last.options.action, ActionType.audio);
    w.choose(ActionType.gif);
    w.applyAll();
    w.options.width = '320';
    expect(w.jobs.last.options.width, '480');
    w.remove(w.selected);
    expect(w.selected, w.jobs.single);
    w.remove(null);
    expect(w.selected, isNull);
  });
  testWidgets('add multiple links, switch tools and edit a task', (
    tester,
  ) async {
    final w = await workspace();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1140, 780);
    await tester.pumpWidget(MainApp(w));
    await tester.pumpAndSettle();
    expect(find.text('任务队列'), findsOneWidget);
    await tester.tap(find.text('添加链接'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'https://example.org/media.mp4?a=1&b=2\nhttps://example.org/video',
    );
    await tester.tap(find.text('加入队列'));
    await tester.pumpAndSettle();
    expect(w.jobs.length, 2);
    await tester.tap(find.text('提取音频'));
    await tester.pumpAndSettle();
    expect(w.selected!.options.format, 'mp3');
    await tester.tap(find.text('应用到全部'));
    await tester.pumpAndSettle();
    expect(w.jobs.last.options.format, 'mp3');
    expect(tester.takeException(), isNull);
  });
  testWidgets('all tools fit the minimum window and language switching', (
    tester,
  ) async {
    final w = await workspace();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(850, 585);
    w.add([Source.link('https://example.com/test.mp4')]);
    await tester.pumpWidget(MainApp(w));
    await tester.pumpAndSettle();
    for (final lang in [0, 1, 2]) {
      w.settings('', lang, false);
      for (final tool in ActionType.values) {
        w.choose(tool);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    }
  });
}
