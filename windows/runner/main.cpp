#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <cstdio>
#include <cwchar>
#include <iterator>
#include <string>

#include "flutter_window.h"
#include "utils.h"

namespace {

std::wstring ResolveCrashLogDirectory() {
  wchar_t buf[MAX_PATH * 4] = {};
  DWORD len = ::GetEnvironmentVariableW(L"NWW_DATA_ROOT", buf,
                                        static_cast<DWORD>(std::size(buf)));
  std::wstring root;
  if (len > 0 && len < std::size(buf)) {
    root.assign(buf, len);
  } else {
    len = ::GetEnvironmentVariableW(L"APPDATA", buf,
                                    static_cast<DWORD>(std::size(buf)));
    if (len > 0 && len < std::size(buf)) {
      root.assign(buf, len);
      root.append(L"\\\u4E0D\u767D\u5199\u4F5C");  // \不白写作
    }
  }
  if (root.empty()) {
    return L"";
  }
  ::CreateDirectoryW(root.c_str(), nullptr);
  std::wstring logs = root + L"\\logs";
  ::CreateDirectoryW(logs.c_str(), nullptr);
  return logs;
}

void AppendUtf8(HANDLE file, const std::string& text) {
  if (file == INVALID_HANDLE_VALUE || text.empty()) return;
  DWORD written = 0;
  ::WriteFile(file, text.data(), static_cast<DWORD>(text.size()), &written,
              nullptr);
}

std::string FormatAddress(void* addr) {
  HMODULE mod = nullptr;
  char line[512] = {};
  if (::GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                               GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                           reinterpret_cast<LPCWSTR>(addr), &mod) &&
      mod != nullptr) {
    wchar_t path[MAX_PATH] = {};
    DWORD n = ::GetModuleFileNameW(mod, path, MAX_PATH);
    const wchar_t* name = path;
    for (DWORD i = 0; i < n; ++i) {
      if (path[i] == L'\\' || path[i] == L'/') name = path + i + 1;
    }
    char utf8Name[256] = {};
    ::WideCharToMultiByte(CP_UTF8, 0, name, -1, utf8Name, sizeof(utf8Name),
                          nullptr, nullptr);
    uintptr_t offset =
        reinterpret_cast<uintptr_t>(addr) - reinterpret_cast<uintptr_t>(mod);
    std::snprintf(line, sizeof(line), "%s+0x%llx (0x%p)", utf8Name,
                  static_cast<unsigned long long>(offset), addr);
  } else {
    std::snprintf(line, sizeof(line), "0x%p", addr);
  }
  return std::string(line);
}

LONG WINAPI OnUnhandledNativeException(EXCEPTION_POINTERS* info) {
  std::wstring logsDir = ResolveCrashLogDirectory();
  if (!logsDir.empty()) {
    std::wstring errorLog = logsDir + L"\\error.log";
    HANDLE file = ::CreateFileW(errorLog.c_str(), FILE_APPEND_DATA,
                                FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr,
                                OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file != INVALID_HANDLE_VALUE) {
      SYSTEMTIME st = {};
      ::GetLocalTime(&st);
      DWORD code = info && info->ExceptionRecord
                       ? info->ExceptionRecord->ExceptionCode
                       : 0;
      void* addr = info && info->ExceptionRecord
                       ? info->ExceptionRecord->ExceptionAddress
                       : nullptr;
      char header[512] = {};
      std::snprintf(
          header, sizeof(header),
          "%04u-%02u-%02u %02u:%02u:%02u.%03u | ERROR | native.crash | "
          "pid=%lu\n  code: 0x%08lX\n  address: %s\n",
          st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond,
          st.wMilliseconds, ::GetCurrentProcessId(), code,
          FormatAddress(addr).c_str());
      AppendUtf8(file, header);

      void* frames[32] = {};
      USHORT count = ::CaptureStackBackTrace(0, 32, frames, nullptr);
      if (count > 0) {
        AppendUtf8(file, "  stack:\n");
        for (USHORT i = 0; i < count; ++i) {
          std::string entry = "    #" + std::to_string(i) + " " +
                              FormatAddress(frames[i]) + "\n";
          AppendUtf8(file, entry);
        }
      }
      AppendUtf8(file, "\n");
      ::FlushFileBuffers(file);
      ::CloseHandle(file);
    }
  }
  return EXCEPTION_CONTINUE_SEARCH;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  ::SetUnhandledExceptionFilter(OnUnhandledNativeException);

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

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"no_white_writer", origin, size)) {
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
