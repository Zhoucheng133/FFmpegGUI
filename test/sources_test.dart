import 'dart:convert';
import 'dart:io';

import 'package:ffmpeg_gui/media.dart';
import 'package:ffmpeg_gui/sources.dart';
import 'package:flutter_test/flutter_test.dart';

class _Client extends Fake implements HttpClient {
  final String contentType;
  final int status;
  final String body;
  final requests = <Uri>[];
  _Client(this.body, {this.contentType = 'text/html', this.status = 200});
  @override
  set connectionTimeout(Duration? value) {}
  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    requests.add(url);
    return _Request(this);
  }

  @override
  void close({bool force = false}) {}
}

class _Request extends Fake implements HttpClientRequest {
  final _Client client;
  _Request(this.client);
  @override
  Future<HttpClientResponse> close() async => _Response(client);
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  final _Client client;
  _Response(this.client);
  @override
  int get statusCode => client.status;
  @override
  List<RedirectInfo> get redirects => [];
  @override
  HttpHeaders get headers => _Headers(client.contentType);
  Stream<List<int>> get _stream => Stream.value(utf8.encode(client.body));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  @override
  listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _stream.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
}

class _Headers extends Fake implements HttpHeaders {
  final String type;
  _Headers(this.type);
  @override
  ContentType get contentType => ContentType.parse(type);
}

void main() {
  const url = 'https://example.test/watch?id=1';
  test(
    'auto detection avoids prefetching direct media and signed links',
    () async {
      final http = _Client('', contentType: 'video/mp4');
      await HttpOverrides.runZoned(() async {
        final resolver = LinkResolver();
        for (final source in [
          Source.link('$url&token=abc', LinkMode.direct),
          Source.link('https://example.test/a.M3U8?token=abc'),
        ]) {
          expect((await resolver.resolve(source)).path, source.path);
        }
        expect(http.requests, isEmpty);
        expect((await resolver.resolve(Source.link(url))).path, url);
        expect(http.requests, hasLength(1));
      }, createHttpClient: (_) => http);
    },
  );
  test('HTML resolution, referer and non-media responses', () async {
    final http = _Client(
      '<video><source src="/clip.webm?x=1&amp;y=2"></video>',
    );
    final source = Source.link(url);
    final input = await HttpOverrides.runZoned(
      () => LinkResolver().resolve(source),
      createHttpClient: (_) => http,
    );
    expect(input.path, 'https://example.test/clip.webm?x=1&y=2');
    expect(input.referer, 'https://example.test/');
    for (final (client, reason) in [
      (_Client('<html></html>'), Problem.page),
      (_Client('', status: 403), Problem.network),
    ]) {
      await HttpOverrides.runZoned(
        () => expectLater(LinkResolver().resolve(source), throwsA(reason)),
        createHttpClient: (_) => client,
      );
    }
  });
}
