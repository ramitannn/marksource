#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <algorithm>
#include <cstdlib>
#include <fstream>
#include <sstream>
#include <string>

#include "flutter_window.h"
#include "utils.h"

namespace {

// The GPU the app asked for in its config file. Anything missing or
// unreadable means no preference, so a broken file never stops startup.
flutter::GpuPreference ReadGpuPreference() {
  wchar_t* app_data = nullptr;
  size_t length = 0;
  if (_wdupenv_s(&app_data, &length, L"APPDATA") != 0 || app_data == nullptr) {
    return flutter::GpuPreference::NoPreference;
  }
  const std::wstring base(app_data);
  free(app_data);
  // %APPDATA%\Marksource since 1.4. Until the app has run once and copied
  // its config there, the old %APPDATA%\Zettel copy holds the setting.
  std::ifstream file(base + L"\\Marksource\\config.json");
  if (!file) file.open(base + L"\\Zettel\\config.json");
  if (!file) return flutter::GpuPreference::NoPreference;
  std::stringstream buffer;
  buffer << file.rdbuf();
  const std::string json = buffer.str();
  // "gpu": "<value>" (written by the app's own JSON encoder).
  const size_t key = json.find("\"gpu\"");
  if (key == std::string::npos) return flutter::GpuPreference::NoPreference;
  const size_t open = json.find('"', json.find(':', key) + 1);
  const size_t close =
      open == std::string::npos ? std::string::npos : json.find('"', open + 1);
  if (close == std::string::npos) return flutter::GpuPreference::NoPreference;
  const std::string value = json.substr(open + 1, close - open - 1);
  if (value == "low") return flutter::GpuPreference::LowPowerPreference;
  if (value == "high") return flutter::GpuPreference::HighPerformancePreference;
  return flutter::GpuPreference::NoPreference;
}

// Marks the app's window so a second launch can find it. The value tells
// the real slipboxes (1) from the demo (2), which may run beside them.
constexpr wchar_t kInstanceProp[] = L"Marksource.Instance";

// Brings the running copy's window to the front (restoring it if
// minimised). Used when a second copy starts, before it exits.
void FocusRunningCopy(int instance) {
  EnumWindows(
      [](HWND window, LPARAM wanted) -> BOOL {
        if (reinterpret_cast<LPARAM>(GetPropW(window, kInstanceProp)) !=
            wanted) {
          return TRUE;
        }
        if (IsIconic(window)) ShowWindow(window, SW_RESTORE);
        ShowWindow(window, SW_SHOW);
        SetForegroundWindow(window);
        return FALSE;
      },
      static_cast<LPARAM>(instance));
}

}  // namespace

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

  // One copy at a time: two would each save the slipbox and overwrite the
  // other's changes. A second launch brings the first forward and exits.
  // The demo has its own slipbox, so it may run beside the real one.
  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();
  const bool demo =
      std::find(command_line_arguments.begin(), command_line_arguments.end(),
                "--demo") != command_line_arguments.end();
  const int copy_kind = demo ? 2 : 1;
  // Held until the process ends; Windows releases it then.
  ::CreateMutexW(nullptr, TRUE,
                 demo ? L"Local\\Marksource.Demo" : L"Local\\Marksource");
  if (::GetLastError() == ERROR_ALREADY_EXISTS) {
    FocusRunningCopy(copy_kind);
    ::CoUninitialize();
    return EXIT_SUCCESS;
  }

  flutter::DartProject project(L"data");

  // Settings > General > Graphics processor, saved by the app in
  // %APPDATA%\Marksource\config.json as "gpu": "auto" | "low" | "high".
  project.set_gpu_preference(ReadGpuPreference());

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Marksource", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);
  ::SetPropW(window.GetHandle(), kInstanceProp,
             reinterpret_cast<HANDLE>(static_cast<INT_PTR>(copy_kind)));

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
