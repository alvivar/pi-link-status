# Why the status panel opens in the centre

The panel is a fixed 420×320 logical pixels. Both a manual opening and an all-idle alert
centre it in the work area of the monitor under the pointer, falling back to the primary
monitor if the pointer position is unavailable. An alert does not move an open panel.

**Position.** The original idea was to open beside the tray icon. With an auto-hidden
taskbar, the reported icon rectangle extended 94 physical pixels below the monitor in
one experiment. Centring in the work area avoids relying on where Explorer puts the
icon or whether the taskbar is visible. The [Windows runner](../windows/runner/desktop_shell.cpp)
uses signed screen coordinates and scales only the panel size for the monitor's DPI.

**Focus.** The panel opens on top and requests the foreground so Esc can dismiss it.
Windows decides whether to grant that request. We do not try to return focus by sending
the panel to the back: the next window in Z-order need not be the user's terminal.

**Lifetime.** The runner creates a hidden, frameless tool window, excluded from the
taskbar and Alt+Tab. [The app](../lib/main.dart) treats a click, Esc and a normal close
request as hide actions. Only *Quit* in the tray menu lets the window close and the
process exit.

For the original experiments on Windows 11, see
`git show b4bdac8:docs/desktop-feasibility.md`.
