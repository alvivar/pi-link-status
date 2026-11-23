# Why the status panel opens in the centre

The original goal was to show the all-idle alert beside the tray icon without taking focus
away from the user's terminal. Two findings changed that decision.

**Focus.** In `window_manager` 0.5.2, `show()` forwards its `inactive` argument, but the
Windows handler ignores it: `Show()` calls `ShowWindowAsync` with `SW_SHOW` and requests
the foreground with `SetForegroundWindow`. In the original experiment the panel took focus
on some openings but not on others. Calling `blur()` afterwards did not restore the
previous window: the plugin selects the next visible window in Z-order, which in one run
was an unrelated window. Changing opacity avoided activation only in a test that had
already shown and activated the window. Opacity does not show a window that starts hidden.

**Position.** With the taskbar set to auto-hide, the experiment measured a tray icon
rectangle extending 94 physical pixels below the monitor. Positioning a panel relative to
that rectangle alone cannot keep it on screen. Neither `tray_manager` nor `window_manager`
provides a Windows API to query the tray monitor's work area directly. `window_manager`
uses its transitive `screen_retriever` dependency internally for centring.

**Decision for v1.** Keep the panel hidden until needed. For both manual opening and an
alert, [the app](../lib/main.dart) centres the panel and calls `show()`; to dismiss it,
it calls `hide()`. While visible it stays on top and has no taskbar entry. Opening may
take focus. This avoids tray positioning code, a native bridge and new dependencies.

The original experiments used Flutter 3.47.2, `window_manager` 0.5.2 and `tray_manager`
0.5.3 on Windows 11 with one monitor at 200% scale. To read the full report and its
measurements: `git show b4bdac8:docs/desktop-feasibility.md`.
