# Agent Note: iOS 键盘调整拖动时冻结窗口高度，消除上下跳动

Status: implemented

## Problem

「键盘调整」遮罩里按住上沿柄上下拖动调整高度时，键盘上下来回跳动、不是线性跟手。根因是 iOS 的「高度调整」直接改键盘窗口高度：`changeKeyboardAdjust` 在拖动每一帧都调 `updatePreferredKeyboardHeight()`，把 `keyboardHeight` 约束和 `UIInputView` 的 `preferredHeight` 一起改掉（后者经 `invalidateIntrinsicContentSize` 通知系统），键盘窗口高度实时伸缩，宿主应用按新的键盘 insets 反复重排布局，表现为整块键盘上下跳。这与 Android 端 #10025「『键盘调整』期间输入法窗口不跟着改高」是同源问题，Android 已修。

## Decision

调整期间键盘窗口高度冻结在打开时的值：`changeKeyboardAdjust` 不再调 `updatePreferredKeyboardHeight()`，底边抬高也一并冻结（`applyKeyboardPlacement(appliesLift: false)`，横向宽度和位置仍实时放到键盘上）。高度和抬高的实时反馈改由遮罩的「预览外框」承担——`updateKeyboardAdjustOverlay` 用打开时记下的基线（`adjustOpenHeightAdjustment`、`adjustOpenLift`）推出上沿、下沿的示意位置，让柄和四角括号跟手，读数照常按百分比报。真正应用窗口高度和底边抬高推迟到 `closeKeyboardAdjust`（「确认」、收起键盘、换输入框、切应用）里一次性做完，宿主只重排这一次。

预览外框的换算：键区高度 = `preferredKeyboardHeight + heightAdjustment`，上沿示意位置 = `(打开时高度调整 + 打开时抬高) − (预览高度调整 + 预览抬高)`。上沿柄拖高时上沿上移（minY 变小）、下沿不动；下沿柄抬高时上沿不动、下沿上移（高度反向让出，两者总和不变）；「移动」上下时整体平移。打开时（未调整）预览外框正好等于 `keyboardFrameGuide.layoutFrame`，与原来一致。

## Alternatives considered

- **照搬 Android「窗口不动、键区在窗口内伸缩」**：Android 的输入法窗口铺满屏幕、键区在窗口内伸缩，所以窗口高度可以不变。iOS 的键盘窗口高度 = 键盘内容高度（`keyboardHeight` 约束直接决定 `UIInputView` 的 intrinsic content size），键区高度和窗口高度是同一件事，无法在窗口不动的前提下实时伸缩键区。
- **只改内部 `keyboardHeight` 约束、不改 `updatePreferredHeight`**：内部普通视图（`KeyboardInputView`）用 `.flexibleHeight` 撑满 `UIInputView` 的 content view，窗口高度由后者决定，只改内部约束会被窗口高度压回，预览无效。
- **拖动期间节流/去抖窗口高度更新**：减少重排频率能减轻跳动感，但不能根除，宿主仍会在手指停下时重排一次。
- **保留实时改窗口高度、接受跳动**：违背「线性拖动、跟手」的诉求，Android 已经为同一问题专门修过。

## Consequences

- **收益**：拖动上沿、下沿、移动上下时键盘窗口高度不再逐帧变化，宿主应用不反复重排，整块键盘稳定；横向宽度、位置仍实时预览。遮罩的柄、括号和读数仍跟手，用户知道调到了多少，确认后一次性应用。
- **代价**：拖动期间键区本身不再实时变高、变矮或抬离底边，只有遮罩的柄和括号在动，真正的键区变化发生在「确认」之后。这与 iOS 键盘窗口高度 = 内容高度的架构限制直接相关，做不到 Android 那种「窗口不动但键区实时伸缩」的所见即所得。

## Verification

- `KeyboardTests/settings/MorePanelFoldTests.swift` 更新两处断言：`testKeyboardAdjustCoversTheKeyboardAndSavesOnConfirm` 拖动上沿后断言窗口高度冻结（`heightConstraint.constant` 不变）、遮罩上沿括号预览到 `-preview`，确认后才变回 `start + preview`；`testBottomHandleLiftsTheKeyboardWithTheTopEdgeFixedAndSavesWhenTheKeyboardGoesAway` 断言拖动期间键区不抬高、只有下沿括号预览抬高 4，收起键盘后仍保存抬高。其余键盘调整用例（横屏、单手、收窄、按钮避让、柄按下即开始、晚到文档不覆盖、换输入框保存、确认写文档失败回退）不受影响。
- 本机是 Windows、无 Xcode，iOS 编译与模拟器单测由 fork CI（`iOS Simulator (fork)` job）跑；纯逻辑的 `KeyboardAdjustLayoutTests` 不改、仍覆盖各边换算。

## Related notes

- [Android 键盘调整期间窗口高度固定（#10025）](../feature/2026-11-01-android-keyboard-adjust-overlay.md) 及 `KeyboardHeightDeviceSmoke` 里「调整期间输入法窗口不跟着改高」的说明是同源先例。
- [iOS 键盘调整遮罩取代内联高度条](../feature/2026-11-01-ios-keyboard-adjust-overlay.md)：功能实现，本篇取代其中「拖动坐标」和「键盘外框」里「窗口底边不动」相关的实时改高度部分。
- [iOS 隐藏工具栏时保持键盘高度稳定](2026-10-17-ios-keyboard-height-stability.md)：同类型问题（改 `keyboardHeight` 约束触发 UIKit 重排、表现为键盘抖动），解法同样是避免在键盘显示期间改高度。
