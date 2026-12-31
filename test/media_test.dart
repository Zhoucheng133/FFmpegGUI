import 'package:ffmpeg_gui/media.dart';
import 'package:ffmpeg_gui/runner.dart';
import 'package:ffmpeg_gui/sources.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('URL validation, filename and query privacy', () {
    for (final url in [
      '',
      'ftp://host/a',
      'file:///tmp/a',
      'https://',
      'https://x y',
      'https://user:pass@example.com',
    ]) {
      expect(() => Source.link(url), throwsA(Problem.link));
    }
    final source = Source.link(
      ' https://test.example/a%20b%3Fc.MP3?token=abc&lang=en#1 ',
    );
    expect(source.audioOnly, isTrue);
    expect(source.stem, 'a b_c');
    expect(redact('Input ${source.path}'), isNot(contains('token')));
    expect(validName('../output'), isFalse);
    expect(validName('a.mp4'), isTrue);
    expect(validName('NUL'), isFalse);
  });
  test(
    'resolve relative sources, HTML entities, audio priority and base tag',
    () {
      final page = Uri.parse('https://example.org/videos/page');
      const markup =
          '<base href="../assets/"><video src="file:///bad"><source src="clip.m3u8?a=1&amp;b=2"></video><audio src="//audio.example/a.mp3">';
      expect(
        mediaFromPage(markup, page).toString(),
        'https://example.org/assets/clip.m3u8?a=1&b=2',
      );
      expect(mediaFromPage(markup, page, audio: true).host, 'audio.example');
      expect(
        () => mediaFromPage('<video src="javascript:bad">', page),
        throwsA(Problem.page),
      );
    },
  );
  test('clip bounds and duration', () {
    expect(seconds('1:01:02.125'), 3662.125);
    expect(() => seconds('0:60'), throwsA(Problem.time));
    expect(() => seconds('-2'), throwsA(Problem.time));
    final o = Options(ActionType.trim)
      ..start = '3.25'
      ..end = '8';
    expect(
      arguments(o, 'in', 'out'),
      containsAllInOrder(['-ss', '3.250', '-i', 'in', '-t', '4.750']),
    );
    o.end = '2';
    expect(o.validate, throwsA(Problem.range));
  });
  test(
    'network options precede input, no file protocol, no shell splitting',
    () {
      const url = 'https://example.org/a.m3u8?a=1&b=2';
      final args = arguments(Options(), url, '/a b/result.mp4', network: true);
      expect(
        args,
        containsAllInOrder(['-reconnect', '1', '-i', url, '-map', '0:a:0?']),
      );
      expect(
        args[args.indexOf('-protocol_whitelist') + 1],
        isNot(contains('file')),
      );
      expect(args.last, '/a b/result.mp4');
      expect(args, contains('-n'));
      expect(
        arguments(Options(ActionType.mute), 'local', 'out'),
        isNot(contains('-reconnect')),
      );
    },
  );
  test('copy modes avoid encoding and video filters', () {
    for (final type in [ActionType.remux, ActionType.mute]) {
      final args = arguments(Options(type), 'in', 'out');
      expect(args, contains('copy'));
      expect(args, isNot(contains('-vf')));
    }
  });
  test('invalid dimensions and progress', () {
    expect((Options()..height = '333').validate, throwsA(Problem.size));
    final job = Job(Source.file('video.mp4'), Options()..start = '2');
    ProgressReader(job)
      ..line('  Duration: 00:00:12.00, start: 0')
      ..line('out_time_us=5000000');
    expect(job.progress, 0.5);
  });
}
