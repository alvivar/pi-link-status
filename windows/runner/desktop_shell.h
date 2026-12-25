#ifndef RUNNER_DESKTOP_SHELL_H_
#define RUNNER_DESKTOP_SHELL_H_

#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>

#include "tray_icon.h"

// Lives with the runner window. Only the channel depends on the engine.
class DesktopShell {
 public:
  static SIZE InitialSize();
  static void OnDpiChanged(HWND window, UINT dpi, const RECT& suggested);

  void Attach(HWND window, flutter::BinaryMessenger* messenger);
  void Detach();
  bool HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);

 private:
  void HandleCall(const flutter::MethodCall<flutter::EncodableValue>& call,
                  flutter::MethodResult<flutter::EncodableValue>* result);
  void ShowMenu();

  HWND window_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  TrayIcon tray_;
  UINT taskbar_created_ = 0;
  bool muted_ = false;
  bool menu_open_ = false;
  bool quitting_ = false;
  bool allow_close_ = false;
};

#endif  // RUNNER_DESKTOP_SHELL_H_
