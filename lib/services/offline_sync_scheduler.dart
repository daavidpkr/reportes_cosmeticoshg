import 'dart:async';
import 'dart:math';

import 'server_connectivity_service.dart';

/// Foreground-safe retry coordinator. It deliberately does not claim
/// WorkManager guarantees: the callback runs while Flutter is alive and is
/// stopped when the process is suspended or terminated.
class OfflineSyncScheduler {
  OfflineSyncScheduler({
    required this.connectivity,
    required this.sync,
    Random? random,
  }) : _random = random ?? Random();

  final ServerConnectivityService connectivity;
  final Future<void> Function() sync;
  final Random _random;
  Timer? _timer;
  bool _running = false;
  int _attempt = 0;

  void start() {
    _schedule(const Duration(seconds: 1));
  }

  void triggerNow() {
    _timer?.cancel();
    _schedule(Duration.zero);
  }

  void stop() => _timer?.cancel();

  void dispose() {
    stop();
    connectivity.dispose();
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, _run);
  }

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    try {
      final status = await connectivity.check();
      if (status.canSync) {
        await sync();
        _attempt = 0;
      } else {
        _attempt++;
      }
    } catch (_) {
      _attempt++;
    } finally {
      _running = false;
      final seconds = min(300, 2 << min(_attempt, 7));
      final jitter = _random.nextInt(max(1, seconds ~/ 4 + 1));
      _schedule(Duration(seconds: seconds + jitter));
    }
  }
}
