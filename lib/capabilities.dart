import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'media.dart';

class Capabilities {
  final String version;
  final Set<String> encoders, demuxers;
  Capabilities(this.version, this.encoders, this.demuxers);

  Map<String, String> get video => Map.fromEntries(
    videoCodecs.entries.where((item) => encoders.contains(item.key)),
  );
  List<String> get audio => audioCodecs.keys
      .where((ext) => encoders.contains(audioCodecs[ext]))
      .toList();

  static Future<Capabilities?> inspect(String binary) async {
    if (binary.isEmpty || !p.isAbsolute(binary) || !File(binary).existsSync())
      return null;
    Future<String> query(String option) async {
      final process = await Process.start(binary, [option]);
      final timer = Timer(
        const Duration(seconds: 5),
        () => process.kill(ProcessSignal.sigkill),
      );
      try {
        const decoder = Utf8Decoder(allowMalformed: true);
        final values = await Future.wait([
          process.stdout.transform(decoder).join(),
          process.stderr.transform(decoder).join(),
        ]);
        if (await process.exitCode != 0) throw const FormatException();
        return values.join('\n');
      } finally {
        timer.cancel();
      }
    }

    try {
      final listing = await query('-encoders');
      final version = RegExp(r'ffmpeg version (\S+)').firstMatch(listing)?[1];
      if (version == null) return null;
      final encoders = RegExp(
        r'^\s*[VA][A-Z.]{5}\s+([\w-]+)',
        multiLine: true,
      ).allMatches(listing).map((m) => m[1]!).toSet();
      final formats = await query('-demuxers');
      final demuxers = RegExp(
        r'^\s*D\s+([\w,]+)',
        multiLine: true,
      ).allMatches(formats).expand((m) => m[1]!.split(',')).toSet();
      return Capabilities(version, encoders, demuxers);
    } on Exception {
      return null;
    }
  }
}
