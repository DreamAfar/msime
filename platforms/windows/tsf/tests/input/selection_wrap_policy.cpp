// 选中文字后用一对标点包住选区：表的每一行、两个开关各管一类、以及不成对/空选区/开关关掉时什么都不写。
// 表是手写的，所以逐行钉住：改了哪一行都要在这里说明为什么。表写于标点契约第 7 版，契约加新的左半边时这里的版本断言会红。
#include "../../Global/SelectionWrapPolicy.h"
#include "../../../../../shared/contracts/punctuation/policy.h"

#include <cstdio>
#include <string>
#include <string_view>

namespace {
int failures = 0;

void check(bool condition, const char *what) {
    if (!condition) {
        std::fprintf(stderr, "FAIL: %s\n", what);
        ++failures;
    }
}

// 一对：前半个、后半个、归哪个开关。
void check_pair(wchar_t opening, wchar_t closing, bool bracket, const char *what) {
    const auto *pair = Global::SelectionWrapPairFor(opening);
    if (pair == nullptr) {
        std::fprintf(stderr, "FAIL: %s (not in the table)\n", what);
        ++failures;
        return;
    }
    if (pair->opening != opening || pair->closing != closing || pair->bracket != bracket) {
        std::fprintf(stderr, "FAIL: %s (wrong closing or group)\n", what);
        ++failures;
    }
}

void check_wrapped(std::wstring_view selection, wchar_t opening, const wchar_t *expected, const char *what) {
    const auto wrapped = Global::SelectionWrappedText(selection, opening, true, true);
    if (wrapped != expected) {
        std::fprintf(stderr, "FAIL: %s\n", what);
        ++failures;
    }
}
} // namespace

int main() {
    // 表写于标点契约第 7 版；契约换了版本就要回头核一遍左半边有没有新增。
    check(metasequoia::punctuation_contract::version == 7, "the wrap table was written against contract version 7");

    // 引号：弯引号、直角引号，以及智能标点/保留英文下的 ASCII 原样。
    check_pair(L'“', L'”', false, "curly double quote");
    check_pair(L'‘', L'’', false, "curly single quote");
    check_pair(L'「', L'」', false, "corner single quote");
    check_pair(L'『', L'』', false, "corner double quote");
    check_pair(L'"', L'"', false, "ASCII double quote");
    check_pair(L'\'', L'\'', false, "ASCII single quote");

    // 括号：圆括号、方头括号的实心与空心、契约里的 〔 ］ ｛，以及 ASCII 原样。
    check_pair(L'（', L'）', true, "full-width parenthesis");
    check_pair(L'【', L'】', true, "solid bracket");
    check_pair(L'〖', L'〗', true, "hollow bracket");
    check_pair(L'〔', L'〕', true, "tortoise shell bracket");
    check_pair(L'［', L'］', true, "full-width square bracket");
    check_pair(L'｛', L'｝', true, "full-width brace");
    check_pair(L'(', L')', true, "ASCII parenthesis");
    check_pair(L'[', L']', true, "ASCII square bracket");

    // 书名号不包：嵌套层数由引擎维护，宿主绕过它写一对会让下一次《出成〈。
    check(Global::SelectionWrapPairFor(L'《') == nullptr, "book title opening is left alone");
    check(Global::SelectionWrapPairFor(L'〈') == nullptr, "inner book title opening is left alone");

    // 后半个和无关的标点都不是起点，否则会在用户只想收尾时再包一层。
    for (const wchar_t mark : {L'”', L'’', L'」', L'』', L'）', L'】', L'〗', L'〕', L'］', L'｝', L')', L']', L'》', L'〉',
                               L'，', L'。', L'：', L'；', L'？', L'！', L'、', L'·'})
        check(Global::SelectionWrapPairFor(mark) == nullptr, "a closing half or an unrelated mark never opens a pair");

    // 包起来的整段：前半个 + 选区 + 后半个。
    check_wrapped(L"文字", L'“', L"“文字”", "quotes wrap the selection");
    check_wrapped(L"文字", L'『', L"『文字』", "corner quotes wrap the selection");
    check_wrapped(L"文字", L'（', L"（文字）", "brackets wrap the selection");
    check_wrapped(L"文字", L'[', L"[文字]", "ASCII brackets wrap the selection");
    check_wrapped(L"a b", L'"', L"\"a b\"", "the selection keeps its own spacing");
    // 选区里的标点原样带过去，不重新翻译。
    check_wrapped(L"a,b", L'【', L"【a,b】", "the selection is copied verbatim");
    // 兜底路径要按这个长度把光标放到后半个之后；多一个或少一个都会让下一次输入落错位置。
    check(Global::SelectionWrappedText(L"文字", L'（', true, true).size() == std::wstring_view(L"文字").size() + 2,
          "the caret sits right after the closing half");

    // 空选区、不成对的前半个：什么都不写，调用方按原来的路上屏。
    check(Global::SelectionWrappedText(L"", L'“', true, true).empty(), "an empty selection writes nothing");
    check(Global::SelectionWrappedText(L"文字", L'，', true, true).empty(), "a mark without a pair writes nothing");

    // 两个开关各管一类：关掉引号不影响括号，反之亦然。
    check(Global::SelectionWrappedText(L"文字", L'“', false, true).empty(), "quotes off: a quote does not wrap");
    check(Global::SelectionWrappedText(L"文字", L'（', false, true) == L"（文字）",
                                       "quotes off, brackets on: brackets still wrap");
    check(Global::SelectionWrappedText(L"文字", L'“', true, false) == L"“文字”", "brackets off: quotes still wrap");
    check(Global::SelectionWrappedText(L"文字", L'（', true, false).empty(), "brackets off: a bracket does not wrap");
    check(Global::SelectionWrappedText(L"文字", L'"', false, true).empty(), "ASCII quotes follow the quote switch");
    check(Global::SelectionWrappedText(L"文字", L'(', true, false).empty(), "ASCII brackets follow the bracket switch");

    if (failures == 0)
        std::puts("selection wrap policy: ok");
    return failures == 0 ? 0 : 1;
}
