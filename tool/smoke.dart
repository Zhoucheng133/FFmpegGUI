// Run with dart run tool/smoke.dart on a machine with FFmpeg in PATH.
import 'dart:convert';
import 'dart:io';
import 'package:ffmpeg_gui/media.dart';
import 'package:ffmpeg_gui/capabilities.dart';
import 'package:ffmpeg_gui/runner.dart';
import 'package:path/path.dart' as p;

Future<void> main(List<String> args) async {
  final binary = discoverFFmpeg();
  if (binary.isEmpty) throw StateError('FFmpeg missing');
  final caps = await Capabilities.inspect(binary);
  if (caps == null ||
      !caps.video.containsKey('libx264') ||
      !caps.demuxers.contains('hls'))
    throw StateError('FFmpeg with H.264 and HLS required');
  stdout.writeln(
    'FFmpeg ${caps.version}, ${caps.encoders.length} encoders, ${caps.demuxers.length} demuxers',
  );
  final dir = await Directory.systemTemp.createTemp('ffmpeg gui ');
  HttpServer? server;
  final runner = Runner(() {});
  final sample = File(p.join(dir.path, "测试 'clip', [a].mp4"));
  Future<void> ffmpeg(List<String> args) async {
    final result = await Process.run(binary, ['-v', 'error', ...args]);
    if (result.exitCode != 0) throw StateError(result.stderr);
  }

  Future<void> check(Source source, Options options) async {
    final job = Job(source, options);
    await runner.run(job, binary, dir.path);
    if (job.output == null || job.output == sample.path)
      throw StateError('${job.error}\n${job.log.join('\n')}');
    await ffmpeg(['-i', job.output!, '-f', 'null', '-']);
    stdout.writeln(
      'OK ${options.action.name} ${source.uri?.path ?? "local"} → ${job.fileName}',
    );
  }

  try {
    await ffmpeg([
      '-f',
      'lavfi',
      '-i',
      'testsrc2=size=192x108:rate=15',
      '-f',
      'lavfi',
      '-i',
      'sine=frequency=440',
      '-t',
      '2',
      '-c:v',
      'libx264',
      '-c:a',
      'aac',
      sample.path,
    ]);
    final src = Source.file(sample.path);
    for (final type in ActionType.values) {
      final o = Options(type);
      if (type == ActionType.trim) {
        o.start = '0.2';
        o.end = '1';
      }
      if (type == ActionType.compress) {
        o.height = '80';
        o.volume = 50;
      }
      await check(src, o);
    }
    final sub = File(p.join(dir.path, "it's [1], test.srt"));
    await sub.writeAsString('1\n00:00:00,000 --> 00:00:01,500\nTest\n\n');
    await check(src, Options()..subtitle = sub.path);
    await ffmpeg([
      '-i',
      sample.path,
      '-c',
      'copy',
      '-f',
      'hls',
      '-hls_time',
      '1',
      p.join(dir.path, 'index.m3u8'),
    ]);
    await check(
      Source.file(p.join(dir.path, 'index.m3u8')),
      Options(ActionType.audio),
    );
    await check(
      Source.file(p.join(dir.path, src.stem + '.mp3')),
      Options(ActionType.audio)..format = 'flac',
    );
    await ffmpeg([
      '-i',
      sample.path,
      '-an',
      '-c:v',
      'copy',
      p.join(dir.path, 'silent.mp4'),
    ]);
    await check(Source.file(p.join(dir.path, 'silent.mp4')), Options());
    final cancelJob = Job(src, Options());
    final running = runner.run(cancelJob, binary, dir.path);
    runner.cancel();
    await running;
    if (cancelJob.state != JobState.cancelled) throw StateError('Stop failed');
    stdout.writeln('OK cancellation');
    if (!args.contains('--offline')) {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        final response = req.response;
        if (req.uri.path == '/watch') {
          response.headers.contentType = ContentType.html;
          response.write(
            '<video><source src="/video.mp4?token=a&amp;b=c"></video>',
          );
        } else {
          final name = req.uri.pathSegments.last;
          final media = name == 'video.mp4'
              ? sample
              : File(p.join(dir.path, p.basename(name)));
          final data = await media.readAsBytes();
          response.headers.set(
            'Content-Type',
            name.endsWith('m3u8')
                ? 'application/vnd.apple.mpegurl'
                : 'video/mp2t',
          );
          response.contentLength = data.length;
          response.add(data);
        }
        await response.close();
      });
      final base = 'http://127.0.0.1:${server.port}';
      for (final path in ['/video.mp4?x=1&y=2', '/watch', '/index.m3u8']) {
        await check(Source.link(base + path), Options(ActionType.audio));
      }
    }
    final bad = File(p.join(dir.path, 'bad.mp4'))
      ..writeAsBytesSync(utf8.encode('broken'));
    final job = Job(Source.file(bad.path), Options());
    await runner.run(job, binary, dir.path);
    if (job.state != JobState.failed ||
        dir.listSync().whereType<Directory>().isNotEmpty)
      throw StateError('Failure cleanup');
    stdout.writeln('OK invalid input cleanup');
  } finally {
    await server?.close(force: true);
    await dir.delete(recursive: true);
  }
}
