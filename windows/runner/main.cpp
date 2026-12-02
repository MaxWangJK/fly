#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <algorithm>

#include "flutter_window.h"
#include "utils.h"

namespace {
BOOL CALLBACK OpenExistingFiles(HWND window, LPARAM result_ptr) {
  wchar_t klass[128]{};
  GetClassNameW(window, klass, 128);
  if (wcscmp(klass, L"FLUTTER_RUNNER_WIN32_WINDOW") != 0) return TRUE;
  DWORD id = 0; GetWindowThreadProcessId(window, &id);
  HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, id);
  if (!process) return TRUE;
  wchar_t current[32768]{}, candidate[32768]{};
  DWORD length = 32768;
  GetModuleFileNameW(nullptr, current, 32768);
  const BOOL found = QueryFullProcessImageNameW(process, 0, candidate, &length);
  CloseHandle(process);
  if (!found || _wcsicmp(current, candidate) != 0) return TRUE;
  AllowSetForegroundWindow(id);
  COPYDATASTRUCT message{0x464C5946, 0, nullptr};
  DWORD_PTR handled = 0;
  if (SendMessageTimeoutW(window, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&message),
      SMTO_ABORTIFHUNG, 1000, &handled) && handled) {
    *reinterpret_cast<bool*>(result_ptr) = true;
    return FALSE;
  }
  return TRUE;
}
}

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();
  const bool file_palette = std::find(command_line_arguments.begin(),
      command_line_arguments.end(), "--fly-files") != command_line_arguments.end();
  if (file_palette) {
    bool opened = false;
    EnumWindows(OpenExistingFiles, reinterpret_cast<LPARAM>(&opened));
    if (opened) {::CoUninitialize(); return EXIT_SUCCESS;}
  }

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project, file_palette);
  Win32Window::Point origin(0, 0);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Fly", origin, size, true)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
