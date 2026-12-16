import 'dart:async';
import 'dart:convert';
import 'package:chainvault/core/tron_connection.dart';
import 'package:chainvault/core/tron_request_coordinator.dart';
import 'package:chainvault/core/chain_service.dart';
import 'package:chainvault/core/models.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Same reads share an in-flight call and expire after a short cache TTL',
    () async {
      var now = DateTime.utc(2026);
      final queue = TronRequestCoordinator(
        spacing: Duration.zero,
        now: () => now,
      );
      final pending = Completer<http.Response>();
      var calls = 0;
      Future<http.Response> send() {
        calls++;
        return pending.future;
      }

      final a = queue.run(
        key: 'balance',
        send: send,
        cacheFor: const Duration(seconds: 2),
      );
      final b = queue.run(key: 'balance', send: send);
      pending.complete(http.Response('{"balance":1}', 200));
      await Future.wait([a, b]);
      await queue.run(key: 'balance', send: send);
      expect(calls, 1);
      now = now.add(const Duration(seconds: 3));
      await queue.run(key: 'balance', send: send);
      expect(calls, 2);
    },
  );
  test('Foreground reads run ahead of queued background monitoring', () async {
    final queue = TronRequestCoordinator(spacing: Duration.zero);
    final blocked = Completer<http.Response>();
    final started = <String>[];
    final first = queue.run(
      key: 'bg1',
      background: true,
      send: () {
        started.add('bg1');
        return blocked.future;
      },
    );
    final second = queue.run(
      key: 'bg2',
      background: true,
      send: () async {
        started.add('bg2');
        return http.Response('{}', 200);
      },
    );
    final foreground = queue.run(
      key: 'ui',
      send: () async {
        started.add('ui');
        return http.Response('{}', 200);
      },
    );
    await foreground;
    expect(started, ['bg1', 'ui']);
    blocked.complete(http.Response('{}', 200));
    await Future.wait([first, second]);
    expect(started, ['bg1', 'ui', 'bg2']);
  });
  test(
    '429 respects Retry-After and cools down all queries without blind retry',
    () async {
      final queue = TronRequestCoordinator(spacing: Duration.zero);
      var calls = 0;
      Future<http.Response> send() async {
        calls++;
        return http.Response('{}', 429, headers: {'retry-after': '120'});
      }

      await expectLater(
        queue.run(key: 'a', send: send),
        throwsA(isA<TronRateLimitError>()),
      );
      await expectLater(
        queue.run(key: 'b', send: send),
        throwsA(isA<TronRateLimitError>()),
      );
      expect(calls, 1);
    },
  );
  test(
    'HTTP 200 frequency errors are not mistaken for success or cached',
    () async {
      final queue = TronRequestCoordinator(spacing: Duration.zero);
      await expectLater(
        queue.run(
          key: 'a',
          send: () async => http.Response(
            '{"Error":"The key exceeds the frequency limit"}',
            200,
          ),
        ),
        throwsA(isA<TronRateLimitError>()),
      );
    },
  );
  test('Broadcasts remain separate, never coalesced or replayed', () async {
    final queue = TronRequestCoordinator(spacing: Duration.zero);
    var calls = 0;
    Future<http.Response> send() async {
      calls++;
      return http.Response('{}', 200);
    }

    await Future.wait([
      queue.run(key: 'broadcast', send: send, readOnly: false),
      queue.run(key: 'broadcast', send: send, readOnly: false),
    ]);
    expect(calls, 2);
  });
  test(
    'Node and history routes both carry configured authentication',
    () async {
      final requests = <http.Request>[];
      final service = ChainService(
        Chain.all.first,
        connection: const TronConnection(
          nodeUrl: 'https://node.example',
          historyUrl: 'https://history.example',
          apiKey: 'test-key',
        ),
        httpClient: MockClient((r) async {
          requests.add(r);
          return http.Response(
            jsonEncode(
              r.method == 'POST'
                  ? {'balance': 5}
                  : {'data': [], 'success': true},
            ),
            200,
          );
        }),
      );
      addTearDown(service.dispose);
      expect(await service.balance('address'), BigInt.from(5));
      service.historyTokenContracts = {};
      expect(await service.history('address'), isEmpty);
      expect(requests.map((r) => r.url.host), [
        'node.example',
        'history.example',
      ]);
      expect(
        requests.every((r) => r.headers['TRON-PRO-API-KEY'] == 'test-key'),
        true,
      );
    },
  );
  test(
    'Connection settings round-trip through secure storage and validate URLs',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final store = TronConnectionStore();
      final settings = TronConnection.validated(
        'https://node.example/',
        'https://history.example/',
        'test-key',
      );
      await store.save(settings);
      final reloaded = TronConnectionStore();
      await reloaded.load();
      expect(reloaded.current.apiKey, 'test-key');
      expect(reloaded.current.nodeUrl, 'https://node.example');
      expect(
        () => TronConnection.validated(
          'http://untrusted.example',
          'https://history.example',
          '',
        ),
        throwsFormatException,
      );
      expect(
        () => TronConnection.validated(
          'https://node.example?key=secret',
          'https://history.example',
          '',
        ),
        throwsFormatException,
      );
    },
  );
}
