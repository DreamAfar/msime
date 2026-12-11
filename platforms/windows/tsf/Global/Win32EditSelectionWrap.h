#pragma once

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <cstddef>
#include <iterator>
#include <optional>
#include <string>
#include <string_view>
#include <utility>

#include "SelectionWrapPolicy.h"

namespace Global
{
// TSF 不暴露选区的标准 Win32 Edit 控件（资源管理器重命名等）用的兜底。只读焦点控件的窗口样式、选区和整段文本，不注入消息以外的行为。
struct Win32EditSelection
{
    HWND hwnd;
    std::size_t start;
    std::size_t end;
    std::wstring text;
};

// 前台焦点是不是一个可读写、非密码的标准 Edit 控件，并且确实选中了一段文字。EM_GETSEL 的返回值直接带起止位置，不需要跨进程传指针；超过 65535 的选区返回 -1，这种长选区本来也超出我们的上限，不动它。
inline std::optional<Win32EditSelection> FocusedWin32EditSelection()
{
    const HWND foreground = GetForegroundWindow();
    if (foreground == nullptr)
    {
        return std::nullopt;
    }
    GUITHREADINFO info{};
    info.cbSize = sizeof(info);
    if (!GetGUIThreadInfo(GetWindowThreadProcessId(foreground, nullptr), &info) || info.hwndFocus == nullptr)
    {
        return std::nullopt;
    }
    wchar_t className[64]{};
    if (!GetClassNameW(info.hwndFocus, className, static_cast<int>(std::size(className))) ||
        std::wstring_view(className) != L"Edit")
    {
        return std::nullopt;
    }
    const auto style = static_cast<unsigned long>(GetWindowLongPtrW(info.hwndFocus, GWL_STYLE));
    if ((style & ES_PASSWORD) != 0 || (style & ES_READONLY) != 0)
    {
        return std::nullopt;
    }
    const DWORD packed = static_cast<DWORD>(SendMessageW(info.hwndFocus, EM_GETSEL, 0, 0));
    if (packed == static_cast<DWORD>(-1))
    {
        return std::nullopt;
    }
    const DWORD start = LOWORD(packed);
    const DWORD end = HIWORD(packed);
    if (end <= start)
    {
        return std::nullopt;
    }
    const int length = GetWindowTextLengthW(info.hwndFocus);
    if (length <= 0 || end > static_cast<DWORD>(length))
    {
        return std::nullopt;
    }
    std::wstring text(static_cast<std::size_t>(length), L'\0');
    if (GetWindowTextW(info.hwndFocus, text.data(), length + 1) != length)
    {
        return std::nullopt;
    }
    return Win32EditSelection{info.hwndFocus, static_cast<std::size_t>(start), static_cast<std::size_t>(end),
                              std::move(text)};
}

// 一次 EM_REPLACESEL 换掉整个选区：和 TSF 那边的一次 SetText 一样，撤销步数由控件决定。写完把光标放到后半个之后。跨进程消息带超时，挂起的程序不能把输入法拖住。
inline bool ReplaceFocusedWin32EditSelection(const Win32EditSelection &selection, const std::wstring &replacement,
                                             std::size_t caret)
{
    DWORD_PTR result = 0;
    if (SendMessageTimeoutW(selection.hwnd, EM_REPLACESEL, TRUE, reinterpret_cast<LPARAM>(replacement.c_str()),
                            SMTO_ABORTIFHUNG, 100, &result) == 0)
    {
        return false;
    }
    SendMessageTimeoutW(selection.hwnd, EM_SETSEL, static_cast<WPARAM>(caret), static_cast<LPARAM>(caret),
                        SMTO_ABORTIFHUNG, 100, &result);
    return true;
}
} // namespace Global
