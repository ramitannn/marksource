# The interface

How the app looks and is arranged, and the settings that change it. The look is minimal and macOS-like by user decision (December 2026): one-line rows, plain text where it works, soft corners, a sidebar a shade darker than the page, and grouped cards in Settings.

## Layout

- List pages (Inbox, Reference, Literature, Permanent, Folders, Search) show the list, then the open note beside it.
- Full pages (Capture, Graph, Drafts) keep the wide middle; an open note sits in a resizable pane to their right.
- Drag the seams to resize the sidebar and list; double-click a seam to reset. The sidebar folds to icons when dragged narrow, or with Ctrl+.
- Narrow panes adapt instead of squeezing: toolbars stay one line (icons only below 520px, scrolling sideways if needed), page-header buttons move under the title below 340px, list rows put date and actions under the text below 300px, the source PDF row puts its buttons on their own line below 460px, and the note pane uses smaller margins and title below 620px.

How it is built: pane sizes live in `AppState` and change by dragging `ResizeHandle` seams, overlaid in a `Stack` so they take no layout space. The note pane keeps a 380px minimum; dragging the sidebar below 130px folds it.

## The sidebar

Open, from the top: the slipbox switcher, a search field (opens Search, with its shortcut on the right), the sections in two groups (work in hand: Capture, Inbox, Drafts; then the library: Reference, Literature, Permanent, Folders, AI slipbox, Graph), each with an accent icon, and the inbox count as an accent number. Then Favourites (only when there are some) and Recent as plain titles, and a footer with the save state and the Settings gear. Folded, only the icons show.

## Themes and fonts

Fourteen colour themes, app-wide. Light: Paper (the default), Daylight, Parchment, Mist. Dark: Ink, Grey, Midnight, Slate, Ember, Fjord, Forest, Plum, Contrast (high contrast), Terminal (black and phosphor green, monospace). Theme and accent apply at once, without losing open notes or typed text.

Paper (`AppTheme.paperLight`, id `paper`, also the fallback for an unknown id) is macOS-like since 18 December 2026: neutral greys, a sidebar a step darker than the page in place of translucency, white reading pane and cards, a system-style blue. Earlier it was a warm off-white. Ink is one dark tone with an amber accent.

Notes read in a serif; the interface is sans. The default interface font is Segoe UI Variable, with Segoe UI as a fallback (`Fonts.systemInterface`; Apple's SF may not be bundled).

How it is built:
- `ui/theme/theme.dart` holds the `AppTheme` presets, `Palette`, `Radii` (6, 8, 12), `TextSize`, `Fonts` and `TextStyles`. Style with these tokens, never literals; component defaults live in `buildTheme`.
- `Palette` and `TextStyles` are getters on the active theme. Never put them in a `const` expression, a default parameter, or a cached static: the analyser catches the first two, not the last. Anything that caches drawn colours keys on `Palette.version` (graph labels, the Markdown style sheet).
- `AppState` keeps plain values only (`themeId`, `accent`, `interfaceFont`/`textFont`/`codeFont`, `dateFormat`, `zoom`, `showRibbon`, all app-wide). `MarksourceApp._applyTheme` applies them to `Palette`, `Fonts` and `Dates` (read by `shortDate`/`longDate` in `ui/theme/format.dart`), bumps `Palette.version` and marks every element for rebuild, so const widgets pick up the new look.
- Monospace is `TextStyles.mono`, never a literal font name.
- A theme may carry `fonts` (Terminal: Consolas). `pickTheme` in `settings_page.dart` sets them on picking the theme and resets them on leaving if unchanged meanwhile, so the font menus always show the real fonts.
- Errors and warnings use `Palette.danger` and `Palette.warning`. The washes (`hover`, `selected`) flip between white and black by brightness. Text on an accent fill uses `Palette.onAccent`.
- No ink ripple on click (`NoSplash.splashFactory`), as in desktop apps; hover and pressed shading stay. Dropdown menus use a global `menuTheme` (raised, no surface tint, which had turned them yellow) and open 6px below their button.

## Zoom

Settings > Display > Zoom (80-150%), or Ctrl+= / Ctrl+- / Ctrl+0. Built as `_Zoom` in `main.dart`, inside `MaterialApp.builder` so dialogs and menus scale too: it lays the app out at window size divided by zoom and scales it up with a `FittedBox`. It never lays out below the 900x600 minimum, so a small window gets less zoom. The vertical toolbar (`Ribbon`) sits outside the shell's `LayoutBuilder`, so pane offsets are unchanged.

## Settings

Opens as a window over the app (the sidebar gear, the toolbar gear, or Ctrl+,), with the app dimmed behind. Esc or a click outside closes it. On the left: a settings search and the categories. On the right: each group as an inset card, its label above it. Changes apply and save at once.

- **General**: the screen to open on launch; Guide and Tour (below); Graphics processor (Automatic, Power saving, Performance; applies after a restart); Language (English only, read-only); Account (Sign in disabled until sync is decided); Version.
- **Display**, in three groups:
  - Theme: the theme tiles, and an accent colour (any swatch, the wheel, or the theme's own).
  - Fonts: interface, text and code fonts from families that ship with Windows, each listed in its own font; reading size as a slider (80-160%, applied while dragging; it scales note text, not the interface); box around formulas.
  - Interface: zoom (applied on release, since zooming mid-drag would move the slider under the pointer); Animations; Show vertical toolbar; Date format (27 Nov 2026, Nov 27, 2026, 27/11/2026, 11/27/2026, 2026-11-27); text width; line numbers; Reset layout.
- **Keywords**: the open slipbox's keywords with their note counts, a search box (`#` optional, accents ignored; a single match unfolds), a Search button and a colour button each, unfolding to their notes. Clicking a note closes Settings and opens it.
- **Slipbox**: this slipbox (path, note counts, Change folder, Open folder), Slipboxes (count, New slipbox), Command line, Markdown copy (Open), Back up.
- **AI slipbox**: see [ai-slipbox.md](ai-slipbox.md).
- **Hotkeys**: below.
- **About**, kept minimal (user decision, 18 December 2026): the mark, name and version, a one-line tagline and the pipeline as faint text, then Version details (copy for a bug report), Your data, and Open-source licences.

How it is built:
- `AppState.settingsOpen`; `Section.settings` is never a page. A true second OS window would need Flutter multi-window, still experimental.
- Rows are `_Item` (title, description, control, optional `group`, `wide` to put the control under the text); one `_Card` per group. Dark themes draw the card's dividers in `Palette.border`, since their hairline nearly matches the card. In a small window the category list narrows and wide controls scroll sideways. Each category opens scrolled to the top.
- Dropdowns are `_ChoiceMenu` (keys `<id>` and `<id>-<value>`). Font lists are `Fonts.*Choices`. The keyword panel is `_KeywordsPanel`.
- Graphics processor is `AppState.gpuPreference`, saved as `gpu` in config.json and read by `windows/runner/main.cpp` into `DartProject.set_gpu_preference` at start. There is no "hardware acceleration off", because Flutter always renders on the GPU and falls back to software itself.
- Animations off sets `MediaQuery.disableAnimations` over the whole app (in `MarksourceApp`'s builder) and `themeAnimationDuration` to zero, so the sidebar slide, graph easing and the fades that use `motion()` are instant. Flutter's own dialog and tooltip fades follow only the Windows setting, since `AnimationController` reads the platform flag, not `MediaQuery`.
- Show vertical toolbar holds actions only (Quick capture, Add reference, Guide, Settings). Navigation stays in the sidebar, and the sidebar's Settings row hides while the toolbar shows, so nothing appears twice.
- Translations need the strings extracted and a localisation package, not approved yet.
- Licences open in `showLicences` (`ui/settings/licences_dialog.dart`): a window like Settings, packages with search on the left, each licence as written in the code font. It replaced Flutter's `showLicensePage`, which ignored the theme and re-flowed hard-wrapped licence text.

## Guide and tour

The Guide (F1, or Settings > General) explains the method and the app, topic by topic. The tour ("Show me around") walks through the app itself.

How it is built:
- Guide: `GuideDialog` in `ui/settings/guide.dart`. "Show me around" first, then topics grouped as The method and Using the app (`GuideTopic.group`, short titles so none truncate). Each topic has an icon badge, its group, a progress bar, and a "Go there" button that opens that section (`GuideTopic.go`). `{action}` in the text draws as a key with your current shortcut. The footer says "Next: <topic>"; the arrow keys step. The last topic, Claude commands, shows a card per command from `skillHelp`.
- Tour: `startTour` in `ui/settings/tour.dart`, 15 stops in method order (`tourSteps`). Each names the widget keys to ring (the first on screen wins, for example `quick-capture-bar` or `ribbon-capture`) and the section to show first. The app is dimmed except a ringed cut-out, with a card beside it (right, else left, below, above, kept on screen; centred when the target is off screen) holding the step, Back, Next or Done, and an x. Arrows and Enter step; Esc ends. It takes focus and swallows every key and click, so app shortcuts cannot fire underneath. It refuses to start with unsaved text, and closes Settings. Targets are found by walking the element tree for the key and mapping the rect through the zoom. No package, because the tour packages build on the deprecated Material copy.

## Keyboard shortcuts

Every changeable shortcut can be rebound in Settings > Hotkeys: click a key and press the new one. Plain keys need Ctrl or Alt (F1-F12 excepted), Ctrl+A/C/V/X/Y/Z are refused, and a key already in use is moved after a warning. Each action can be undone, and Reset all restores the defaults. Esc, `/`, Tab and the arrows are fixed.

How it is built:
- Every changeable shortcut is a `HotkeyAction` in `ui/shell/hotkeys.dart`. App-wide: quick capture, add reference, search, graph, settings, sidebar, edit, inbox (no default), guide (F1), zoom. Writing: save, save capture, Live/Source, bold, italic. The fixed ones are `fixedHotkeys`.
- Nothing binds a key directly. `CallbackShortcuts` take `Hotkeys.bindings({...})` or `for (final k in Hotkeys.of(action)) k: ...`, and hints use `Hotkeys.label`/`Hotkeys.hint` (the guide's placeholders too), so a changed key shows everywhere.
- Your keys are `AppState.hotkeys` (app-wide; action name to `Hotkeys.encode`, '' for none), applied by `MarksourceApp` like the theme. Recording is `_RecordHotkeyDialog`.
- App-wide bindings live in `ui/shell/app_shortcuts.dart`, installed through `MaterialApp.builder` above the navigator. Registered on the shell, they died whenever a text field handed focus back to the route scope, which sits above the shell. They are skipped while a dialog or the discard prompt is open.

## The title bar

On Windows the app draws its own title bar, like VSCodium's: drag to move, double-click to maximise. The centred title reads "note - slipbox - Marksource", with a dot while there is unsaved text, and is cut short with an ellipsis before it reaches the buttons. Toggles for the sidebar, the list pane (hides the list beside an open note) and Graph; app-drawn minimise, maximise (with Windows 11 snap layouts) and close, which asks first if there is unsaved text.

How it is built:
- `window_manager` 0.7.2 (approved), built on `nativeapi`, `nativeapi_flutter` and `cnativeapi` 0.6.3, all pinned to versions at least two weeks old. nativeapi is a C++ library compiled during the build through native-assets hooks (Visual Studio toolchain); there is no plugin code in the Windows runner.
- `main.dart` hides the native bar (`TitleBarStyle.hidden`) on Windows only and sets `AppState.customTitleBar`; the shell shows `TitleBar` only then, so tests and other platforms keep the plain layout.
- The gap before the buttons is worked out from them: add a toggle to the `toggles` list and the gap follows.
- If the window library fails, or on other platforms, the native bar stays, forced dark in the sidebar grey (caption colour needs Windows 11).
- Native calls throw in widget tests, so `TitleBar` guards them. Tests cover the title, unsaved dot, toggles and guarded close, not dragging or snap layouts.

## The tray icon

On Windows: click for Quick capture, double-click to bring the window up, right-click for the menu: Quick capture, Process inbox (with the count), Recent notes and Favourites (up to 10 each), Slipbox (only with more than one), Open, Launch at startup, and Quit (asks first if there is unsaved text).

How it is built:
- `ui/shell/tray.dart`. The menu tree is `TrayMenuModel.items`, pure and tested, with fixed ids (commands 1-5, recent 100+, favourites 200+, slipboxes 300+; `noteFor`, `slipboxFor`). `VaultRoot` keeps it current on every state change and rebuilds it only when `TrayMenuModel.key` changes.
- Icon and menu are drawn in the app's theme by the Windows runner (`windows/runner/themed_tray.cpp`, `ThemedTray`, created in `FlutterWindow::OnCreate`), driven over the `marksource/tray` method channel (show, setIcon, setMenu, setTheme, hide; calls back clicked, doubleClicked, menu(id)).
- The menu is a real Win32 popup with every item owner-drawn (theme background, text, muted shortcut, accent tick and hover band, the interface font, its own submenu chevron with the system arrow clipped away), so keyboard use, submenus and outside-click dismissal stay native.
- A click waits the double-click time, so a double-click does not also open Quick capture. A menu sent while one is open is applied when it closes. The icon is re-added when Explorer restarts (`TaskbarCreated`).
- The icon is the app's mark in the current theme's colours (`themedIconRgba`, raw RGBA turned into an HICON), resent when `Palette.version` changes; the `.ico` stays `brandIconPng`.
- Launch at startup is `HKCU\...\Run` via nativeapi's `LaunchAtLogin` (the only use of nativeapi left in the tray), repointed at the running exe if the folder moved.
- The real menu cannot be opened in a test: hover and keyboard focus need the foreground permission a real right-click grants. The tray is off in tests (`VaultRoot.tray`).

## One copy at a time

A second launch brings the running window forward and exits, found through a named mutex and a window property (`windows/runner/main.cpp`). The demo counts separately, so it can run beside the real slipboxes.
