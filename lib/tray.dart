import 'dart:io';

import 'package:flutter/foundation.dart';

import 'desktop_shell.dart';
import 'link_status.dart';

/// Only cache values the shell accepted. A failed update is retried on the
/// next sample without disturbing the last working icon.
class Tray {
  final _shell = DesktopShell();
  final _executable = File(Platform.resolvedExecutable);

  String? _icon;
  String? _tooltip;
  bool? _muted;
  bool _destroyed = false;

  Future<void> init({
    required VoidCallback onToggleWindow,
    required ValueChanged<bool> onSetVisible,
    required VoidCallback onToggleMute,
    required VoidCallback onQuit,
  }) {
    _shell.listen(
      onToggleWindow: onToggleWindow,
      onSetVisible: onSetVisible,
      onToggleMute: onToggleMute,
      onQuit: onQuit,
      onRestoreFailed: () {
        _icon = null;
        _tooltip = null;
      },
    );
    return sync(const NoHub(), muted: false);
  }

  Future<void> sync(LinkStatus status, {required bool muted}) async {
    // Update the check mark first: a failed icon change aborts this sync.
    if (muted != _muted) {
      await _shell.setMuted(muted);
      _muted = muted;
    }
    final icon = switch (status.fleet) {
      FleetState.offline => 'offline.ico',
      FleetState.compacting => 'compacting.ico',
      // Unknown shares the busy icon; the tooltip and panel distinguish them.
      FleetState.busy || FleetState.unknown => 'busy.ico',
      FleetState.idle => 'idle.ico',
    };
    if (icon != _icon) {
      final path = _executable.parent.uri.resolve(
        'data/flutter_assets/assets/tray/$icon',
      );
      await _shell.setIcon(path.toFilePath());
      _icon = icon;
    }
    final tooltip = _tooltipFor(status);
    if (tooltip != _tooltip) {
      await _shell.setTooltip(tooltip);
      _tooltip = tooltip;
    }
  }

  void deactivate() => _shell.stopListening();

  /// Quit and disposal may both ask to remove the icon.
  Future<void> destroy() async {
    if (_destroyed) return;
    _destroyed = true;
    await _shell.destroyTray();
  }
}

/// One line, ≤ 127 characters (the Windows limit). Only the counts vary, and
/// no name from the payload is interpolated, so the length is bounded by
/// construction.
String _tooltipFor(LinkStatus status) {
  if (status is! Online) {
    return status is Unsupported
        ? 'pi-link · unexpected /status response'
        : 'pi-link · no hub';
  }
  var working = 0;
  var unknown = 0;
  for (final terminal in status.terminals) {
    switch (terminal.activity) {
      case Activity.compacting || Activity.working:
        working++;
      case Activity.idle:
        break;
      case Activity.unknown:
        unknown++;
    }
  }
  final summary = StringBuffer('pi-link · ${status.terminals.length} online');
  if (working > 0) summary.write(' · $working working');
  if (unknown > 0) summary.write(' · $unknown unknown');
  if (working == 0 && unknown == 0) summary.write(' · all idle');
  return summary.toString();
}
