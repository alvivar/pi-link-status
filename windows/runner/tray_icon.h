#ifndef RUNNER_TRAY_ICON_H_
#define RUNNER_TRAY_ICON_H_

#include <windows.h>
#include <shellapi.h>
#include <strsafe.h>

#include <string>

constexpr UINT kTrayMessage = WM_APP + 42;
enum class TrayResult { kOk, kIconMissing, kShellRejected };

class TrayIcon {
 public:
  TrayIcon() = default;
  TrayIcon(const TrayIcon&) = delete;
  TrayIcon& operator=(const TrayIcon&) = delete;
  ~TrayIcon() { Destroy(); }

  TrayResult SetIcon(HWND window, const std::wstring& path) {
    HICON icon = static_cast<HICON>(::LoadImageW(
        nullptr, path.c_str(), IMAGE_ICON, GetSystemMetrics(SM_CXSMICON),
        GetSystemMetrics(SM_CYSMICON), LR_LOADFROMFILE));
    if (!icon) return TrayResult::kIconMissing;

    NOTIFYICONDATAW candidate = data_;
    candidate.cbSize = sizeof(candidate);
    candidate.hWnd = window;
    candidate.uID = 1;
    candidate.hIcon = icon;
    candidate.uCallbackMessage = kTrayMessage;
    candidate.uFlags |= NIF_MESSAGE | NIF_ICON;
    if (!Apply(candidate)) {
      // Keep the first loaded icon for Restore, but never replace a working
      // icon with one Explorer rejected.
      if (!data_.hIcon) {
        data_ = candidate;
      } else {
        ::DestroyIcon(icon);
      }
      return TrayResult::kShellRejected;
    }
    if (data_.hIcon) ::DestroyIcon(data_.hIcon);
    data_ = candidate;
    return TrayResult::kOk;
  }

  TrayResult SetTooltip(const std::wstring& text) {
    if (!data_.hIcon) return TrayResult::kIconMissing;
    NOTIFYICONDATAW candidate = data_;
    candidate.uFlags |= NIF_TIP;
    StringCchCopyW(candidate.szTip, _countof(candidate.szTip), text.c_str());
    if (!Apply(candidate)) return TrayResult::kShellRejected;
    data_ = candidate;
    return TrayResult::kOk;
  }

  bool Restore() { return !data_.hIcon || Apply(data_); }

  bool Destroy() {
    const bool removed =
        !needs_delete_ || ::Shell_NotifyIconW(NIM_DELETE, &data_);
    if (data_.hIcon) ::DestroyIcon(data_.hIcon);
    data_ = {};
    needs_delete_ = false;
    return removed;
  }

 private:
  bool Apply(NOTIFYICONDATAW& candidate) {
    // A failed restore doesn't tell us whether Explorer kept the icon.
    // Retry MODIFY before ADD on every update: adding a duplicate fails.
    const bool applied =
        (data_.hIcon && ::Shell_NotifyIconW(NIM_MODIFY, &candidate)) ||
        ::Shell_NotifyIconW(NIM_ADD, &candidate);
    if (applied) needs_delete_ = true;
    return applied;
  }

  NOTIFYICONDATAW data_ = {};
  bool needs_delete_ = false;
};

#endif  // RUNNER_TRAY_ICON_H_
