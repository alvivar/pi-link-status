import 'dart:io';

import 'desktop_shell.dart';
import 'link_status.dart';

/// Only cache values the shell accepted. A failed update is retried on the
/// next sample without disturbing the last working icon.
class Tray {
  Tray(this._shell);

  final DesktopShell _shell;
  final _executable = File(Platform.resolvedExecutable);

  String? _icon;
  String? _tooltip;
  bool? _muted;
  bool _destroyed = false;

  /// After a failed restore, reapply the icon and tooltip on the next poll.
  void invalidate() {
    _icon = null;
    _tooltip = null;
  }

  Future<void> sync(LinkStatus status, {required bool muted}) async {
    // Update the check mark first: a failed icon change aborts this sync.
    if (muted != _muted) {
      await _shell.setMuted(muted);
      _muted = muted;
    }
    final icon = switch (status.fleet) {
      FleetState.offline => 'offline.ico',
      FleetState.compacting || FleetState.aborted => 'compacting.ico',
      // Unknown shares the busy icon; the tooltip and panel distinguish them.
      FleetState.busy || FleetState.unknown => 'busy.ico',
      FleetState.error => 'error.ico',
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
  var errors = 0;
  var aborted = 0;
  var unknown = 0;
  for (final terminal in status.terminals) {
    switch (terminal.activity) {
      case Activity.compacting || Activity.working:
        working++;
      case Activity.error:
        errors++;
      case Activity.aborted:
        aborted++;
      case Activity.idle:
        break;
      case Activity.unknown:
        unknown++;
    }
  }
  final parts = [
    if (working > 0) '$working working',
    if (errors > 0) '$errors error',
    if (aborted > 0) '$aborted aborted',
    if (unknown > 0) '$unknown unknown',
  ];
  final summary = parts.isEmpty ? 'all idle' : parts.join(' · ');
  return 'pi-link · ${status.terminals.length} online · $summary';
}
