#include "themed_tray.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <windowsx.h>

#include <algorithm>
#include <functional>

namespace {

constexpr wchar_t kWindowClass[] = L"MARKSOURCE_TRAY_WINDOW";
constexpr UINT kTrayMessage = WM_APP + 7;
constexpr UINT kIconId = 1;
constexpr UINT_PTR kClickTimer = 1;

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

std::wstring Wide(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  int n = MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                              static_cast<int>(utf8.size()), nullptr, 0);
  std::wstring out(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                      out.data(), n);
  return out;
}

const EncodableValue* Field(const EncodableMap& map, const char* key) {
  auto it = map.find(EncodableValue(std::string(key)));
  return it == map.end() ? nullptr : &it->second;
}

std::string String(const EncodableMap& map, const char* key) {
  const EncodableValue* v = Field(map, key);
  if (v == nullptr) return std::string();
  if (auto s = std::get_if<std::string>(v)) return *s;
  return std::string();
}

int64_t Int(const EncodableMap& map, const char* key, int64_t fallback = 0) {
  const EncodableValue* v = Field(map, key);
  if (v == nullptr) return fallback;
  if (auto i = std::get_if<int32_t>(v)) return *i;
  if (auto l = std::get_if<int64_t>(v)) return *l;
  return fallback;
}

bool Bool(const EncodableMap& map, const char* key, bool fallback = false) {
  const EncodableValue* v = Field(map, key);
  if (v == nullptr) return fallback;
  if (auto b = std::get_if<bool>(v)) return *b;
  return fallback;
}

// 0xAARRGGBB from Dart as a GDI colour (alpha dropped).
COLORREF Colour(int64_t argb) {
  return RGB((argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF);
}

void FillRectColour(HDC dc, const RECT& r, COLORREF colour) {
  HBRUSH brush = CreateSolidBrush(colour);
  FillRect(dc, &r, brush);
  DeleteObject(brush);
}

}  // namespace

ThemedTray::ThemedTray(flutter::BinaryMessenger* messenger) {
  channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "marksource/tray",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleMethodCall(call, std::move(result));
  });
  taskbar_created_ = RegisterWindowMessageW(L"TaskbarCreated");
}

ThemedTray::~ThemedTray() {
  channel_->SetMethodCallHandler(nullptr);
  if (icon_added_) {
    NOTIFYICONDATAW nid{};
    nid.cbSize = sizeof(nid);
    nid.hWnd = hwnd_;
    nid.uID = kIconId;
    Shell_NotifyIconW(NIM_DELETE, &nid);
  }
  if (menu_) DestroyMenu(menu_);
  if (icon_) DestroyIcon(icon_);
  if (font_) DeleteObject(font_);
  if (background_brush_) DeleteObject(background_brush_);
  if (hwnd_) DestroyWindow(hwnd_);
}

void ThemedTray::HandleMethodCall(
    const flutter::MethodCall<EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
  const auto* args = std::get_if<EncodableMap>(call.arguments());
  const std::string& method = call.method_name();

  if (method == "hide") {
    if (icon_added_) {
      NOTIFYICONDATAW nid{};
      nid.cbSize = sizeof(nid);
      nid.hWnd = hwnd_;
      nid.uID = kIconId;
      Shell_NotifyIconW(NIM_DELETE, &nid);
      icon_added_ = false;
    }
    result->Success();
    return;
  }
  if (args == nullptr) {
    result->Error("bad-arguments", "Expected a map");
    return;
  }
  if (method == "show" || method == "setIcon") {
    if (!EnsureWindow()) {
      result->Error("no-window", "Could not create the tray window");
      return;
    }
    const EncodableValue* rgba = Field(*args, "rgba");
    const auto* bytes =
        rgba ? std::get_if<std::vector<uint8_t>>(rgba) : nullptr;
    int size = static_cast<int>(Int(*args, "size"));
    if (bytes && size > 0 &&
        bytes->size() >= static_cast<size_t>(size) * size * 4) {
      SetIcon(size, *bytes);
    }
    if (method == "show") {
      tooltip_ = Wide(String(*args, "tooltip"));
      AddIcon();
    } else if (icon_added_) {
      NOTIFYICONDATAW nid{};
      nid.cbSize = sizeof(nid);
      nid.hWnd = hwnd_;
      nid.uID = kIconId;
      nid.uFlags = NIF_ICON;
      nid.hIcon = icon_;
      Shell_NotifyIconW(NIM_MODIFY, &nid);
    }
    result->Success();
    return;
  }
  if (method == "setMenu") {
    std::vector<std::unique_ptr<Item>> items;
    // Recursive parse of the item list.
    std::function<void(const EncodableList&,
                       std::vector<std::unique_ptr<Item>>&)>
        parse = [&](const EncodableList& list,
                    std::vector<std::unique_ptr<Item>>& out) {
          for (const auto& value : list) {
            const auto* m = std::get_if<EncodableMap>(&value);
            if (m == nullptr) continue;
            auto item = std::make_unique<Item>();
            item->id = static_cast<int>(Int(*m, "id"));
            item->label = Wide(String(*m, "label"));
            item->shortcut = Wide(String(*m, "shortcut"));
            item->enabled = Bool(*m, "enabled", true);
            item->checked = Bool(*m, "checked");
            item->radio = Bool(*m, "radio");
            item->separator = Bool(*m, "separator");
            if (const auto* c = Field(*m, "children")) {
              if (const auto* kids = std::get_if<EncodableList>(c)) {
                parse(*kids, item->children);
              }
            }
            out.push_back(std::move(item));
          }
        };
    if (const auto* list = Field(*args, "items")) {
      if (const auto* l = std::get_if<EncodableList>(list)) parse(*l, items);
    }
    SetItems(std::move(items));
    result->Success();
    return;
  }
  if (method == "setTheme") {
    theme_.background = Colour(Int(*args, "background", 0xFF25262A));
    theme_.text = Colour(Int(*args, "text", 0xFFE6E6E8));
    theme_.muted = Colour(Int(*args, "muted", 0xFF96969C));
    theme_.hover = Colour(Int(*args, "hover", 0xFF37383E));
    theme_.accent = Colour(Int(*args, "accent", 0xFFE0645A));
    theme_.border = Colour(Int(*args, "border", 0xFF3C3D42));
    theme_.font = Wide(String(*args, "font"));
    ApplyTheme();
    result->Success();
    return;
  }
  result->NotImplemented();
}

bool ThemedTray::EnsureWindow() {
  if (hwnd_) return true;
  HINSTANCE instance = GetModuleHandle(nullptr);
  WNDCLASSEXW wc{};
  wc.cbSize = sizeof(wc);
  wc.lpfnWndProc = ThemedTray::WndProc;
  wc.hInstance = instance;
  wc.lpszClassName = kWindowClass;
  RegisterClassExW(&wc);  // fails harmlessly if already registered
  // A hidden top-level window (not message-only: a tray menu needs a window
  // that can come to the foreground, or it will not close on outside
  // clicks).
  hwnd_ = CreateWindowExW(WS_EX_TOOLWINDOW, kWindowClass, L"Marksource tray",
                          WS_POPUP, 0, 0, 0, 0, nullptr, nullptr, instance,
                          this);
  return hwnd_ != nullptr;
}

void ThemedTray::AddIcon() {
  if (!hwnd_ || !icon_) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = hwnd_;
  nid.uID = kIconId;
  nid.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  nid.uCallbackMessage = kTrayMessage;
  nid.hIcon = icon_;
  wcsncpy_s(nid.szTip, tooltip_.c_str(), _TRUNCATE);
  if (icon_added_) Shell_NotifyIconW(NIM_DELETE, &nid);
  icon_added_ = Shell_NotifyIconW(NIM_ADD, &nid) != FALSE;
  if (icon_added_) {
    // Version 4: NIN_SELECT for a click or Enter, WM_CONTEXTMENU for a
    // right-click or the menu key, with the anchor point in wparam.
    nid.uVersion = NOTIFYICON_VERSION_4;
    Shell_NotifyIconW(NIM_SETVERSION, &nid);
  }
}

void ThemedTray::SetIcon(int size, const std::vector<uint8_t>& rgba) {
  BITMAPV5HEADER bi{};
  bi.bV5Size = sizeof(bi);
  bi.bV5Width = size;
  bi.bV5Height = -size;  // top-down rows, as Dart sends them
  bi.bV5Planes = 1;
  bi.bV5BitCount = 32;
  bi.bV5Compression = BI_BITFIELDS;
  bi.bV5RedMask = 0x00FF0000;
  bi.bV5GreenMask = 0x0000FF00;
  bi.bV5BlueMask = 0x000000FF;
  bi.bV5AlphaMask = 0xFF000000;
  void* bits = nullptr;
  HDC screen = GetDC(nullptr);
  HBITMAP colour = CreateDIBSection(screen, reinterpret_cast<BITMAPINFO*>(&bi),
                                    DIB_RGB_COLORS, &bits, nullptr, 0);
  ReleaseDC(nullptr, screen);
  if (!colour || !bits) return;
  auto* out = static_cast<uint8_t*>(bits);
  const size_t n = static_cast<size_t>(size) * size;
  for (size_t i = 0; i < n; i++) {  // RGBA -> BGRA, straight alpha
    out[i * 4 + 0] = rgba[i * 4 + 2];
    out[i * 4 + 1] = rgba[i * 4 + 1];
    out[i * 4 + 2] = rgba[i * 4 + 0];
    out[i * 4 + 3] = rgba[i * 4 + 3];
  }
  HBITMAP mask = CreateBitmap(size, size, 1, 1, nullptr);
  ICONINFO ii{};
  ii.fIcon = TRUE;
  ii.hbmMask = mask;
  ii.hbmColor = colour;
  HICON icon = CreateIconIndirect(&ii);
  DeleteObject(mask);
  DeleteObject(colour);
  if (!icon) return;
  if (icon_) DestroyIcon(icon_);
  icon_ = icon;
}

void ThemedTray::SetItems(std::vector<std::unique_ptr<Item>> items) {
  if (tracking_) {
    pending_items_ = std::move(items);
    return;
  }
  items_ = std::move(items);
  BuildMenu();
}

void ThemedTray::ApplyTheme() {
  if (font_) DeleteObject(font_);
  font_ = nullptr;
  if (background_brush_) DeleteObject(background_brush_);
  background_brush_ = CreateSolidBrush(theme_.background);
  UINT dpi = hwnd_ ? GetDpiForWindow(hwnd_) : GetDpiForSystem();
  NONCLIENTMETRICSW ncm{};
  ncm.cbSize = sizeof(ncm);
  if (SystemParametersInfoForDpi(SPI_GETNONCLIENTMETRICS, sizeof(ncm), &ncm, 0,
                                 dpi)) {
    LOGFONTW lf = ncm.lfMenuFont;
    if (!theme_.font.empty()) {
      wcsncpy_s(lf.lfFaceName, theme_.font.c_str(), _TRUNCATE);
    }
    font_ = CreateFontIndirectW(&lf);
  }
  if (!tracking_) BuildMenu();
}

void ThemedTray::BuildMenu() {
  if (menu_) DestroyMenu(menu_);
  menu_ = items_.empty() ? nullptr : BuildMenuFrom(items_);
}

HMENU ThemedTray::BuildMenuFrom(
    const std::vector<std::unique_ptr<Item>>& items) {
  HMENU menu = CreatePopupMenu();
  for (const auto& item : items) {
    // Owner-drawn: the item pointer travels as the item's data.
    auto data = reinterpret_cast<LPCWSTR>(item.get());
    if (item->separator) {
      AppendMenuW(menu, MF_OWNERDRAW | MF_DISABLED, 0, data);
    } else if (!item->children.empty()) {
      AppendMenuW(menu, MF_OWNERDRAW | MF_POPUP,
                  reinterpret_cast<UINT_PTR>(BuildMenuFrom(item->children)),
                  data);
    } else {
      AppendMenuW(menu, MF_OWNERDRAW | (item->enabled ? 0 : MF_GRAYED),
                  static_cast<UINT_PTR>(item->id), data);
    }
  }
  MENUINFO mi{};
  mi.cbSize = sizeof(mi);
  mi.fMask = MIM_BACKGROUND | MIM_APPLYTOSUBMENUS;
  mi.hbrBack = background_brush_;
  SetMenuInfo(menu, &mi);
  return menu;
}

void ThemedTray::ShowMenu(int x, int y) {
  if (!menu_ || tracking_) return;
  tracking_ = true;
  // The menu closes on an outside click only when its window is in front.
  SetForegroundWindow(hwnd_);
  UINT align = GetSystemMetrics(SM_MENUDROPALIGNMENT) ? TPM_RIGHTALIGN
                                                      : TPM_LEFTALIGN;
  UINT id = static_cast<UINT>(TrackPopupMenuEx(
      menu_, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_BOTTOMALIGN | align, x, y,
      hwnd_, nullptr));
  PostMessage(hwnd_, WM_NULL, 0, 0);
  tracking_ = false;
  if (pending_items_) {
    items_ = std::move(*pending_items_);
    pending_items_.reset();
    BuildMenu();
  }
  if (id != 0) {
    Invoke("menu", std::make_unique<EncodableValue>(static_cast<int32_t>(id)));
  }
}

void ThemedTray::Invoke(const std::string& method,
                        std::unique_ptr<EncodableValue> args) {
  channel_->InvokeMethod(method, std::move(args));
}

int ThemedTray::Scale(int px) const {
  UINT dpi = hwnd_ ? GetDpiForWindow(hwnd_) : GetDpiForSystem();
  return MulDiv(px, static_cast<int>(dpi), 96);
}

// Layout, in 96-dpi pixels: | 10 pad | 22 check | label | 36 gap | shortcut
// | 22 arrow | 8 pad |; rows 30 high, separators 9.
void ThemedTray::Measure(MEASUREITEMSTRUCT* mis) {
  const auto* item = reinterpret_cast<const Item*>(mis->itemData);
  if (item == nullptr) return;
  if (item->separator) {
    mis->itemWidth = Scale(40);
    mis->itemHeight = Scale(9);
    return;
  }
  HDC dc = GetDC(hwnd_);
  HGDIOBJ old = font_ ? SelectObject(dc, font_) : nullptr;
  SIZE label{}, shortcut{};
  GetTextExtentPoint32W(dc, item->label.c_str(),
                        static_cast<int>(item->label.size()), &label);
  if (!item->shortcut.empty()) {
    GetTextExtentPoint32W(dc, item->shortcut.c_str(),
                          static_cast<int>(item->shortcut.size()), &shortcut);
  }
  if (old) SelectObject(dc, old);
  ReleaseDC(hwnd_, dc);
  int width = Scale(10 + 22) + label.cx + Scale(22 + 8);
  if (!item->shortcut.empty()) width += Scale(36) + shortcut.cx;
  // Windows adds the width of its own check-mark column to owner-drawn
  // items; take it back so the padding stays as designed.
  width -= GetSystemMetrics(SM_CXMENUCHECK) - 1;
  mis->itemWidth = std::max(width, Scale(160));
  mis->itemHeight = Scale(30);
}

void ThemedTray::Draw(const DRAWITEMSTRUCT* dis) {
  const auto* item = reinterpret_cast<const Item*>(dis->itemData);
  if (item == nullptr) return;
  HDC dc = dis->hDC;
  RECT r = dis->rcItem;
  FillRectColour(dc, r, theme_.background);

  if (item->separator) {
    RECT line{r.left + Scale(8), (r.top + r.bottom) / 2, r.right - Scale(8),
              (r.top + r.bottom) / 2 + 1};
    FillRectColour(dc, line, theme_.border);
    return;
  }

  const bool disabled = (dis->itemState & (ODS_GRAYED | ODS_DISABLED)) != 0;
  const bool selected = (dis->itemState & ODS_SELECTED) != 0;
  if (selected && !disabled) {
    // A rounded hover band, inset like the app's own menus.
    HBRUSH brush = CreateSolidBrush(theme_.hover);
    HGDIOBJ old_brush = SelectObject(dc, brush);
    HGDIOBJ old_pen = SelectObject(dc, GetStockObject(NULL_PEN));
    RoundRect(dc, r.left + Scale(4), r.top + Scale(2), r.right - Scale(4) + 1,
              r.bottom - Scale(2) + 1, Scale(6), Scale(6));
    SelectObject(dc, old_pen);
    SelectObject(dc, old_brush);
    DeleteObject(brush);
  }

  const int mid = (r.top + r.bottom) / 2;
  const int check_left = r.left + Scale(10);
  if (item->checked) {
    if (item->radio) {
      // A filled dot for the open slipbox.
      HBRUSH brush = CreateSolidBrush(theme_.accent);
      HGDIOBJ old_brush = SelectObject(dc, brush);
      HGDIOBJ old_pen = SelectObject(dc, GetStockObject(NULL_PEN));
      int d = Scale(7);
      int cx = check_left + Scale(7);
      Ellipse(dc, cx - d / 2, mid - d / 2, cx + d / 2 + 1, mid + d / 2 + 1);
      SelectObject(dc, old_pen);
      SelectObject(dc, old_brush);
      DeleteObject(brush);
    } else {
      // A tick, drawn so it does not depend on the font having one.
      HPEN pen = CreatePen(PS_SOLID, std::max(2, Scale(2)), theme_.accent);
      HGDIOBJ old_pen = SelectObject(dc, pen);
      POINT tick[3] = {{check_left + Scale(2), mid},
                       {check_left + Scale(6), mid + Scale(4)},
                       {check_left + Scale(13), mid - Scale(4)}};
      Polyline(dc, tick, 3);
      SelectObject(dc, old_pen);
      DeletePen(pen);
    }
  }

  HGDIOBJ old_font = font_ ? SelectObject(dc, font_) : nullptr;
  SetBkMode(dc, TRANSPARENT);
  RECT text = r;
  text.left = r.left + Scale(10 + 22);
  text.right = r.right - Scale(22 + 8);
  if (!item->shortcut.empty()) {
    SetTextColor(dc, theme_.muted);
    DrawTextW(dc, item->shortcut.c_str(), -1, &text,
              DT_SINGLELINE | DT_VCENTER | DT_RIGHT | DT_NOPREFIX);
    SIZE s{};
    GetTextExtentPoint32W(dc, item->shortcut.c_str(),
                          static_cast<int>(item->shortcut.size()), &s);
    text.right -= s.cx + Scale(16);
  }
  SetTextColor(dc, disabled ? theme_.muted : theme_.text);
  // DT_NOPREFIX: "&" in a note title shows as itself.
  DrawTextW(dc, item->label.c_str(), -1, &text,
            DT_SINGLELINE | DT_VCENTER | DT_LEFT | DT_NOPREFIX |
                DT_END_ELLIPSIS);
  if (old_font) SelectObject(dc, old_font);

  if (!item->children.empty()) {
    // Our own chevron; the clip below stops Windows drawing its arrow,
    // which would ignore the theme.
    HPEN pen = CreatePen(PS_SOLID, std::max(1, Scale(1)),
                         disabled ? theme_.muted : theme_.text);
    HGDIOBJ old_pen = SelectObject(dc, pen);
    int x = r.right - Scale(8 + 11);
    POINT chevron[3] = {{x, mid - Scale(4)},
                        {x + Scale(4), mid},
                        {x, mid + Scale(4) + 1}};
    Polyline(dc, chevron, 3);
    SelectObject(dc, old_pen);
    DeletePen(pen);
    ExcludeClipRect(dc, r.right - Scale(22 + 8), r.top, r.right, r.bottom);
  }
}

LRESULT CALLBACK ThemedTray::WndProc(HWND hwnd, UINT message, WPARAM wparam,
                                     LPARAM lparam) {
  if (message == WM_NCCREATE) {
    auto* create = reinterpret_cast<CREATESTRUCTW*>(lparam);
    SetWindowLongPtr(hwnd, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(create->lpCreateParams));
  }
  auto* self =
      reinterpret_cast<ThemedTray*>(GetWindowLongPtr(hwnd, GWLP_USERDATA));
  if (self && self->hwnd_ == hwnd) {
    return self->HandleMessage(message, wparam, lparam);
  }
  return DefWindowProc(hwnd, message, wparam, lparam);
}

LRESULT ThemedTray::HandleMessage(UINT message, WPARAM wparam, LPARAM lparam) {
  if (message == taskbar_created_ && taskbar_created_ != 0) {
    // Explorer restarted: the icon is gone from the new taskbar.
    icon_added_ = false;
    AddIcon();
    return 0;
  }
  switch (message) {
    case kTrayMessage:
      switch (LOWORD(lparam)) {
        case NIN_SELECT:
          // A click from just after a double-click is its second half.
          if (GetTickCount() - last_double_click_ < GetDoubleClickTime()) {
            return 0;
          }
          click_pending_ = true;
          SetTimer(hwnd_, kClickTimer, GetDoubleClickTime(), nullptr);
          return 0;
        case NIN_KEYSELECT:
          Invoke("clicked");
          return 0;
        case WM_LBUTTONDBLCLK:
          KillTimer(hwnd_, kClickTimer);
          click_pending_ = false;
          last_double_click_ = GetTickCount();
          Invoke("doubleClicked");
          return 0;
        case WM_CONTEXTMENU:
          ShowMenu(GET_X_LPARAM(wparam), GET_Y_LPARAM(wparam));
          return 0;
      }
      return 0;
    case WM_TIMER:
      if (wparam == kClickTimer) {
        KillTimer(hwnd_, kClickTimer);
        if (click_pending_) {
          click_pending_ = false;
          Invoke("clicked");
        }
      }
      return 0;
    case WM_MEASUREITEM:
      Measure(reinterpret_cast<MEASUREITEMSTRUCT*>(lparam));
      return TRUE;
    case WM_DRAWITEM:
      Draw(reinterpret_cast<const DRAWITEMSTRUCT*>(lparam));
      return TRUE;
  }
  return DefWindowProc(hwnd_, message, wparam, lparam);
}
