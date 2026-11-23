// Local addition to tray_manager 0.5.3; see ../PATCHES.md.
#ifndef TRAY_MANAGER_WINDOWS_TRAY_ICON_H_
#define TRAY_MANAGER_WINDOWS_TRAY_ICON_H_

#include <windows.h>
#include <shellapi.h>
#include <strsafe.h>

#include <string>

namespace tray_manager {

constexpr UINT kTrayMessage = WM_USER + 1;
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

    NOTIFYICONDATA candidate = data_;
    candidate.cbSize = sizeof(candidate);
    candidate.hWnd = window;
    candidate.uID = 1;
    candidate.hIcon = icon;
    candidate.uCallbackMessage = kTrayMessage;
    candidate.uFlags |= NIF_MESSAGE | NIF_ICON;
    if (!Apply(candidate)) {
      // Keep the first loaded icon for Restore. If we already hold an icon,
      // keep that one instead of the rejected replacement.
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

  TrayResult SetToolTip(const std::wstring& text) {
    if (!data_.hIcon) return TrayResult::kIconMissing;
    NOTIFYICONDATA candidate = data_;
    candidate.uFlags |= NIF_TIP;
    StringCchCopy(candidate.szTip, _countof(candidate.szTip), text.c_str());
    if (!Apply(candidate)) return TrayResult::kShellRejected;
    data_ = candidate;
    return TrayResult::kOk;
  }

  void Restore() {
    if (!data_.hIcon) return;
    registered_ = ::Shell_NotifyIcon(NIM_MODIFY, &data_) ||
                  ::Shell_NotifyIcon(NIM_ADD, &data_);
  }

  bool Destroy() {
    const bool removed = !registered_ || ::Shell_NotifyIcon(NIM_DELETE, &data_);
    if (data_.hIcon) ::DestroyIcon(data_.hIcon);
    data_ = {};
    registered_ = false;
    return removed;
  }

  bool GetBounds(RECT* rect) const {
    if (!registered_) return false;
    NOTIFYICONIDENTIFIER id = {};
    id.cbSize = sizeof(id);
    id.hWnd = data_.hWnd;
    id.uID = data_.uID;
    return SUCCEEDED(::Shell_NotifyIconGetRect(&id, rect));
  }

 private:
  bool Apply(NOTIFYICONDATA& candidate) {
    if (!::Shell_NotifyIcon(registered_ ? NIM_MODIFY : NIM_ADD, &candidate)) {
      return false;
    }
    registered_ = true;
    return true;
  }

  NOTIFYICONDATA data_ = {};
  bool registered_ = false;
};

}  // namespace tray_manager

#endif  // TRAY_MANAGER_WINDOWS_TRAY_ICON_H_
