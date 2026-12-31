import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:html/parser.dart' as html;
import 'media.dart';

typedef MediaInput = ({String path, String? referer});

Uri mediaFromPage(String body, Uri page, {bool audio = false}) {
  final doc = html.parse(body);
  final base =
      page.tryResolve(
        doc.querySelector('base[href]')?.attributes['href'] ?? '',
      ) ??
      page;
  for (final kind in audio ? ['audio', 'video'] : ['video', 'audio']) {
    for (final node in doc.querySelectorAll(
      '$kind[src], $kind source[src], meta[property="og:$kind"], meta[property="og:$kind:url"], meta[property="og:$kind:secure_url"]',
    )) {
      final value = (node.attributes['src'] ?? node.attributes['content'] ?? '')
          .trim();
      if (value.isEmpty || value.startsWith('#')) continue;
      final uri = base.tryResolve(value);
      if (uri == null || uri == page) continue;
      try {
        return checkedUri(uri.toString());
      } on Problem {
        continue;
      }
    }
  }
  throw Problem.page;
}

extension on Uri {
  Uri? tryResolve(String value) {
    try {
      return resolve(value);
    } on FormatException {
      return null;
    }
  }
}

class LinkResolver {
  HttpClient? _client;
  void cancel() => _client?.close(force: true);

  Future<MediaInput> resolve(Source source, {bool audio = false}) async {
    final uri = source.uri;
    if (uri == null ||
        source.mode == LinkMode.direct ||
        (source.mode == LinkMode.auto &&
            mediaExtensions.contains(extension(uri.path)))) {
      return (path: source.path, referer: null);
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    _client = client;
    try {
      return await _inspect(
        client,
        uri,
        audio,
        source.mode,
      ).timeout(const Duration(seconds: 20));
    } on Problem {
      rethrow;
    } on Exception {
      throw Problem.network;
    } finally {
      client.close(force: true);
      _client = null;
    }
  }

  Future<MediaInput> _inspect(
    HttpClient client,
    Uri uri,
    bool audio,
    LinkMode mode,
  ) async {
    final request = await client.getUrl(uri);
    final response = await request.close();
    if (response.statusCode < 200 || response.statusCode >= 300)
      throw Problem.network;
    final type = response.headers.contentType?.mimeType;
    if (mode == LinkMode.auto &&
        !{'text/html', 'application/xhtml+xml'}.contains(type)) {
      return (path: uri.toString(), referer: null);
    }
    final page = response.redirects.fold<Uri>(
      uri,
      (url, r) => url.resolveUri(r.location),
    );
    final bytes = <int>[];
    await for (final chunk in response) {
      if (bytes.length + chunk.length > 2 * 1024 * 1024) throw Problem.page;
      bytes.addAll(chunk);
    }
    final body = utf8.decode(bytes, allowMalformed: true);
    final media = mediaFromPage(body, page, audio: audio);
    return (path: media.toString(), referer: page.origin + '/');
  }
}
