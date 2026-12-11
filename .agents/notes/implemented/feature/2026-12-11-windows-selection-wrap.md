# Agent Note: Windows 选中文字后用一对标点包住选区

Status: implemented

## Problem

选中一段文字再按引号或括号键，结果是选区被这一个标点替换掉，选中的文字就没了：`_AddCharAndFinalize` 对当前选区 `SetText`，一个字符换掉一整段。中文写作里「先选中要强调的那句，再按引号」是很自然的顺序，用户只能先取消选区、把光标移到段首按前半个、再移到段尾按后半个。iOS 已经按同一个需求做成了「引号包裹选中文字」「括号包裹选中文字」两个开关，Windows 没有。

Windows 的标点不走引擎的选区：`_PrefetchPunctuationCommitText` 先在本机标点表里把键换成字（`GetPunctuation`，含引号样式、方头括号样式、保留英文的键），`_HandleCompositionPunctuation` 拿到这个字之后自己写进文档，引擎只按一次按键给一个标点。所以包裹也只能由宿主做。

## Decision

- 共享偏好加 `quote_wrap_selection`、`bracket_wrap_selection` 两个布尔字段，默认开，等于默认值时不写进文档，缺键按开读。宿主读的是 `cached_host_configuration()` 的偏好快照，**没有**对应的 Server 推送帧：这两个键不改变引擎行为，只为宿主自己的一个分支服务，为它加一条 IPC 帧不值得。读不到快照时什么都不做——拿不到用户的设置就改写文档，等于替用户做了他没做过的选择（与 `SmartPunctuationEnabled` 在收到设置前保持关同理）。
- 表放在 `tsf/Global/SelectionWrapPolicy.h`，按**按键已经定下来的那个字**查，不按物理键：`"` 在弯引号样式下出 `“`、直角引号样式下出 `『`，`[` 出 `【` 或 `〖`，保留英文的键出它自己，各自成对。ASCII 的 `"` `'` `(` `[` 也在表里：智能标点或保留英文让它按原样出字时，用户按下的仍是同一类标点，同样该包住选区（这一点与 iOS 不同：iOS 对保留英文的键直接放行，那一个标点会顶掉选区）。
- 挂点在 `_HandleCompositionPunctuation`：`punctuationStr` 已经定下来、恰好一个字符、没有组字、候选列表关着时，先试包裹；包上了就 `_HandleComplete` 后返回。四个入口（中文标点路由、标点锁定为英文时的直出、`insertSymbolLayerLiteral` 那类符号层、符号面板与候选上屏）最终都汇到这里或引擎的候选上屏，标点键这一路只有这一个口子。
- 写法是一次 `SetText` 换掉整个选区，光标落在后半个之后（与 `_AddCharAndFinalize` 相同）。**撤销步数由宿主实现**：TSF 不规定「替换一个非空范围」算不算一个撤销单元。实测记事本、VSCode、Edge 一次 Ctrl+Z 就回到原样；有些应用把替换实现成「删掉选区 + 插入新文本」，要两次。我们只保证自己在 TSF 层是一次写入，不去猜各应用的撤销实现。写失败时选区原样留着，调用方按原来的路上屏。
- **标准 Win32 Edit 控件兜底**：资源管理器重命名这类控件不把选区交给 TSF，主路拿到的选区是空的，于是标点照常顶掉文字。只在主路失败后，若前台焦点是 `Edit` 类、可读写、非密码控件，用 `EM_GETSEL` 的返回值读起止位置（不跨进程传指针）、`GetWindowTextW` 读整段文字，一次 `EM_REPLACESEL` 写回「前半个 + 选区 + 后半个」，再把光标放到后半个之后。跨进程消息带 `SMTO_ABORTIFHUNG` 超时，挂起的程序拖不住输入法。Chrome / 开始菜单搜索这类自绘控件没有这个窗口类，仍然不包。
- **不入成对标点栈**。自动补全写的是「前半个 + 后半个」并把光标移回两半之间，所以它入栈、下一次右半边跨过去；包裹写的是「前半个 + 选区 + 后半个」，光标在后半个之后，入栈只会让下一次右半边跨过用户看得见的这个后半个。引号交替由预取时那次 `GetPunctuation` 推进过一次，下一次按同一个键照旧由 `ReopenedPairedQuote` 拿回前半个，与自动补全那条路完全一致。
- **书名号 `《》` `〈〉` 不包**：嵌套层数由引擎和 TIP 自己的 `_PunctuationNestPair` 各自维护，宿主绕过引擎写一对会让两边对不上，下一次 `《` 出成 `〈`。要包得先让引擎报告层数，那是另一件事。
- 一次最多读 4096 个 UTF-16 单元（`SelectionWrapMaxUnits`）。读满就说明选区比这还长，宿主不动它：读不全就改写，等于把没读到的那半截交给应用自己丢掉。
- **宿主会话还在组字时不包**。`_pComposition` 为空只说明 TSF 这一边没有组字，引擎那边可能还留着上一次的组字（同一个函数里上屏标点后要 `_CancelHostComposition` 就是为这种情况）。这时文档归组字所有，往选区里写文字会把两边拆开，下一个字母接着那半截组字走（#12006 那条路），所以按原来的路上屏，让标点照常进组字。
- 设置页两处：现代设置窗口「标点与翻译 › 标点」组里紧跟「成对标点自动补全」加两行；Win7 的兼容设置窗口同样两行（这两个键在文档里可能不存在，所以那一边按可选校验、缺键按开显示）。说明里列出能触发的字，与表逐字对应——键面、123 层和符号面板画的是同一个字的不同写法，只写「输入引号」用户看不出哪几个键算。
- `packages/ui` 的共享设置页不加这两行：迁移期只修缺陷，而且它会被 macOS、Linux、HarmonyOS 读到，那三个平台没有这个行为。

## Alternatives considered

- **让引擎来做**：引擎看不到编辑器选区，宿主不把选区交出去它就没有可包的东西；把选区经 IPC 送到 Server 再写回来，比在宿主里一次 `SetText` 多两次往返和一套选区失效判定，收益为零。
- **读不到偏好快照时按开处理**：能让边缘情况下功能也生效。但用户可能就是关掉了它，猜错方向是「改了用户的文档」，比「这次没包」更糟。
- **分两次写（选区前插前半个、选区后插后半个）**：不用读选区，多长的选区都能包，也不受 4096 上限限制。但那是两次编辑，Word 一类编辑器里就是两步撤销，而且两次插入之间选区要跟着偏移走，出错时可能只写进一半。一次 `SetText` 只有一种失败方式：什么都没变。
- **包书名号**：用户会想包。但绕过引擎写一对《》之后，引擎和 TIP 的嵌套计数各差一层，下一次 `《` 变成 `〈`，错误发生在几十个按键之后，很难归因。
- **用 UI Automation 覆盖 Chrome / 开始菜单搜索**：UIA 能读到 TextPattern 的选区，但写回只能靠 ValuePattern 整段 `SetValue`，会丢掉格式、光标和富文本语义，跨进程调用还要等目标程序应答。为了两个控件引入这套副作用不划算，先记为限制。
- **把两个开关放进 `packages/ui` 的共享设置页**：一处代码六端可见。但 macOS、Linux、HarmonyOS 的宿主没有这条路径，开关在那里点了没反应，正是「存了但没人用」——macOS 的偏好覆盖门禁专门拦这件事。

## Consequences

- **收益**：Windows 上「选中再按引号」从毁掉选区变成包住选区，与 iOS 同名同行为；两个开关各自能关，关掉后逐字回到原来的行为。
- **代价**：一次 `SetText` 用新文字取代整段选区，选区里的行内格式（某几个字加粗、不同字体）在富文本编辑器里会被新文字带走，与 iOS 相同。超过 4096 单元的选区不包，行为与之前一致。
- **与 iOS 的一处差异**：保留英文的键（`preserve_english_punctuation`）在 Windows 上会用 ASCII 那一对包住选区，iOS 放行、那一个标点顶掉选区。Windows 这边更接近用户按下的意图，两个平台以后对齐时以这个为准。
- **真机限制（2026-12-11 验证包实测）**：记事本、VSCode、Edge 会包，但撤销后是否重新选中原文各不相同（VSCode 保留选区，另两个不保留），由应用决定，不作为验收标准；部分应用两次 Ctrl+Z 才能完全恢复。资源管理器重命名的标准 Edit 控件由兜底覆盖。Chrome、系统搜索栏、开始菜单搜索不把选区交给 TSF，也不是标准 Edit 控件，这次仍然失效：选中文字会被一对标点顶掉。要覆盖它们需要各应用自己的支持，不是输入法能单方面改的。
- 标记为「保留英文」的 `(` `[` `"` `'` 在中文标点下按原样出字，包出来的也是 ASCII 一对，用户看到的是自己选的那一半。

## Verification

- `cargo test -p msime-client-core --locked selection_wrap`：`selection_wrap_switches_default_on_and_survive_a_save` 通过（两个键各自缺省开、默认值不写进文档、缺键按开读、关掉写 `false` 并读回、只关引号时括号仍开）；`cargo fmt -p msime-client-core -- --check` 干净。
- `python3 scripts/test-preferences-field-parity.py`：42 个共享类型一致，两个键按 `RUST_ONLY` 登记（只由 Windows TSF 与 iOS 键盘读取，`packages/ui` 迁移期不加）。
- `python3 platforms/macos/tests/settings/preference_coverage.py .`：`416 of 496 shared preferences reach the macOS host; the other 80 are accounted for`，0 失败（两个键按 `NOT_APPLICABLE` 登记：macOS 的 IMK 宿主没有读选区、写回整段的路径）；`python3 scripts/test-macos-preference-coverage.py` 4/4 通过。本机是 Windows，跑覆盖脚本前要临时把 `preferences.rs` 写成 LF——CRLF 会让它的 `struct_fields` 正则解析错乱，报一批既有字段的假失败。
- `platforms/windows/tsf/tests/input/selection_wrap_policy.cpp`：用本机 MSVC 14.50 以 `/std:c++17 /W4 /WX /utf-8` 编译并运行，`selection wrap policy: ok`。逐行钉住表（每个前半个的后半个与所属开关）、后半个与无关标点不是起点、书名号不在表里、两个开关各管一类、空选区与不成对时什么都不写、契约版本为 7（契约新增左半边时这条会红）。
- `platforms/windows/tests/ui/punctuation_settings.cpp`：同样编译并运行，`punctuation settings: ok`。新增一段核对设置页说明与表：表里每个前半个都出现在它那一组的说明里，后半个不出现在说明里，括号那一行写明书名号不包。
- fork 上的 `release-windows.yml`（临时换 GitHub 托管 runner 并把设置项目的 `TreatWarningAsError` 关掉，两者只在临时分支上）第三次运行 `48721446486` 全绿：`release (full)`、`package (full)`、`arm64 (full)` 和 runner 上的安装/卸载冒烟都通过。产物 `MetasequoiaIME-Full_Setup_v0.7.0.exe` 的 SHA256 与随附 `.sha256` 一致。这补上了本机做不了的 TSF DLL / 设置窗口完整编译验证。
- **真机验收（2026-12-11，验证包）**：记事本、VSCode、Edge 能包；Chrome、系统搜索栏、开始菜单搜索、资源管理器重命名在兜底之前都不包。包住之后一次还是两次 Ctrl+Z 依应用而异。资源管理器重命名等标准 Edit 控件由这次新增的兜底覆盖，待下一版验证包复验。Word / Excel 的富文本格式保留没有测。
