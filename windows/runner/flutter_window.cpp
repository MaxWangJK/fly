#include "flutter_window.h"

#include <optional>
#include <algorithm>
#include <flutter/method_result_functions.h>
#include <flutter_windows.h>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project, bool file_palette)
    : project_(project), file_palette_pending_(file_palette) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  file_transfer_ = CreateFileTransferChannel(flutter_controller_->engine()->messenger());
  license_storage_ = CreateLicenseStorageChannel(flutter_controller_->engine()->messenger());
  lifecycle_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(flutter_controller_->engine()->messenger(), "fly/window_lifecycle", &flutter::StandardMethodCodec::GetInstance());
  file_palette_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(flutter_controller_->engine()->messenger(), "fly/file_palette", &flutter::StandardMethodCodec::GetInstance());
  file_palette_->SetMethodCallHandler([this](const auto& call, auto result) {
    HWND hwnd = GetHandle();
    if (call.method_name() == "consumeOpen") {
      const bool pending = file_palette_pending_;
      file_palette_pending_ = false;
      result->Success(flutter::EncodableValue(pending));
    } else if (call.method_name() == "show") {
      if (!file_palette_active_) {
        GetWindowPlacement(hwnd, &previous_placement_);
        previous_topmost_ = (GetWindowLongPtr(hwnd, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
        file_palette_active_ = true;
        ShowWindow(hwnd, SW_RESTORE);
        POINT point; GetCursorPos(&point);
        MONITORINFO monitor{sizeof(MONITORINFO)};
        const HMONITOR target_monitor = MonitorFromPoint(point, MONITOR_DEFAULTTONEAREST);
        GetMonitorInfo(target_monitor, &monitor);
        const RECT area = monitor.rcWork;
        const int dpi = static_cast<int>(FlutterDesktopGetDpiForMonitor(target_monitor));
        const int margin = 30 * dpi / 96;
        const int width = std::min<int>(850 * dpi / 96, area.right - area.left);
        int height = std::min<int>(470 * dpi / 96, area.bottom - area.top);
        if (point.y - area.top - margin > 300 * dpi / 96) {
          height = std::min<int>(height, point.y - area.top - margin);
        }
        const int x = std::max<int>(area.left, std::min<int>(point.x - width / 2, area.right - width));
        const int y = std::max<int>(area.top, std::min<int>(point.y - height - margin, area.bottom - height));
        SetWindowPos(hwnd, HWND_TOPMOST, x, y, width, height, SWP_SHOWWINDOW);
      }
      SetForegroundWindow(hwnd);
      result->Success();
    } else if (call.method_name() == "restore") {
      if (file_palette_active_) {
        file_palette_active_ = false;
        SetWindowPos(hwnd, previous_topmost_ ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
        SetWindowPlacement(hwnd, &previous_placement_);
      }
      result->Success();
    } else {result->NotImplemented();}
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  file_palette_.reset();
  license_storage_.reset();
  lifecycle_.reset();
  file_transfer_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_COPYDATA && file_palette_) {
    const auto* data = reinterpret_cast<COPYDATASTRUCT*>(lparam);
    if (data && data->dwData == 0x464C5946 && data->cbData == 0) {
      file_palette_pending_ = true;
      file_palette_->InvokeMethod("open", nullptr);
      return TRUE;
    }
  }
  if (message == WM_CLOSE && file_palette_active_ && file_palette_) {
    file_palette_->InvokeMethod("close", nullptr);
    return 0;
  }
  if (message == WM_CLOSE && lifecycle_ && !close_approved_) {
    if (close_pending_) return 0;
    close_pending_ = true;
    auto finish = [this, hwnd](bool allowed) {
      close_pending_ = false;
      if (allowed) { close_approved_ = true; PostMessage(hwnd, WM_CLOSE, 0, 0); }
    };
    lifecycle_->InvokeMethod("prepareClose", nullptr,
      std::make_unique<flutter::MethodResultFunctions<flutter::EncodableValue>>(
        [finish](const flutter::EncodableValue* value) { const auto* allowed = value ? std::get_if<bool>(value) : nullptr; finish(allowed && *allowed); },
        [finish](const std::string&, const std::string&, const flutter::EncodableValue*) { finish(false); },
        [finish]() { finish(true); }));
    return 0;
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
