import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/update_checker.dart';

class _Headers implements HttpHeaders {
  final values = <String, Object>{};
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    values[name] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(this.statusCode, this.body);
  @override
  final int statusCode;
  final Stream<List<int>> body;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => body.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Request implements HttpClientRequest {
  _Request(this.response);
  final HttpClientResponse response;
  @override
  final _Headers headers = _Headers();
  @override
  Future<HttpClientResponse> close() async => response;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client implements HttpClient {
  _Client(this.request);
  final Future<HttpClientRequest> request;
  Uri? requested;
  bool forcedClosed = false;
  void Function()? onClose;
  @override
  Duration? connectionTimeout;
  @override
  Future<HttpClientRequest> getUrl(Uri uri) {
    requested = uri;
    return request;
  }

  @override
  void close({bool force = false}) {
    forcedClosed = force;
    onClose?.call();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<UpdateRelease?> _check(_Client client) => HttpOverrides.runZoned(
  () => GithubUpdateChecker().check('0.2.0+1'),
  createHttpClient: (_) => client,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('真实传输路径发送 GitHub 请求头并关闭客户端', () async {
    final request = _Request(
      _Response(
        200,
        Stream.value(
          utf8.encode('{"tag_name":"v0.3.0","draft":false,"prerelease":false}'),
        ),
      ),
    );
    final client = _Client(Future.value(request));
    expect((await _check(client))!.version.toString(), '0.3.0');
    expect(client.requested, GithubUpdateChecker.latestReleaseApi);
    expect(client.connectionTimeout, const Duration(seconds: 10));
    expect(
      request.headers.values[HttpHeaders.acceptHeader],
      'application/vnd.github+json',
    );
    expect(
      request.headers.values[HttpHeaders.userAgentHeader],
      'no-white-writer',
    );
    expect(request.headers.values['X-GitHub-Api-Version'], '2022-11-28');
    expect(client.forcedClosed, isTrue);
  });

  for (final status in [403, 404, 500]) {
    test('真实传输非200响应 $status 反馈错误而非最新', () async {
      final client = _Client(
        Future.value(_Request(_Response(status, const Stream.empty()))),
      );
      await expectLater(
        _check(client),
        throwsA(
          isA<HttpException>().having(
            (error) => error.message,
            'message',
            contains('$status'),
          ),
        ),
      );
      expect(client.forcedClosed, isTrue);
    });
  }

  test('真实响应体超过1MiB会中止并释放连接', () async {
    final client = _Client(
      Future.value(
        _Request(
          _Response(200, Stream.value(List.filled(1024 * 1024 + 1, 32))),
        ),
      ),
    );
    await expectLater(_check(client), throwsFormatException);
    expect(client.forcedClosed, isTrue);
  });

  testWidgets('连接停滞受15秒整体超时约束', (tester) async {
    final pending = Completer<HttpClientRequest>();
    final client = _Client(pending.future);
    final checked = expectLater(
      _check(client),
      throwsA(isA<TimeoutException>()),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 16));
    await checked;
    expect(client.forcedClosed, isTrue);
    pending.completeError(const SocketException('closed'));
    await tester.pump();
  });

  testWidgets('响应体停滞同样受15秒整体超时约束', (tester) async {
    final body = StreamController<List<int>>();
    final client = _Client(Future.value(_Request(_Response(200, body.stream))));
    client.onClose = body.close;
    final checked = expectLater(
      _check(client),
      throwsA(isA<TimeoutException>()),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 16));
    await checked;
    await tester.pump();
    expect(client.forcedClosed, isTrue);
  });
}
