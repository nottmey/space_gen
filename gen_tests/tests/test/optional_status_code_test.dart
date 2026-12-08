// See gen_tests/optional_status_code.json, generated with
// --optional-status-code. A request that gets no HTTP response must not
// pass for a 400: it throws ApiException with a null code and the original
// error as innerException. Responses keep their real status code.
import 'dart:async';
import 'dart:io';

import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:optional_status_code/api.dart';
import 'package:test/test.dart';

DefaultApi apiFailingWith(Object error) => DefaultApi(
  ApiClient(
    client: MockClient((request) async {
      throw error;
    }),
  ),
);

DefaultApi apiRespondingWith(int statusCode, String body) => DefaultApi(
  ApiClient(
    client: MockClient((request) async {
      return Response(body, statusCode);
    }),
  ),
);

Future<ApiException<Object?>> thrownBy(Future<Object?> Function() call) async {
  try {
    await call();
  } on ApiException<Object?> catch (e) {
    return e;
  }
  throw StateError('expected an ApiException');
}

void main() {
  group('transport failures have no status code', () {
    final failures = <String, Object>{
      'SocketException': const SocketException('connection refused'),
      'TlsException': const TlsException('bad certificate'),
      'other IOException': const FileSystemException('disk gone'),
      'ClientException': ClientException('Failed to fetch'),
      'any other Exception': TimeoutException('too slow'),
    };

    for (final MapEntry(key: name, value: error) in failures.entries) {
      test('$name has a null code and keeps the original error', () async {
        final exception = await thrownBy(apiFailingWith(error).getItem);
        expect(exception.code, isNull);
        expect(exception.innerException, same(error));
        expect(exception.body, isNull);
      });
    }

    test('the message names the method and path', () async {
      final exception = await thrownBy(
        apiFailingWith(ClientException('Failed to fetch')).getItem,
      );
      expect(exception.message, 'HTTP connection failed: Method.get /item');
      expect(exception.toString(), startsWith('ApiException null: '));
    });
  });

  group('responses keep their status code', () {
    test('a JSON error preserves the typed body', () async {
      final exception = await thrownBy(
        apiRespondingWith(503, '{"reason":"down"}').getItem,
      );
      expect(exception.code, 503);
      expect(exception.message, '{"reason":"down"}');
      expect(exception.body, Problem(reason: 'down'));
    });

    for (final (status, body) in [
      (502, '<html>Bad Gateway</html>'),
      (503, '<html>Service Unavailable</html>'),
      (401, ''),
      (400, '{'),
      (400, 'null'),
      (400, '[]'),
      (400, '{}'),
    ]) {
      test(
        'HTTP $status preserves the status and unparseable body "$body"',
        () async {
          final exception = await thrownBy(
            apiRespondingWith(status, body).getItem,
          );
          expect(exception, isA<ApiException<Problem>>());
          expect(exception.code, status);
          expect(exception.message, body);
          expect(exception.body, isNull);
          expect(exception.innerException, isNull);
        },
      );
    }

    test('a success response parses', () async {
      final item = await apiRespondingWith(200, '{"name":"a"}').getItem();
      expect(item.name, 'a');
    });
  });
}
