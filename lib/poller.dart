import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'link_status.dart';

final _endpoint = Uri.parse('http://127.0.0.1:9900/status');
const _deadline = Duration(seconds: 2);
const _interval = Duration(seconds: 2);

/// Polls `/status` serially, waiting [_interval] after each attempt finishes.
/// One [_deadline] covers connection, headers and the entire response body.
/// On expiry we close the client to abort the socket; a future timeout alone
/// would leave it open. Otherwise we reuse the client for keep-alive.
class Poller {
  ValueListenable<LinkStatus> get status => _status;
  final ValueNotifier<LinkStatus> _status = ValueNotifier(const NoHub());

  HttpClient? _client;
  // While fetching, this is the deadline; between attempts it starts the next poll.
  Timer? _timer;
  bool _started = false;
  bool _disposed = false;

  void start() {
    if (_started || _disposed) return;
    _started = true;
    _poll();
  }

  Future<void> _poll() async {
    final result = await _fetch();
    if (_disposed) return;
    // Closing a response delimited by EOF can finish its stream normally.
    // A deadline is still NoHub, even if those bytes looked like valid JSON.
    _status.value = _client == null ? const NoHub() : result;
    _timer = Timer(_interval, _poll);
  }

  Future<LinkStatus> _fetch() async {
    final client = _client ??= HttpClient();
    final deadline = _timer = Timer(_deadline, _closeClient);
    try {
      final request = await client.getUrl(_endpoint);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        return const Unsupported();
      }
      final body = await utf8.decoder.bind(response).join();
      final receivedAt = DateTime.now();
      return Online.fromJson(jsonDecode(body), receivedAt: receivedAt);
    } on FormatException {
      return const Unsupported();
    } on IOException {
      return const NoHub();
    } finally {
      deadline.cancel();
    }
  }

  void _closeClient() {
    final client = _client;
    _client = null; // Mark the cutoff before close can complete the body stream.
    client?.close(force: true);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    _closeClient();
    _status.dispose();
  }
}
