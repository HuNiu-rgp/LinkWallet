import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class TronRateLimitError extends StateError {
  TronRateLimitError(Duration delay)
    : super('查询服务正在限流，约 ${delay.inSeconds + 1} 秒后可重试。可在设置中配置 API Key 或更换查询服务。');
}

/// A shared read queue: foreground priority, single-flight and short-lived cache.
/// No automatic replay of transaction creation or broadcasts.
class TronRequestCoordinator {
  final Duration spacing;
  final DateTime Function() now;
  final Duration timeout;
  final _foreground = <_Request>[];
  final _background = <_Request>[];
  final _pending = <String, Future<http.Response>>{};
  final _cache = <String, (DateTime, http.Response)>{};
  int _active = 0, _activeBackground = 0, _limits = 0;
  DateTime? _lastStart, _cooldown;
  Timer? _timer;
  TronRequestCoordinator({
    this.spacing = const Duration(seconds: 1),
    DateTime Function()? now,
    this.timeout = const Duration(seconds: 20),
  }) : now = now ?? DateTime.now;

  Future<http.Response> run({
    required String key,
    required Future<http.Response> Function() send,
    bool background = false,
    bool readOnly = true,
    Duration cacheFor = Duration.zero,
  }) {
    if (readOnly) {
      final cached = _cache[key];
      if (cached != null && cached.$1.isAfter(now())) {
        return Future.value(cached.$2);
      }
      final pending = _pending[key];
      if (pending != null) {
        if (!background) {
          final index = _background.indexWhere((r) => r.key == key);
          if (index >= 0) {
            final request = _background.removeAt(index)..background = false;
            _foreground.add(request);
          }
        }
        return pending;
      }
    }
    final remaining = _cooldown?.difference(now()) ?? Duration.zero;
    if (remaining > Duration.zero) {
      return Future.error(TronRateLimitError(remaining));
    }
    final job = _Request(key, send, background, readOnly, cacheFor);
    if (readOnly) _pending[key] = job.done.future;
    (background ? _background : _foreground).add(job);
    _pump();
    return job.done.future;
  }

  void _pump() {
    if (_active >= 2 ||
        (_foreground.isEmpty &&
            (_background.isEmpty || _activeBackground != 0))) {
      return;
    }
    _timer?.cancel();
    final cooldown = _cooldown?.difference(now()) ?? Duration.zero;
    if (cooldown > Duration.zero) {
      for (final job in [..._foreground, ..._background]) {
        if (job.readOnly) _pending.remove(job.key);
        job.done.completeError(TronRateLimitError(cooldown));
      }
      _foreground.clear();
      _background.clear();
      return;
    }
    final wait = _lastStart == null
        ? Duration.zero
        : spacing - now().difference(_lastStart!);
    if (wait > Duration.zero) {
      _timer = Timer(wait, _pump);
      return;
    }
    final job = _foreground.isNotEmpty
        ? _foreground.removeAt(0)
        : _background.removeAt(0);
    _active++;
    if (job.background) _activeBackground++;
    _lastStart = now();
    unawaited(_perform(job));
    _pump();
  }

  Future<void> _perform(_Request job) async {
    try {
      final response = await job.send().timeout(timeout);
      dynamic body;
      try {
        body = jsonDecode(response.body);
      } catch (_) {
        /* Non-JSON errors remain HTTP errors. */
      }
      final error = body is Map
          ? '${body['Error'] ?? body['error'] ?? ''}'.toLowerCase()
          : '';
      final limited =
          response.statusCode == 429 ||
          (body is Map && body['statusCode'] == 429) ||
          error.contains('frequency limit') ||
          error.contains('rate limit') ||
          error.contains('too many requests');
      if (limited) {
        _limits++;
        Duration delay = Duration(
          seconds: 15 * (1 << (_limits - 1).clamp(0, 3)),
        );
        final header = response.headers['retry-after'];
        if (header != null) {
          final seconds = int.tryParse(header);
          try {
            final retry = seconds == null
                ? HttpDate.parse(header).difference(now())
                : Duration(seconds: seconds);
            if (retry > delay) delay = retry;
          } catch (_) {
            /* Keep the shared backoff if the header is invalid. */
          }
        }
        if (error.contains('daily') || error.contains('daily credit')) {
          final utc = now().toUtc();
          delay = DateTime.utc(
            utc.year,
            utc.month,
            utc.day + 1,
          ).difference(utc);
        }
        final until = now().add(delay);
        if (_cooldown == null || until.isAfter(_cooldown!)) _cooldown = until;
        throw TronRateLimitError(delay);
      }
      if (response.statusCode == 200 &&
          !(body is Map &&
              (body['Error'] != null ||
                  body['success'] == false ||
                  body['error'] != null))) {
        _limits = 0;
        if (job.readOnly && job.cacheFor > Duration.zero) {
          _cache.removeWhere((_, cached) => !cached.$1.isAfter(now()));
          if (_cache.length >= 256) _cache.remove(_cache.keys.first);
          _cache[job.key] = (now().add(job.cacheFor), response);
        }
      }
      job.done.complete(response);
    } catch (error, stack) {
      job.done.completeError(error, stack);
    } finally {
      if (job.readOnly) _pending.remove(job.key);
      _active--;
      if (job.background) _activeBackground--;
      _pump();
    }
  }
}

class _Request {
  final String key;
  final Future<http.Response> Function() send;
  bool background;
  final bool readOnly;
  final Duration cacheFor;
  final done = Completer<http.Response>();
  _Request(this.key, this.send, this.background, this.readOnly, this.cacheFor);
}
