#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>

#include <memory>

#include "win32_window.h"
#include "file_transfer.h"
#include "license_storage.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project, bool file_palette = false);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> file_transfer_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> lifecycle_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> license_storage_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> file_palette_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> window_frame_;
  bool integrated_frame_ = false;
  bool file_palette_pending_ = false;
  bool file_palette_active_ = false;
  bool previous_topmost_ = false;
  WINDOWPLACEMENT previous_placement_{sizeof(WINDOWPLACEMENT)};
  bool close_pending_ = false;
  bool close_approved_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
