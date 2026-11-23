# Windows changes to tray_manager 0.5.3

This directory is based on the [published 0.5.3 archive](https://pub.dev/api/archives/tray_manager-0.5.3.tar.gz),
SHA-256 `1a659b08baa6e9b91ef8ce16eda37740de398be1c4cf322b8a1ddfef25c68c5a`.
The [MIT license](LICENSE) is unchanged. Compared with that release, the tracked copy:

- omits `example/`;
- changes `windows/tray_manager_plugin.cpp` and adds `windows/tray_icon.h`;
- changes `analysis_options.yaml` to exclude build and native directories from Dart analysis, and adds this note.

Neither the package nor this copy includes a root `pubspec.lock`. The plugin's Dart API is unchanged.

## What changes on Windows

- **Initialization and replacement.** The notification data and bounds identifier start zero-initialized (`= {}`); the published plugin could read an uninitialized icon handle or tooltip. A failed load or rejected replacement leaves the previous handle intact. If the first icon loads but registration fails, its handle is kept for a later restore.
- **Errors reach Dart.** `setIcon` reports `icon_load_failed` if the image cannot be loaded; `setToolTip` reports the same error if there is no loaded icon. Both report `shell_rejected` if Explorer refuses the update. `destroy` also reports `shell_rejected` if Explorer refuses deletion, for example if it already lost the registration; the app logs the error and continues quitting.
- **Explorer restart and resume.** Published 0.5.3 already handles `TaskbarCreated` and resume: it tries to re-add the icon and marks it registered even if Explorer rejects `NIM_ADD`. On either event the fork's `Restore()` tries `NIM_MODIFY` and, if that fails, `NIM_ADD`. Explorer can keep an icon through sleep: adding the same window/ID again is rejected, while modifying it succeeds. `getBounds` returns `null` when the shell cannot supply a rectangle, rather than serializing an uninitialized `RECT`.

There is no retry timer. In one Release run with the timer still present, the immediate attempt restored the icon 29 ms after `TaskbarCreated`, before any retry. A second real Explorer restart with the timer removed also restored it. Resume was checked with a simulated message, not a physical suspend. Startup before the taskbar exists has not been tested; the app has no autostart.

A failed `Restore()` does not notify Dart. An unchanged poll therefore does not repair the missing icon: the next change in tray colour or tooltip triggers another registration attempt, as does the next restore event.

## Replacing the fork

Removing the override and resolving hosted 0.5.3 requires no Dart changes: a Windows debug build was checked that way. It is not behaviorally equivalent. [`Tray.sync`](../../lib/tray.dart) caches an icon or tooltip only after the plugin call succeeds. Hosted 0.5.3 reports success even when Explorer rejects the call, so the app can cache an update that never appeared.

[Since 0.7.0](https://pub.dev/packages/tray_manager/versions/0.9.0/changelog), the plugin uses `nativeapi`; 0.9.0 requires Flutter 3.50 and Dart 3.14. In the [0.9.0 source](https://pub.dev/api/archives/tray_manager-0.9.0.tar.gz), the legacy bridge (`lib/src/tray_manager.dart`) ignores the result of `setVisible(true)`. In [cnativeapi 0.6.1](https://pub.dev/api/archives/cnativeapi-0.6.1.tar.gz), `RestoreAfterTaskbarRestart()` in `cxx_impl/src/platform/windows/tray_icon_windows.cpp` issues a single `NIM_ADD` without checking its result.

Before switching, verify on Windows that failed loads and shell requests reach the app, a rejected replacement preserves the old icon, and colour, tooltip and Quit still work after an Explorer restart and after resume with the registration either retained or lost.
