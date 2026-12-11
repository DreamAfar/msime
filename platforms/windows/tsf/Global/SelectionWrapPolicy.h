#pragma once

#include <cstddef>
#include <string>
#include <string_view>

namespace Global
{
// 选中文字后用一对标点包住选区（Windows TSF 与 iOS 键盘同一个功能）：有选区时按引号或括号键，把「前半个 + 选区 + 后半个」一次写回文档，而不是让这一个标点顶掉整段选区。表按**按键已经定下来的那个字**查（`GetPunctuation` 或 `_ResolveSmartPunctuation` 的结果），不是按物理键：`"` 在弯引号样式下出 `“`、直角引号样式下出 `『`，`[` 出 `【` 或 `〖`，保留英文的键出它自己，都在这里各自成对。
//
// 书名号 `《》` `〈〉` 不在这张表里：它们的嵌套层数由引擎（以及 TIP 自己的 `_PunctuationNestPair`）维护，宿主绕过引擎写一对会让两边对不上，下一次 `《` 出成 `〈`。要包书名号得先让引擎报告层数，那是另一件事。
struct SelectionWrapPair
{
    wchar_t opening;
    wchar_t closing;
    // 归哪个开关管：`false` 是引号（`quote_wrap_selection`），`true` 是括号（`bracket_wrap_selection`）。
    bool bracket;
};

// 一次最多读这么多 UTF-16 单元。读满就说明选区比这还长，宿主不动它：读不全就改写，等于把没读到的那半截交给应用自己丢掉。4096 个单元远远超过一段话的选区，又给了每次按键一个上限。
inline constexpr std::size_t SelectionWrapMaxUnits = 4096;

// 整张表。设置页两个开关的说明里列出的字必须与这里一致（`platforms/windows/tests/ui/punctuation_settings.cpp` 两边一起钉住）。
inline constexpr SelectionWrapPair SelectionWrapPairs[] = {
    // 引号：弯引号、直角引号，以及智能标点/保留英文下的 ASCII 原样。
    {L'“', L'”', false},
    {L'‘', L'’', false},
    {L'「', L'」', false},
    {L'『', L'』', false},
    {L'"', L'"', false},
    {L'\'', L'\'', false},
    // 括号：圆括号、方头括号的实心与空心、契约里的 〔 ］ ｛，以及 ASCII 原样。
    {L'（', L'）', true},
    {L'【', L'】', true},
    {L'〖', L'〗', true},
    {L'〔', L'〕', true},
    {L'［', L'］', true},
    {L'｛', L'｝', true},
    {L'(', L')', true},
    {L'[', L']', true},
};

// 前半个对应的一对，不成对时为 nullptr。ASCII 的 `"` `'` `(` `[` 也在表里：智能标点或保留英文让它们按原样出字时，用户按下的仍然是同一类标点，同样该包住选区。
inline const SelectionWrapPair *SelectionWrapPairFor(wchar_t opening)
{
    for (const auto &pair : SelectionWrapPairs)
    {
        if (pair.opening == opening)
        {
            return &pair;
        }
    }
    return nullptr;
}

// 这一对归哪个开关管、那个开关是不是开着。两个开关分开是因为引号和括号在中英文混排里是两种习惯：有人要引号自动成对，括号却要自己敲。
inline bool SelectionWrapEnabled(const SelectionWrapPair &pair, bool quotesEnabled, bool bracketsEnabled)
{
    return pair.bracket ? bracketsEnabled : quotesEnabled;
}

// 包好的整段文字：前半个 + 选区 + 后半个。不成对、选区为空或管它的开关关着时为空，调用方按原来的路上屏。
inline std::wstring SelectionWrappedText(std::wstring_view selection, wchar_t opening, bool quotesEnabled,
                                        bool bracketsEnabled)
{
    const SelectionWrapPair *pair = SelectionWrapPairFor(opening);
    if (pair == nullptr || selection.empty() || !SelectionWrapEnabled(*pair, quotesEnabled, bracketsEnabled))
    {
        return {};
    }
    std::wstring wrapped;
    wrapped.reserve(selection.size() + 2);
    wrapped.push_back(pair->opening);
    wrapped.append(selection);
    wrapped.push_back(pair->closing);
    return wrapped;
}
} // namespace Global
