#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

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
  std::wstring path = std::wstring(app_data) + L"\\Zettel\\config.json";
  free(app_data);
  std::ifstream file(path);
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

  flutter::DartProject project(L"data");

  // Settings > General > Graphics processor, saved by the app in
  // %APPDATA%\Zettel\config.json as "gpu": "auto" | "low" | "high".
  project.set_gpu_preference(ReadGpuPreference());

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Marksource", origin, size)) {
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
