#ifndef RUNNER_THEMED_TRAY_H_
#define RUNNER_THEMED_TRAY_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <optional>
#include <string>
#include <vector>

// The notification-area icon and its right-click menu, drawn in the app's
// theme. Windows draws ordinary tray menus itself (system light or dark), so
// every item here is owner-drawn: the theme's background, text, muted and
// accent colours and its interface font. Keyboard use, submenus and closing
// on an outside click stay Windows' own.
//
// Driven from Dart over the "marksource/tray" channel (lib/ui/shell/tray.dart):
//   show {tooltip, size, rgba}   add the icon (rgba: size*size*4 bytes)
//   setIcon {size, rgba}         replace the icon (theme change)
//   setMenu {items}              items: [{id, label, shortcut, enabled,
//                                checked, radio, separator, children}]
//   setTheme {background, text, muted, hover, accent, border, font}
//   hide                         remove the icon
// and calls back: clicked, doubleClicked, menu(id).
class ThemedTray {
 public:
  explicit ThemedTray(flutter::BinaryMessenger* messenger);
  ~ThemedTray();

  ThemedTray(const ThemedTray&) = delete;
  ThemedTray& operator=(const ThemedTray&) = delete;

 private:
  struct Item {
    int id = 0;
    std::wstring label;
    std::wstring shortcut;
    bool enabled = true;
    bool checked = false;
    bool radio = false;
    bool separator = false;
    std::vector<std::unique_ptr<Item>> children;
  };

  struct Theme {
    COLORREF background = RGB(37, 38, 42);
    COLORREF text = RGB(230, 230, 232);
    COLORREF muted = RGB(150, 150, 156);
    COLORREF hover = RGB(55, 56, 62);
    COLORREF accent = RGB(224, 100, 90);
    COLORREF border = RGB(60, 61, 66);
    std::wstring font;  // empty: the system menu font
  };

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  bool EnsureWindow();
  void AddIcon();
  void SetIcon(int size, const std::vector<uint8_t>& rgba);
  void SetItems(std::vector<std::unique_ptr<Item>> items);
  void ApplyTheme();
  void BuildMenu();
  HMENU BuildMenuFrom(const std::vector<std::unique_ptr<Item>>& items);
  void ShowMenu(int x, int y);
  void Invoke(const std::string& method,
              std::unique_ptr<flutter::EncodableValue> args = nullptr);

  void Measure(MEASUREITEMSTRUCT* mis);
  void Draw(const DRAWITEMSTRUCT* dis);
  int Scale(int px) const;

  static LRESULT CALLBACK WndProc(HWND hwnd, UINT message, WPARAM wparam,
                                  LPARAM lparam);
  LRESULT HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  HWND hwnd_ = nullptr;
  UINT taskbar_created_ = 0;
  bool icon_added_ = false;
  HICON icon_ = nullptr;
  std::wstring tooltip_;

  std::vector<std::unique_ptr<Item>> items_;
  // A menu sent while one is open waits until it closes.
  std::optional<std::vector<std::unique_ptr<Item>>> pending_items_;
  bool tracking_ = false;
  HMENU menu_ = nullptr;

  Theme theme_;
  HFONT font_ = nullptr;
  HBRUSH background_brush_ = nullptr;

  // A click waits for the double-click time, so a double-click does not
  // also count as a click.
  bool click_pending_ = false;
  DWORD last_double_click_ = 0;
};

#endif  // RUNNER_THEMED_TRAY_H_
