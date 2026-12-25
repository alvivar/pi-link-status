import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'desktop_shell.dart';
import 'idle_alert.dart';
import 'poller.dart';
import 'status_window.dart';
import 'tray.dart';

void main() => runApp(const App());

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

/// The only owner: poller, alert machine, tray, historical time and
/// visibility. Everything else receives what it needs.
class _AppState extends State<App> {
  final _poller = Poller();
  final _alert = IdleAlert();
  final _shell = DesktopShell();
  late final _tray = Tray(_shell);

  /// Historical "all idle" time, mirrored from [IdleAlert] for the window.
  final _lastAllIdle = ValueNotifier<DateTime?>(null);

  /// Visibility the user asked for, updated the instant they click, so two
  /// fast clicks toggle twice instead of showing twice.
  bool _wanted = false;

  /// Visibility applied by the runner. Drives the panel's tick.
  bool _visible = false;

  /// Serializes every native call: window and tray share one queue, so a poll
  /// can never apply an older snapshot on top of a newer one. It never carries
  /// an error — [_run] handles each failure — so one broken native call can
  /// never skip the actions behind it, quit above all.
  Future<void> _queue = Future.value();

  /// No new work is accepted. Set synchronously by quit and by disposal.
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    _shell.listen(
      onWindowClose: () => _setVisible(false),
      onToggleWindow: () => _setVisible(!_wanted),
      onSetVisible: _setVisible,
      onToggleMute: _toggleMute,
      onQuit: _quit,
      onRestoreFailed: _tray.invalidate,
    );
    _poller.status.addListener(_onStatus);
    // Ordered startup: listeners and tray first, polling only once the tray
    // exists, so the very first sample has somewhere to land.
    _enqueue('starting the tray', () async {
      // The poller starts even if the tray failed: a broken icon must not
      // leave the window blind as well.
      try {
        await _syncTray();
      } finally {
        _poller.start();
      }
    });
  }

  @override
  void dispose() {
    _stop();
    _destroyTray();
    _lastAllIdle.dispose();
    super.dispose();
  }

  /// Stops every source of new work, synchronously and idempotently: after
  /// this no tray click, poll result or queued action touches the app.
  void _stop() {
    if (_stopped) return;
    _stopped = true;
    _shell.stopListening();
    _poller.status.removeListener(_onStatus);
    _poller.dispose();
  }

  /// Removes the icon once the queue drains, so quitting or an ordinary
  /// disposal does not leave a dead icon behind. [Tray.destroy] is itself
  /// idempotent, so quitting and then being disposed still removes it once.
  void _destroyTray() {
    _queue = _queue.then(
      (_) => _run('destroying the tray icon', _tray.destroy),
    );
  }

  /// Runs [action] after everything already queued, unless the app stopped.
  void _enqueue(String what, Future<void> Function() action) {
    _queue = _queue.then((_) => _stopped ? null : _run(what, action));
  }

  /// Runs [action] reporting a failure instead of propagating it: a native
  /// error must not poison the queue nor skip the cleanup behind it.
  Future<void> _run(String what, Future<void> Function() action) async {
    try {
      await action();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'pi_link_status',
          context: ErrorDescription('while $what'),
        ),
      );
    }
  }

  /// One poll result: feed the machine, mirror the history, repaint the tray,
  /// and open the window if the alert says so.
  void _onStatus() {
    final status = _poller.status.value;
    // The full snapshot, not just the fleet: membership lives in IdleAlert.
    final alert = _alert.observe(status, DateTime.now());
    _lastAllIdle.value = _alert.lastAllIdle;
    if (alert) _setVisible(true);
    _enqueue('syncing the tray', _syncTray);
  }

  void _setVisible(bool visible) {
    if (_stopped) return;
    _wanted = visible;
    _enqueue(
      visible ? 'showing the window' : 'hiding the window',
      _applyVisibility,
    );
  }

  /// Applies the visibility the user last asked for. Nothing to do when it is
  /// already applied — that is how an alert on an open window updates the data
  /// without showing or activating it again.
  Future<void> _applyVisibility() async {
    final target = _wanted;
    if (target == _visible) return;
    if (target) {
      await _shell.show();
    } else {
      await _shell.hide();
    }
    if (mounted && !_stopped) setState(() => _visible = target);
  }

  void _toggleMute() {
    if (_stopped || !mounted) return;
    setState(() => _alert.muted = !_alert.muted);
    // Muting neither hides the window nor replays suppressed alerts.
    _enqueue('syncing the tray', _syncTray);
  }

  Future<void> _syncTray() =>
      _tray.sync(_poller.status.value, muted: _alert.muted);

  /// Stops everything in order and lets the process end on its own.
  void _quit() {
    if (_stopped) return;
    _stop();
    // Appended directly, not through [_enqueue], which now refuses work. Each
    // step is independent: a tray that fails to disappear must not keep the
    // window — and with it the process — alive.
    _destroyTray();
    _queue = _queue.then((_) => _run('closing the window', _shell.quit));
  }

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'pi-link status',
    debugShowCheckedModeBanner: false,
    color: graphiteSurface,
    // The panel inherits the font family, letter spacing and leading used
    // to measure text widths and align baselines in the design.
    textStyle: const TextStyle(
      fontFamily: 'Segoe UI',
      letterSpacing: 0.25,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    builder: (context, _) => CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _setVisible(false),
      },
      child: Focus(
        autofocus: true,
        child: StatusView(
          status: _poller.status,
          lastAllIdle: _lastAllIdle,
          muted: _alert.muted,
          visible: _visible,
          onTap: () => _setVisible(false),
        ),
      ),
    ),
  );
}
