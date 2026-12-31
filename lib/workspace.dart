import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'media.dart';
import 'capabilities.dart';
import 'runner.dart';

const locales = [Locale('en', 'US'), Locale('zh', 'CN'), Locale('zh', 'TW')];

class Workspace extends ChangeNotifier {
  final SharedPreferences prefs;
  late String binary, folder;
  late int language;
  late bool notifications;
  final jobs = <Job>[];
  Job? selected, current;
  bool running = false, pauseAfter = false;
  late final runner = Runner(notifyListeners);
  Options defaults = Options();
  Options get options => selected?.options ?? defaults;

  Workspace(this.prefs) {
    binary = prefs.getString('ffmpeg') ?? '';
    if (binary.isEmpty || !File(binary).existsSync()) binary = discoverFFmpeg();
    folder = prefs.getString('output') ?? '';
    if (folder.isEmpty) folder = defaultDirectory();
    final local = WidgetsBinding.instance.platformDispatcher.locale;
    language =
        (prefs.getInt('langIndex') ??
                (local.languageCode != 'zh'
                    ? 0
                    : (local.scriptCode == 'Hant' ||
                              {'TW', 'HK', 'MO'}.contains(local.countryCode)
                          ? 2
                          : 1)))
            .clamp(0, 2);
    notifications = prefs.getBool('useNotification') ?? false;
  }

  Capabilities? capabilities;

  void adapt(Options options) {
    final caps = capabilities;
    if (caps == null) return;
    if (options.encodeVideo &&
        !caps.video.containsKey(options.encoder) &&
        caps.video.isNotEmpty) {
      options.encoder = caps.video.keys.first;
    }
    if (options.action == ActionType.audio &&
        !caps.audio.contains(options.format) &&
        caps.audio.isNotEmpty) {
      options.format = caps.audio.first;
    }
    if (options.encodeVideo &&
        !caps.encoders.contains(options.sound) &&
        options.sound != 'copy') {
      options.sound = caps.encoders.contains('aac') ? 'aac' : 'copy';
    }
  }

  void settings(
    String path,
    int locale,
    bool notify, {
    Capabilities? detected,
  }) {
    capabilities = detected;
    adapt(defaults);
    for (final j in jobs.where((j) => j.state != JobState.done)) {
      adapt(j.options);
    }
    binary = path.trim();
    language = locale;
    notifications = notify;
    prefs.setString('ffmpeg', binary);
    prefs.setInt('langIndex', language);
    prefs.setBool('useNotification', notifications);
    notifyListeners();
  }

  void setFolder(String value) {
    folder = value;
    prefs.setString('output', value);
    notifyListeners();
  }

  int add(Iterable<Source> sources) {
    if (running) return 0;
    final paths = jobs.map((j) => j.source.path).toSet();
    final batch = <Job>[];
    for (final source in sources) {
      if (!paths.add(source.path)) continue;
      final options = source.audioOnly && defaults.action != ActionType.audio
          ? Options(ActionType.audio)
          : defaults.copy();
      adapt(options);
      batch.add(Job(source, options));
    }
    if (batch.isNotEmpty) {
      selected = batch.first;
      jobs.addAll(batch);
      notifyListeners();
    }
    return batch.length;
  }

  void select(Job job) {
    selected = job;
    notifyListeners();
  }

  void remove(Job? job) {
    if (running) return;
    if (job == null) {
      jobs.clear();
      selected = null;
    } else {
      final index = jobs.indexOf(job);
      jobs.remove(job);
      if (selected == job)
        selected = jobs.isEmpty ? null : jobs[index.clamp(0, jobs.length - 1)];
    }
    notifyListeners();
  }

  void edit(VoidCallback update) {
    if (running) return;
    update();
    selected?.reset();
    notifyListeners();
  }

  void choose(ActionType action) {
    edit(() {
      final next = Options(action);
      adapt(next);
      if (selected == null) {
        defaults = next;
      } else {
        selected!.options = next;
      }
    });
  }

  void applyAll() {
    if (running) return;
    defaults = options.copy();
    for (final job in jobs.where(
      (job) => job != selected && job.state != JobState.done,
    )) {
      job.options = defaults.copy();
      job.reset();
    }
    notifyListeners();
  }

  void pause() {
    pauseAfter = !pauseAfter;
    notifyListeners();
  }

  void stop() {
    pauseAfter = true;
    runner.cancel();
    notifyListeners();
  }

  Future<void> run({Job? only}) async {
    if (running) return;
    running = true;
    pauseAfter = false;
    try {
      for (final job in only == null ? jobs : [only]) {
        if (pauseAfter) break;
        if (job.state == JobState.done && only == null) continue;
        current = job;
        await runner.run(job, binary, folder);
      }
    } finally {
      current = null;
      running = false;
      notifyListeners();
    }
  }
}
