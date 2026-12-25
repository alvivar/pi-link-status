#include "desktop_shell.h"

#include <flutter/standard_method_codec.h>

#include <iostream>
#include <string>

namespace {

using flutter::EncodableValue;

constexpr UINT kVisibility = 1;
constexpr UINT kMute = 2;
constexpr UINT kQuit = 3;

std::wstring Utf16(const std::string& text) {
  // UTF-8 never expands to more UTF-16 code units than its byte count.
  std::wstring output(text.size(), L'\0');
  const int size = static_cast<int>(text.size());
  const int length = MultiByteToWideChar(
      CP_UTF8, MB_ERR_INVALID_CHARS, text.data(), size, output.data(), size);
  output.resize(length);
  return output;
}

}  // namespace

void DesktopShell::Attach(HWND window, flutter::BinaryMessenger* messenger) {
  window_ = window;
  taskbar_created_ = RegisterWindowMessageW(L"TaskbarCreated");
  if (!taskbar_created_) {
    std::cerr << "Cannot register TaskbarCreated: " << GetLastError() << '\n';
  }
  channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "pi_link_status/desktop_shell",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleCall(call, result.get());
  });
}

void DesktopShell::Detach() {
  channel_->SetMethodCallHandler(nullptr);
  channel_.reset();
  tray_.Destroy();
}

void DesktopShell::HandleCall(const flutter::MethodCall<EncodableValue>& call,
                              flutter::MethodResult<EncodableValue>* result) {
  const auto& method = call.method_name();
  if (method == "setMuted") {
    muted_ = std::get<bool>(*call.arguments());
    result->Success();
  } else if (method == "destroyTray") {
    if (tray_.Destroy()) {
      result->Success();
    } else {
      result->Error("shell_rejected", "Explorer refused to remove the icon");
    }
  } else if (method == "setIcon" || method == "setTooltip") {
    const auto& text = std::get<std::string>(*call.arguments());
    const auto wide = Utf16(text);
    if (wide.empty()) {
      result->Error("invalid_text", "Expected non-empty UTF-8 for " + method);
      return;
    }
    const bool icon = method == "setIcon";
    const auto status =
        icon ? tray_.SetIcon(window_, wide) : tray_.SetTooltip(wide);
    switch (status) {
      case TrayResult::kOk:
        result->Success();
        break;
      case TrayResult::kIconMissing:
        result->Error("icon_load_failed",
                      icon ? "LoadImageW could not read " + text
                           : "No tray icon is loaded");
        break;
      case TrayResult::kShellRejected:
        result->Error("shell_rejected", "Explorer rejected " + method);
        break;
    }
  } else {
    result->NotImplemented();
  }
}

bool DesktopShell::HandleMessage(UINT message, WPARAM wparam, LPARAM lparam) {
  if (!channel_) return false;
  if (message == kTrayMessage) {
    if (quitting_) return true;
    if (lparam == WM_LBUTTONUP) {
      channel_->InvokeMethod("toggleWindow", nullptr);
    } else if (lparam == WM_RBUTTONUP && !menu_open_) {
      ShowMenu();
    }
    return true;
  }

  const bool resume = message == WM_POWERBROADCAST &&
                      (wparam == PBT_APMRESUMEAUTOMATIC ||
                       wparam == PBT_APMRESUMESUSPEND);
  if (resume || (taskbar_created_ && message == taskbar_created_)) {
    if (!tray_.Restore()) channel_->InvokeMethod("restoreFailed", nullptr);
  }
  return false;
}

void DesktopShell::ShowMenu() {
  // One snapshot per opening. An alert can show the window while the menu
  // is tracking: don't change its items or reinterpret Show as Hide.
  const bool visible = IsWindowVisible(window_);
  POINT cursor;
  HMENU menu = CreatePopupMenu();
  if (!menu || !GetCursorPos(&cursor) ||
      !AppendMenuW(menu, MF_STRING, kVisibility, visible ? L"Hide" : L"Show") ||
      !AppendMenuW(menu, muted_ ? MF_CHECKED : MF_UNCHECKED, kMute,
                   L"Mute alerts") ||
      !AppendMenuW(menu, MF_SEPARATOR, 0, nullptr) ||
      !AppendMenuW(menu, MF_STRING, kQuit, L"Quit")) {
    std::cerr << "Cannot build tray menu: " << GetLastError() << '\n';
    if (menu) DestroyMenu(menu);
    return;
  }

  // TrackPopupMenu runs a nested message loop. Keep the shell alive on the
  // window, ignore further popups, and dispatch Quit only after unwinding.
  menu_open_ = true;
  SetForegroundWindow(window_);
  const UINT command = TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON | TPM_BOTTOMALIGN,
      cursor.x, cursor.y, 0, window_, nullptr);
  menu_open_ = false;
  DestroyMenu(menu);
  PostMessageW(window_, WM_NULL, 0, 0);

  switch (command) {
    case kVisibility:
      channel_->InvokeMethod(visible ? "hide" : "show", nullptr);
      break;
    case kMute:
      channel_->InvokeMethod("toggleMute", nullptr);
      break;
    case kQuit:
      // A second popup can block SC_CLOSE while Dart removes the icon.
      quitting_ = true;
      channel_->InvokeMethod("quit", nullptr);
      break;
  }
}
