# Browser-Style Tabbed Titlebar & Sidebar Edge Handle Implementation Plan

**Goal:** Replace the top titlebar with a browser-style tab bar (pinned unclosable Home logo+title tab + per-book closable tabs) and replace the editor top-left sidebar toggle with a vertically centered narrow vertical-bar handle along the sidebar's right edge, moving the collapsed save-status/word-count pill to the bottom-right corner of the editor canvas.

**Architecture:** Introduce `WorkspaceTabsController` (`lib/state/workspace_tabs_controller.dart`) to manage open book tabs and active selection, and `WorkspaceShell` (`lib/ui/workspace_shell.dart`) as the persistent root shell inside `NoWhiteWriterApp` that hosts one shared `WindowTitleBar` + `WindowTabStrip` (`lib/ui/window_tab_strip.dart`) above an offstage-preserved `ShelfPage` and active `EditorPage`. Reuse the existing single `EditorController` with flush-on-tab-switch and existing IME/draft/export/save guards. Replace `EditorPage`'s top-left navigation buttons with `SidebarEdgeHandle` (`lib/ui/sidebar_edge_handle.dart`) tracking `left: paneWidth * value` and move `_compactStatus` to a bottom-right corner overlay when collapsed.

**Tech Stack:** Flutter 3.47.7 / Dart 3.13.5, `fluent_ui`, `window_manager`, `flutter_test`.

---

### Task 1: `WorkspaceTabsController` (State + Unit Tests)
**Files:**
- Create: `lib/state/workspace_tabs_controller.dart`
- Create: `test/workspace_tabs_controller_test.dart`

- Write failing unit tests for: initial state (home active, no book tabs), `openOrActivate` (appends & activates, deduplicates existing book & updates title), `activateHome`, `activateBook`, `closeBook` (inactive tab keeps active unchanged; active middle tab activates right neighbor; active last tab activates left neighbor; active sole tab falls back to Home), `syncFromLibrary` (updates renamed titles, removes deleted books and applies active fallback), `reset`.
- Implement `BookTab` and `WorkspaceTabsController extends ChangeNotifier`.
- Run `flutter test test/workspace_tabs_controller_test.dart`.

### Task 2: Theme Token `tabBarSurface` & Contrast Verification
**Files:**
- Modify: `lib/ui/theme/app_theme.dart`
- Modify: `lib/ui/theme/tokens.dart`
- Modify: `test/theme_contrast_test.dart`

- Add `tabBarSurface` to `AppThemeData` (light `#F4F0E8`, dark `#16171A`, custom `_surfaceFromBackground(0.065)`), include `tabBarSurface` in `bodyText` and `mutedText` readability checks, expose `tabBarSurfaceColor(BuildContext)` in `tokens.dart`.
- Extend `test/theme_contrast_test.dart` to verify `bodyText` and `mutedText` contrast ≥ 4.5:1 on `tabBarSurface`.
- Run `flutter test test/theme_contrast_test.dart test/monochrome_test.dart`.

### Task 3: Browser-Style `WindowTabStrip` & `WindowTitleBar` Upgrade
**Files:**
- Create: `lib/ui/window_tab_strip.dart`
- Modify: `lib/ui/window_title_bar.dart`

- Update `WindowTitleBar` to support `tabBar` mode / surface background (`tabBarSurfaceColor(context)` when `isTabBar` is true; keep existing `paperOrInk` for standalone `_AlreadyRunningApp` / non-tabbed uses, and let `WindowControls` read a `WindowTitleBarSurface` or use matching surface color when tabbed — simplest: update `WindowTitleBar` & `WindowControls` so the window top bar uses `tabBarSurfaceColor(context)` consistently, or pass `backgroundColor` via `WindowFrame` / theme!).
  - Wait: check if `_AlreadyRunningApp` looks great with `tabBarSurfaceColor(context)` or `paperOrInk(context)` — let's check `test/shelf_layout_feedback_test.dart` or `test/custom_titlebar_test.dart` for any color checks on `WindowTitleBar` / `WindowControls`!
- Build `WindowTabStrip`:
  - Pinned unclosable Home tab (`ValueKey('tab-home')`) displaying `WindowBrand()` (22×22 `assets/branding/app_icon.png` + `不白写作`), active merges with `paperOrInk(context)` and masks bottom hairline, no close button.
  - Scrollable row of book tabs (`ValueKey('tab-book-<id>')`, close button `ValueKey('tab-close-<id>')`, middle-click close support, tooltip with title, width 108–188px responsive/scrollable with horizontal pointer scroll wheel).
  - Never calls `requestFocus()` on pointer tap (protects IME composing!).
  - Reserves at least `48px` for `ValueKey('window-drag-area')` (dragging & double-click maximize) between tabs and `WindowControls`.

### Task 4: `SidebarEdgeHandle` & `EditorPage` Refactor (Corner Compact Status)
**Files:**
- Create: `lib/ui/sidebar_edge_handle.dart`
- Modify: `lib/ui/editor_page.dart`

- Create `SidebarEdgeHandle`:
  - Key `ValueKey('sidebar-edge-handle')`.
  - Renders a centered vertical-bar handle (16×56 hit target; resting 4×36 rounded vertical bar in subtle theme-derived color; hover/focus/press 5×44 brighter bar with tooltip `'收起目录侧栏'` / `'展开目录侧栏'`, mouse click cursor, Semantics button, keyboard Enter/Space support; pointer tap never steals focus!).
- Update `EditorPage`:
  - Add optional `showTitleBar` (default `true` for standalone widget tests, `false` when hosted in `WorkspaceShell`).
  - Remove top-left `toggle-sidebar` / `open-chapter-pane` / `close-chapter-pane` and `back-to-shelf` buttons completely from `_navigation` / `WindowTitleBar`.
  - Mount `SidebarEdgeHandle` inside `_body`'s `Stack` positioned at `left: paneWidth * value`, vertically centered (`top: 0, bottom: 0`), above `_writingArea` and narrow scrim, tracking the sidebar's right edge smoothly in both wide and narrow windows!
  - When `!_paneOpen`, render `_compactStatus(context)` (`ValueKey('editor-compact-status')` + `ValueKey('editor-compact-word-count')`) as a lightweight floating pill anchored at `Alignment.bottomRight` (`padding: EdgeInsets.only(right: 16, bottom: 12)`).
  - Keep `PopScope` (if `_paneOpen`, close pane first; otherwise allow/notify back) and `Esc` (close pane).

### Task 5: `WorkspaceShell`, `ShelfPage`, `NoWhiteWriterApp`, `main.dart` Integration
**Files:**
- Create: `lib/ui/workspace_shell.dart`
- Modify: `lib/ui/shelf_page.dart`
- Modify: `lib/app.dart`
- Modify: `lib/main.dart`

- Update `ShelfPage`:
  - Add optional `showTitleBar = true` and `Future<void> Function(BookSummary summary)? onOpenBook`.
  - When `onOpenBook != null`, `_openBook` closes floating search and delegates to `onOpenBook(summary)` instead of `Navigator.push`.
  - When `showTitleBar == false`, omit its local `WindowTitleBar`.
- Create `WorkspaceShell`:
  - Explicit dependencies (no `AppContext`), optional `initialBook` (for `NWW_DEV_PAGE=editor|catalog`) and `autoOpenSettings` (for `NWW_DEV_PAGE=settings`).
  - Owns `WorkspaceTabsController`, active `BookIndex? _activeBook`, `_switching` serialization lock.
  - Serializes all transitions (`_openBook`, `_activateHome`, `_activateBook`, `_closeTab`) behind `_guardLeaveActive()` checking `exporter.busy`, `editor.isComposing`, `uiGuards.flush()`, and `editor.flush()` / `editor.close()`.
  - Syncs `WorkspaceTabsController` with `LibraryController` changes (`!library.loading`) for rename & delete consistency.
  - Binds `Ctrl+W` to close the active book tab (no-op on Home tab).
  - Hosts single `WindowTitleBar` with `WindowTabStrip` at top; below it a `Stack` keeping `ShelfPage` alive inside `Offstage` + `TickerMode` + `ExcludeFocus` when hidden, and active `EditorPage(key: ValueKey('editor-tab-${book.id}'), showTitleBar: false, ...)` when a book tab is active.
- Update `NoWhiteWriterApp` (`lib/app.dart`) and `main.dart`:
  - Default `home` in `NoWhiteWriterApp` mounts `WorkspaceShell(...)`.
  - Update `main.dart` `NWW_DEV_PAGE` handling to launch `WorkspaceShell` with `autoOpenSettings` or `initialBook`.

### Task 6: Comprehensive Regression Tests & Existing Test Migration
**Files:**
- Create: `test/tabbed_workspace_test.dart`
- Create: `test/sidebar_edge_handle_test.dart`
- Modify affected existing tests that tapped removed top-bar `toggle-sidebar` / `open-chapter-pane` / `close-chapter-pane` / `back-to-shelf` keys:
  - `test/custom_titlebar_test.dart`
  - `test/sidebar_transition_test.dart`
  - `test/sidebar_status_test.dart`
  - `test/sidebar_footer_test.dart`
  - `test/editor_text_feedback_test.dart`
  - `test/catalog_drag_test.dart`
  - `test/catalog_forms_test.dart`
  - `test/catalog_revision_test.dart`
  - `test/menu_revision_test.dart`
  - `test/settings_menu_test.dart`
  - `test/shelf_layout_feedback_test.dart`
  - `test/page_dependencies_test.dart`
  - `test/ui_review_test.dart`
  - `test/ui_revision_test.dart`
  - `test/p2_boundaries_test.dart` (also add `lib/ui/workspace_shell.dart` to explicit-dependency boundary check!)

### Task 7: Verification & Local Gates
- Run `dart format --output=none --set-exit-if-changed .`
- Run `flutter analyze`
- Run `flutter test`
- Run `powershell.exe -NoProfile -ExecutionPolicy Bypass -File tool/fix_plugin_symlinks.ps1` (if needed) and `flutter build windows --release`
- Review `git status` and `git diff --stat`.
