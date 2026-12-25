import 'package:flutter/services.dart';

/// The single channel to the Windows runner. The native popup sends the
/// action its label promised, even if the window changed while it was open.
class DesktopShell {
  static const _channel = MethodChannel('pi_link_status/desktop_shell');

  void listen({
    required VoidCallback onWindowClose,
    required VoidCallback onToggleWindow,
    required ValueChanged<bool> onSetVisible,
    required VoidCallback onToggleMute,
    required VoidCallback onQuit,
    required VoidCallback onRestoreFailed,
  }) {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'windowClose':
          onWindowClose();
        case 'toggleWindow':
          onToggleWindow();
        case 'show':
          onSetVisible(true);
        case 'hide':
          onSetVisible(false);
        case 'toggleMute':
          onToggleMute();
        case 'quit':
          onQuit();
        case 'restoreFailed':
          onRestoreFailed();
        default:
          throw MissingPluginException(call.method);
      }
    });
  }

  void stopListening() => _channel.setMethodCallHandler(null);

  Future<void> show() => _channel.invokeMethod('show');

  Future<void> hide() => _channel.invokeMethod('hide');

  Future<void> quit() => _channel.invokeMethod('quit');

  Future<void> setIcon(String path) => _channel.invokeMethod('setIcon', path);

  Future<void> setTooltip(String text) =>
      _channel.invokeMethod('setTooltip', text);

  Future<void> setMuted(bool muted) => _channel.invokeMethod('setMuted', muted);

  Future<void> destroyTray() => _channel.invokeMethod('destroyTray');
}
