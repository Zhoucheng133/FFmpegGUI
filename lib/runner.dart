import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'media.dart';
import 'sources.dart';

String? get homePath =>
    Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];

String discoverFFmpeg() {
  final binary = Platform.isWindows ? 'ffmpeg.exe' : 'ffmpeg';
  final folders = [
    ...?Platform.environment['PATH']?.split(Platform.isWindows ? ';' : ':'),
    if (homePath != null) p.join(homePath!, 'ffmpeg'),
    if (homePath != null) p.join(homePath!, '.local', 'bin'),
    if (!Platform.isWindows) ...[
      '/opt/homebrew/bin',
      '/usr/local/bin',
      '/usr/bin',
    ],
  ];
  for (final folder in folders.where(p.isAbsolute)) {
    final path = p.join(folder, binary);
    if (File(path).existsSync()) return path;
  }
  return '';
}

String defaultDirectory() {
  if (homePath == null) return '';
  final downloads = p.join(homePath!, 'Downloads');
  return Directory(downloads).existsSync() ? downloads : homePath!;
}

String availablePath(String folder, Job job) {
  if (!validName(job.name)) throw Problem.name;
  var path = p.join(folder, job.fileName);
  for (
    int n = 1;
    FileSystemEntity.typeSync(path, followLinks: false) !=
        FileSystemEntityType.notFound;
    n++
  ) {
    path = p.join(folder, '${job.name} ($n).${job.options.format}');
  }
  return path;
}

final _url = RegExp(r'''https?://[^\s"'<>]+''', caseSensitive: false);
String redact(String text) => text.replaceAllMapped(_url, (m) {
  final u = Uri.tryParse(m[0]!);
  return u == null ? '…' : '${u.scheme}://${u.host}/…';
});

class ProgressReader {
  final Job job;
  double? total;
  ProgressReader(this.job) : total = job.options.duration;

  void line(String text) {
    final duration = RegExp(
      r'Duration:\s*(\d{1,5}:[0-5]\d:[0-5]\d(?:\.\d{1,3})?)',
    ).firstMatch(text);
    if (duration != null) {
      final length = seconds(duration[1]!) - seconds(job.options.start);
      if (length > 0 && (total == null || total! > length)) total = length;
    }
    if (text.startsWith('out_time_us=') && total != null) {
      final us = int.tryParse(text.split('=').last);
      if (us != null) job.progress = (us / 1000000 / total!).clamp(0.0, 0.999);
    } else if (text.startsWith('speed=')) {
      job.speed = text.substring(6).trim();
    }
  }
}

class Runner {
  final void Function() changed;
  final _resolver = LinkResolver();
  Process? _process;
  bool _cancelled = false;
  Runner(this.changed);

  void cancel() {
    _cancelled = true;
    _resolver.cancel();
    _process?.kill(ProcessSignal.sigkill);
  }

  void _check() {
    if (_cancelled) throw Problem.cancelled;
  }

  Future<void> run(Job job, String binary, String folder) async {
    _cancelled = false;
    job.reset();
    job.log.clear();
    job.state = JobState.resolving;
    changed();
    Directory? staging;
    void record(String line) {
      if (job.log.length >= 200) job.log.removeAt(0);
      job.log.add(redact(line));
    }

    try {
      if (binary.isEmpty || !p.isAbsolute(binary) || !File(binary).existsSync())
        throw Problem.executable;
      if (folder.isEmpty ||
          !p.isAbsolute(folder) ||
          !Directory(folder).existsSync())
        throw Problem.output;
      job.options.validate();
      if (!validName(job.name)) throw Problem.name;
      final input = await _resolver.resolve(
        job.source,
        audio: job.options.action == ActionType.audio,
      );
      _check();
      staging = await Directory(folder).createTemp('.ffmpeg-');
      _check();
      final result = File(p.join(staging.path, 'result.${job.options.format}'));
      final args = arguments(
        job.options,
        input.path,
        result.path,
        network: job.source.uri != null,
        referer: input.referer,
      );
      record(
        ['ffmpeg', ...args].map((s) => s.contains(' ') ? '"$s"' : s).join(' '),
      );
      job.state = JobState.running;
      changed();
      final process = await Process.start(binary, args, runInShell: false);
      _process = process;
      if (_cancelled) process.kill(ProcessSignal.sigkill);
      final reader = ProgressReader(job);
      Future<void> consume(Stream<List<int>> stream, bool log) async {
        await for (final line
            in stream
                .transform(const Utf8Decoder(allowMalformed: true))
                .transform(const LineSplitter())) {
          if (log) record(line);
          reader.line(line);
          if (line.startsWith('progress=')) changed();
        }
      }

      await Future.wait([
        consume(process.stdout, false),
        consume(process.stderr, true),
      ]);
      final code = await process.exitCode;
      _process = null;
      _check();
      if (code != 0) throw Problem.process;
      if (!result.existsSync() || result.lengthSync() == 0) throw Problem.empty;
      // Only publish complete files. Re-evaluate collisions after long jobs.
      final destination = availablePath(folder, job);
      result.renameSync(destination);
      job.output = destination;
      job.progress = 1;
      job.state = JobState.done;
    } catch (e) {
      job.error = _cancelled
          ? Problem.cancelled
          : switch (e) {
              Problem reason => reason,
              ProcessException _ => Problem.executable,
              FileSystemException _ => Problem.output,
              _ => Problem.process,
            };
      if (e is! Problem) record(e.toString());
      job.state = _cancelled ? JobState.cancelled : JobState.failed;
    } finally {
      _process?.kill(ProcessSignal.sigkill);
      _process = null;
      if (staging != null) {
        try {
          await staging.delete(recursive: true);
        } on FileSystemException catch (e) {
          record(e.toString());
        }
      }
      changed();
    }
  }
}
