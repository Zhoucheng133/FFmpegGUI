import 'dart:io';
import 'package:path/path.dart' as p;

enum ActionType { convert, compress, trim, remux, audio, mute, gif, frame }

enum LinkMode { auto, direct, page }

enum JobState { pending, resolving, running, done, failed, cancelled }

enum Problem {
  link,
  page,
  network,
  time,
  range,
  name,
  size,
  subtitle,
  executable,
  output,
  process,
  empty,
  cancelled,
}

const audioExtensions = {
  'mp3',
  'm4a',
  'aac',
  'wav',
  'flac',
  'ogg',
  'opus',
  'wma',
  'aiff',
  'ac3',
  'mka',
};
const mediaExtensions = {
  ...audioExtensions,
  'mp4',
  'mkv',
  'm4v',
  'avi',
  'flv',
  'mov',
  'webm',
  'wmv',
  'mpg',
  'mpeg',
  'vob',
  'ts',
  'mts',
  'm2ts',
  '3gp',
  'ogv',
  'mxf',
  'm3u8',
  'mpd',
  'gif',
};

String extension(String name) =>
    p.extension(name).toLowerCase().replaceFirst('.', '');

Uri checkedUri(String text) {
  final uri = Uri.tryParse(text);
  if (uri == null ||
      !{'http', 'https'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      RegExp(r'[\s\\\x00-\x1f]').hasMatch(text) ||
      uri.port < 1 ||
      uri.port > 65535) {
    throw Problem.link;
  }
  return uri;
}

bool validName(String value) =>
    value.trim().isNotEmpty &&
    !RegExp(r'[<>:"/\\|?*\x00-\x1f]|[. ]$').hasMatch(value) &&
    !RegExp(
      r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)',
      caseSensitive: false,
    ).hasMatch(value);

class Source {
  final String path;
  final Uri? uri;
  final LinkMode mode;
  final String title;
  Source.file(String file)
    : path = p.absolute(file),
      uri = null,
      mode = LinkMode.direct,
      title = p.basename(file);
  Source._(this.path, this.uri, this.mode, this.title);

  factory Source.link(String text, [LinkMode mode = LinkMode.auto]) {
    final path = text.trim();
    final uri = checkedUri(path);
    String name = '';
    try {
      name = uri.pathSegments.lastOrNull ?? '';
    } on FormatException {
      name = '';
    }
    return Source._(path, uri, mode, name.isEmpty ? uri.host : name);
  }

  bool get audioOnly => audioExtensions.contains(extension(title));
  String get stem {
    final base = p
        .basenameWithoutExtension(
          title.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_'),
        )
        .trim();
    final short = String.fromCharCodes(base.runes.take(55));
    return validName(short) ? short : 'media';
  }
}

// Accept seconds or [HH:]MM:SS with millisecond precision.
double seconds(String input) {
  final text = input.trim();
  if (text.isEmpty) return 0;
  if (!RegExp(r'^(?:\d+:){0,2}\d+(?:\.\d{1,3})?$').hasMatch(text))
    throw Problem.time;
  final parts = text.split(':').map(double.parse).toList();
  if (parts.skip(1).any((n) => n >= 60)) throw Problem.time;
  final value = parts.fold<double>(0, (sum, n) => sum * 60 + n);
  if (!value.isFinite || value > 1e9) throw Problem.time;
  return value;
}

const audioCodecs = {
  'mp3': 'libmp3lame',
  'm4a': 'aac',
  'aac': 'aac',
  'wav': 'pcm_s16le',
  'flac': 'flac',
  'opus': 'libopus',
};
const videoCodecs = {
  'libx264': 'H.264 / x264',
  'libx265': 'H.265 / x265',
  'libaom-av1': 'AV1 / AOM',
  'h264_videotoolbox': 'H.264 / Apple',
  'hevc_videotoolbox': 'H.265 / Apple',
  'h264_nvenc': 'H.264 / NVIDIA',
  'hevc_nvenc': 'H.265 / NVIDIA',
  'h264_amf': 'H.264 / AMD',
  'hevc_amf': 'H.265 / AMD',
};

class Options {
  final ActionType action;
  String format,
      encoder = 'libx264',
      preset = 'medium',
      start = '',
      end = '',
      width = '',
      height = '';
  int quality,
      fps = 0,
      bitRate = 192,
      volume = 100,
      channels = 0,
      videoTrack = 0,
      audioTrack = 0;
  String? subtitle;
  int? subtitleTrack;
  String sound = 'aac';

  Options([this.action = ActionType.convert])
    : quality = action == ActionType.compress ? 28 : 23,
      format = switch (action) {
        ActionType.audio => 'mp3',
        ActionType.frame => 'jpg',
        ActionType.gif => 'gif',
        ActionType.remux => 'mkv',
        _ => 'mp4',
      } {
    if (action == ActionType.gif) {
      width = '480';
      fps = 12;
      end = '5';
    }
    if (action == ActionType.trim) end = '10';
    if (action == ActionType.compress) bitRate = 128;
  }

  Options copy() => Options(action)
    ..format = format
    ..encoder = encoder
    ..preset = preset
    ..start = start
    ..end = end
    ..width = width
    ..height = height
    ..quality = quality
    ..fps = fps
    ..bitRate = bitRate
    ..volume = volume
    ..channels = channels
    ..videoTrack = videoTrack
    ..audioTrack = audioTrack
    ..subtitle = subtitle
    ..subtitleTrack = subtitleTrack
    ..sound = sound;

  bool get encodeVideo => const {
    ActionType.convert,
    ActionType.compress,
    ActionType.trim,
  }.contains(action);
  bool get visual =>
      encodeVideo || action == ActionType.gif || action == ActionType.frame;
  bool get software => encoder.startsWith('lib');
  bool get encodeAudio =>
      action == ActionType.audio || (encodeVideo && sound != 'copy');
  double? get duration => end.trim().isEmpty || action == ActionType.frame
      ? null
      : seconds(end) - seconds(start);

  void validate() {
    seconds(start);
    if ((duration ?? 1) <= 0 ||
        (action == ActionType.trim &&
            end.trim().isEmpty &&
            seconds(start) == 0))
      throw Problem.range;
    if (visual) {
      for (final field in [width, height]) {
        if (field.isEmpty) continue;
        final value = int.tryParse(field) ?? 0;
        if (value < 2 || value > 16384 || (encodeVideo && value.isOdd))
          throw Problem.size;
      }
    }
    if (encodeVideo && subtitle != null && !File(subtitle!).existsSync())
      throw Problem.subtitle;
  }
}

class Job {
  final Source source;
  Options options;
  String _name;
  String get name => _name.trim().isEmpty ? source.stem : _name;
  set name(String value) => _name = value;
  JobState state = JobState.pending;
  final log = <String>[];
  String? output;
  Problem? error;
  double? progress;
  String speed = '';
  Job(this.source, this.options) : _name = source.stem;

  String get fileName => '$name.${options.format}';
  void reset() {
    state = JobState.pending;
    progress = null;
    output = null;
    error = null;
    speed = '';
  }
}

// The subtitle filename is parsed twice, first as a filter graph, then as AVOptions.
String escapeSubtitle(String value) {
  String escape(String input, String special) =>
      input.split('').map((c) => special.contains(c) ? '\\$c' : c).join();
  return escape(escape(value, "\\':"), "\\'[],;");
}

List<String> arguments(
  Options o,
  String input,
  String output, {
  bool network = false,
  String? referer,
}) {
  o.validate();
  final start = seconds(o.start);
  final duration = o.duration;
  final args = <String>[
    '-hide_banner',
    '-nostdin',
    '-n',
    '-nostats',
    '-progress',
    'pipe:1',
    if (network) ...[
      '-protocol_whitelist',
      'http,https,tcp,tls,crypto,httpproxy',
      '-rw_timeout',
      '20000000',
      '-reconnect',
      '1',
      '-reconnect_streamed',
      '1',
      '-reconnect_delay_max',
      '5',
      if (referer != null) ...['-referer', referer],
    ],
    if (start > 0) ...['-ss', start.toStringAsFixed(3)],
    '-i',
    input,
    if (duration != null) ...['-t', duration.toStringAsFixed(3)],
  ];
  final video = '0:V:${o.videoTrack}', audio = '0:a:${o.audioTrack}';
  if (o.action == ActionType.remux) {
    args.addAll(['-map', '0:V?', '-map', '0:a?', '-map', '0:s?', '-c', 'copy']);
  } else if (o.action == ActionType.mute) {
    args.addAll(['-map', video, '-an', '-c:v', 'copy']);
  } else if (o.action == ActionType.audio) {
    args.addAll(['-map', audio, '-vn', '-c:a', audioCodecs[o.format]!]);
  } else {
    args.addAll(['-map', video]);
    final filters = <String>[];
    if (o.encodeVideo) {
      args.addAll([
        '-map',
        o.audioTrack == 0 ? '$audio?' : audio,
        '-c:v',
        o.encoder,
        if (o.software) ...[
          '-crf',
          '${o.quality}',
          if (o.encoder != 'libaom-av1') ...['-preset', o.preset],
        ] else ...[
          '-b:v',
          '4M',
        ],
        '-pix_fmt',
        'yuv420p',
        '-c:a',
        o.sound,
        if ((o.encoder.contains('265') || o.encoder.contains('hevc')) &&
            {'mp4', 'mov'}.contains(o.format)) ...[
          '-tag:v',
          'hvc1',
        ],
      ]);
      if (o.subtitle != null)
        filters.add("subtitles=filename=${escapeSubtitle(o.subtitle!)}");
      if (o.subtitleTrack != null && !network)
        filters.add(
          "subtitles=filename=${escapeSubtitle(input)}:si=${o.subtitleTrack}",
        );
      if (o.subtitleTrack != null && network) throw Problem.subtitle;
    } else {
      args.add('-an');
      if (o.action == ActionType.frame)
        args.addAll([
          '-frames:v',
          '1',
          '-update',
          '1',
          if (o.format == 'jpg') ...['-q:v', '2'],
        ]);
    }
    if (o.fps > 0) filters.add('fps=${o.fps}');
    if (o.width.isNotEmpty || o.height.isNotEmpty) {
      filters.add(
        'scale=${o.width.isEmpty ? '-2' : int.parse(o.width)}:${o.height.isEmpty ? '-2' : int.parse(o.height)}:flags=lanczos',
      );
      filters.add('setsar=1');
    } else if (o.encodeVideo) {
      filters.add('pad=ceil(iw/2)*2:ceil(ih/2)*2');
    }
    if (o.action == ActionType.gif) {
      filters.add('split[a][b];[a]palettegen[p];[b][p]paletteuse');
      args.addAll(['-loop', '0']);
    }
    if (filters.isNotEmpty) args.addAll(['-vf', filters.join(',')]);
  }
  if (o.encodeAudio) {
    args.addAll([
      if (!{'flac', 'wav'}.contains(o.format)) ...['-b:a', '${o.bitRate}k'],
      if (o.channels != 0) ...['-ac', '${o.channels}'],
      if (o.volume != 100) ...['-af', 'volume=${o.volume / 100}'],
    ]);
  }
  if ({'mp4', 'mov', 'm4a'}.contains(o.format))
    args.addAll(['-movflags', '+faststart']);
  return [...args, output];
}
