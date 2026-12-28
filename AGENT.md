# AGENT.md — PiliNara 鸿蒙分支维护、同步与开发指南

> 本文档面向在本仓库（`dev4harmony/PiliNara`）上继续开发与同步上游的 AI / 人类协作者。
> 目标：以**最低的回归风险与冲突成本**持续跟进上游 `Starfallan/PiliNara`，同时稳定维护鸿蒙（HarmonyOS / OpenHarmony）平台适配层。

---

## 0. 核心速览

- **仓库定位**：本仓库 `ohos` 分支 = **PiliNara 产品代码** + **鸿蒙平台适配层**（与 `dev4harmony/PiliPlus` 共享核心鸿蒙底座）。
- **同步方式**：本仓库与上游 `Starfallan/PiliNara` 同源、存在真实 merge-base，**常规同步一律用 `git merge --no-ff --no-commit <upstream_tag_or_sha>`** 保留双父提交历史，切勿把几十个上游提交逐条 cherry-pick。
- **同步必查文档**：**每次跟进上游同步时，都必须检查本 `AGENT.md` 与 `README.md` / `README.en.md` 是否需要同步更新**（如同步基线、SDK/依赖变化、新增适配差异或构建说明）。
- **裁决总则**：同步上游时，产品功能 / UI / 修复以 **THEIRS（上游）** 结构为目标态，再把 **OURS（本仓 `ohos`）** 的鸿蒙平台适配织回；**任何鸿蒙平台层代码不得静默丢失**。
- **SDK 基线**：已升级至 `CPF-Flutter/flutter_flutter` 的 **`oh-3.47.9-dev`** 分支（`sdk >=3.13.0`、`flutter >=3.47.7`）。**切勿再套用旧 `3.44.9` 时代的降级方案**（如降级 `Future.pause`、重建 `packages/{material_ui,cupertino_ui}` 或退回 `sdk >=3.12.2`）。
- **依赖策略**：上游的常规依赖约束尽量不动，鸿蒙插件替换统一通过 `dependency_overrides` 表达；`pubspec.lock` **不要随意删除重建**（见 §4.4）。
- **安全红线**：
  1. **严禁改动 Flutter SDK 与 OpenHarmony SDK 目录**；
  2. **严禁把本机私有配置入库**（`.vscode/settings.json`、`.vscode/env.json`、`ohos/build-profile.json5`）；`ohos/entry/src/main/ets/plugins/GeneratedPluginRegistrant.ets` 仅在增删鸿蒙插件时按需更新入库，日常提交**禁止使用 `git commit -a`** 以免误带入；
  3. **上游关于非鸿蒙 CI / 私有 Flutter SDK 补丁脚本的改动不合入**。

---

## 1. 仓库拓扑、同步基线与环境

### 1.1 远端与分支

| 角色 | Remote / URL | 说明 |
| --- | --- | --- |
| 本仓库（交付仓） | `origin` → `https://github.com/dev4harmony/PiliNara.git` | 交付分支 `ohos`；同步上游时新建 `sync-<version>` 分支合并后提 PR |
| 产品上游 | `upstream` → `https://github.com/Starfallan/PiliNara.git` | PiliNara 上游本体，持续跟进其版本 tag / commit |
| 鸿蒙参考仓 | `piliplus` → `https://github.com/dev4harmony/PiliPlus.git` | 鸿蒙适配共享来源（分支 `ohos`），常用作方向/HDR/弱网/看门狗等修复的 cherry-pick 来源 |
| 上上游 | `https://github.com/bggRGjQaUbCoE/PiliPlus` | 只作历史/语义参考 |

### 1.2 当前同步基线（每次完成大版本同步后更新本表）

| 名称 | 值 | 说明 |
| --- | --- | --- |
| 上次同步上游版本 | `2.2.2 -[Anastasya]`（`661ebe469`） | 上游合入 Flutter 3.50.2（本仓保持 `oh-3.47.9-dev` 与锁定依赖）、CDN 换源修复、弹幕合并共享 Worker 重写、小窗生命周期收口、SponsorBlock ReBSB 与双指双击开关弹幕 |
| 对应本仓发布 tag | `2.2.2-ohos`（`sync-2.2.2`） | 包含 `661ebe469` 双父合并，保留全部鸿蒙适配层、弱网两段式恢复与弹幕保活池 |
| 下轮同步区间起点 | `661ebe469..upstream/main` | 因保留双父合并，下一轮直接从 `661ebe469` 之后评估 |

### 1.3 构建与运行环境

| 项 | 值 |
| --- | --- |
| 鸿蒙 Flutter SDK | `CPF-Flutter/flutter_flutter` 分支 `oh-3.47.9-dev`（自报 `Flutter 3.47.9+ohos-0.0.1-canary` / Dart `3.13.7`） |
| `pubspec.yaml` 环境约束 | `sdk: ">=3.13.0"`、`flutter: ">=3.47.7"`（`.fvmrc` 为 `3.47.7`） |
| 鸿蒙应用包名 | `com.dev4harmony.pilinara`（非鸿蒙平台保留上游 `com.example.pilinara`） |

> ⚠️ **不要修改 Flutter SDK / OpenHarmony SDK 目录。** 凡上游依赖私有 Flutter SDK 补丁的 API，一律在应用代码侧做等价收敛（见 §6.2）。

---

## 2. 两种日常同步模式

### 2.1 模式 A：同步上游 `Starfallan/PiliNara`（主流程）

1. 拉取上游并先查增量范围与交叉点：
   ```powershell
   git fetch upstream --tags
   git log <last_upstream_sha>..<target_sha> --reverse --oneline
   ```
2. 基于 `ohos` 切同步分支，执行**保留双父关系**的三方合并：
   ```powershell
   git checkout -b sync-<version> ohos
   git merge --no-ff --no-commit <target_sha>
   ```
3. 先处理基础设施 / 依赖 / CI / 脚本冲突，再按模块裁决 `lib/` 冲突，最后收敛未补丁 SDK API 与 `test/`，通过 §7 全部验证并**复核 `AGENT.md` 与 `README.md` / `README.en.md` 是否需要同步更新**后，再等待确认提交。

### 2.2 模式 B：从 `dev4harmony/PiliPlus` cherry-pick 鸿蒙修复

当 `PiliPlus` 的 `ohos` 分支落地了通用鸿蒙修复（如方向策略、弱网重试、看门狗、2in1 文件导出等），可通过 `git cherry-pick` 同步到本仓：

- **切忌在 IDE 三方合并器里盲点单侧接受**：实测容易把 PiliNara 独有代码块或 `PiliPlus` 补丁主体一起丢掉。遇到 `lib/plugin/pl_player/controller.dart` 等高差异文件冲突时，先以 `HEAD`（`git checkout --ours`）为基线，对照 `git show <cherry_pick_sha>` 逐 hunk 手工合入。
- **在 `lib/plugin/pl_player/controller.dart` 中必须保住的 PiliNara 独有逻辑**：
  - `PlaybackResume? _playbackResume`（多账号续播与加载中手动跳转保护）、`unawaited(_updatePlaybackResume())`、`seekTo(position, {bool userInitiated = true})` + `_seekPlayer`；
  - `releaseSpeedLock()`（长按上滑倍速锁）、`PipOverlayService`（应用内小窗上下文与 `_isInInAppPip`）、`AutoAudioOnlyState`（自动纯音频状态机与 `_reopenCurrentMedia`）；
  - `rotate` / `'video-rotate'`、`'vid': onlyPlayAudio.value ? 'no' : 'auto'`、`applyVideoPictureParameters(player)`（画面亮度/对比度/饱和度参数）；
  - 断流重试 Toast 中的 `VideoUtils.customCDNUrl` 自定义 CDN 节点提示。

---

## 3. 冲突裁决原则（同步上游视角）

> 本节默认按**同步上游 `upstream`** 时的角色定义：**OURS = 本仓 `ohos`（HEAD）**，**THEIRS = 上游 `Starfallan/PiliNara`**。

| 场景 | 裁决方式 | 说明 |
| --- | --- | --- |
| 产品新功能、重构、上游 bug 修复、设置新增项 | **取 THEIRS 结构 + 回填 OURS 鸿蒙适配** | 上游代码结构是目标态，禁止为图省事丢弃上游重构 |
| 鸿蒙胶水代码：`OS.isHarmony`、`HarmonyChannel.*`、`OhosHdrOutput`、`OrientationPolicy`、`WindowFacts`、`ShellBarsObserver`、`Floating()`、`useNativeTabs`/`useNativeTopBar` | **保 OURS（一个都不许丢）** | 若上游移动/拆分了宿主文件（如 `live_room` 拆 mixin），须将鸿蒙逻辑迁移到对应新位置 |
| `ohos/` 整个 DevEco 工程、`lib/harmony_adapt/**`、`packages/{cnativeapi,file_picker}/` | **保 OURS** | 纯鸿蒙平台资产，上游无对应内容 |
| 品牌与包名 | **鸿蒙保 `com.dev4harmony.pilinara` / `PiliNara`** | 非鸿蒙平台保持 `com.example.pilinara` |
| `.github/workflows/` | **保 OURS；删除上游新增非鸿蒙 workflow** | 保留 `pr-check-ohos.yml`、`release-ohos.yml`（及既有 `build.yml`、`win_x64_newlibmpv.yml`）；上游带入的 `linux_x64.yml` / `linux_arm64.yml` 等一律删除 |
| `lib/scripts/*.patch` 与 `lib/common/widgets/flutter/dyn_tab_bar.dart` | **保 OURS / 删除私有补丁产物** | 不对 Flutter SDK 打私有补丁（见 §6.2） |
| 上游删除但鸿蒙仍引用的文件（UD 冲突） | **先全仓 grep，有引用则保 OURS** | 典型案例：`lib/utils/extension/context_ext.dart`（上游 `724f24517` 删除，但鸿蒙仍依赖，必须保留） |
| `pubspec.yaml` / `pubspec.lock` / `.gitignore` | **保 OURS 约束与 overrides，按需追加上游新项** | 例：`.gitignore` 保留 OURS 并追加上游新增项（如 `.unipi/`）；`pubspec.yaml` 版本号单独走 §7.1 |

**硬性纪律**

1. **零冲突标记**：不留任何 `<<<<<<<` / `=======` / `>>>>>>>`。
2. **禁止无关改动**：冲突 hunk 之外不要顺手重排或格式化，避免放大下一轮同步冲突。
3. **非冲突自动合并同样不可信**：Git 自动合并可能把上游调用私有补丁 API 的新文件静默合入，或产生重复声明/缺失 import；每轮必须跑全量 `dart analyze` + 语义审计（见 §7.2）。

---

## 4. 依赖策略（`oh-3.47.9-dev` 现状）

### 4.1 总体结构

- `dependencies`：以 PiliNara 上游依赖为基准，补充纯鸿蒙依赖（如 `os_type`、`app_links_ohos`、`battery_plus_ohos`、`connectivity_plus_ohos`、`permission_handler_ohos`、`wakelock_plus_ohos`、`screen_brightness_ohos`、`live_photo_maker` 等），同时 `file_picker` 指向本地桥接包 `packages/file_picker`。
- `dependency_overrides`：所有需要替换为鸿蒙 fork 或本地 hook shim 的包统一收敛于此，尽量减小上游 `dependencies` 的冲突面。
- `environment`：保持 `sdk: ">=3.13.0"`、`flutter: ">=3.47.7"`，`.fvmrc` 为 `3.47.7`（对应 `oh-3.47.9-dev` 自报版本）。

### 4.2 `packages/` 本地 shim（仅保留以下 2 个）

> 原 3.44.9 时代的 `packages/material_ui` 与 `packages/cupertino_ui` **已彻底移除**，现均通过 `dependency_overrides` 指向远程鸿蒙 git fork（`HelloZeroNick/material_ui#main` 与 `CPF-Flutter/flutter_packages#oh-3.47.7-dev`）。

| 本地包 | 作用 | 退出条件 |
| --- | --- | --- |
| `packages/cnativeapi` | 上游 `cnativeapi 0.5.10` 本地副本，仅修改 `hook/build.dart` 对 OpenHarmony 目标短路放行。`window_manager 0.6` / `nativeapi` / `tray_manager 0.8` 依赖它编译 C 库，上游 hook 遇 `ohos` 会 `throw UnsupportedError`，而 `flutter build hap` 强制执行 BuildHooks 会直接失败 | 上游 `cnativeapi` 原生支持 `ohos` 后删除 |
| `packages/file_picker` | 以标准 `file_picker` 包名桥接 `file_picker_ohos`（`gitcode.com/hellozeronick/fluttertpc_file_picker`），使业务代码统一写 `package:file_picker/file_picker.dart`，不再为鸿蒙改 import | `file_picker` 官方支持 `ohos` 后删除 |

### 4.3 关键 fork / override 清单

| 包 | 当前来源 | 备注 |
| --- | --- | --- |
| `media_kit` / `media_kit_video` / `media_kit_libs_ohos` 等 | `HelloZeroNick/media-kit` 分支 `support-pilinara` | **核心播放器 fork（1.2.3）**，API 差异详见 §6.1；`media_kit_native_event_loop` / Android / Windows 仍指向 `My-Responsitories/media-kit#version_1.2.5` |
| `material_ui` / `cupertino_ui` | `HelloZeroNick/material_ui#main`、`CPF-Flutter/flutter_packages#oh-3.47.7-dev` | 已替代旧本地 shim |
| `get` | `Starfallan/getx#dev` | 已对齐 PiliNara 上游 fork |
| `catcher_2` | `HelloZeroNick/catcher_2#dev` | 鸿蒙适配 fork |
| `chat_bottom_container` | `bggRGjQaUbCoE/flutter_chat_packages#dev` | 含 `data`/`currentPanelType` 参数 |
| `cached_network_image_ce` | `bggRGjQaUbCoE/flutter_cached_network_image_ce#develop` | 含 `gaplessPlayback` 参数 |
| `flutter_math_fork` | `CPF-Flutter/flutter_math_fork#br_v0.7.4_flutter3.35.7_ohos` | **Nara 独有**（见 §6.5） |
| `share_plus` | `CPF-Flutter/flutter_plus_plugins#br_share_plus-v10.1.1_ohos` | **旧 `Share.*` API**（见 §6.4） |
| `floating` | `qinshah/floating@3eefccb...` | 鸿蒙系统画中画 |
| `flutter_displaymode` | `HelloZeroNick/flutter_displaymode` | 鸿蒙屏幕刷新率调节 |
| `live_photo_maker` | `gitcode.com/hxa-flutter/live_photo_maker#main` | 鸿蒙实况图导出动态照片 |
| `clipboard` | `gitcode.com/flutter_ohos_plugin/flutter_clipboard#br_ohos_dev` | 鸿蒙复制图片等 |
| 其余平台插件 | `CPF-Flutter/*`、`openharmony-tpc/flutter_packages`、`hellozeronick/*` | `device_info_plus`、`flutter_inappwebview`、`video_player`、`url_launcher`、`path_provider`、`image_picker`、`image_cropper`、`shared_preferences`、`package_info_plus`、`audio_service`、`audio_session`、`native_device_orientation` 等 |

### 4.4 `pubspec.lock` 处理铁律（重要踩坑）

- **不要随意删除 `pubspec.lock` 重建！** 实测删掉 `pubspec.lock` 强制全量 `git fetch` 时：
  1. 容易触发 `openharmony-tpc/flutter_packages` 的远端引用锁冲突（`cannot lock ref 'refs/heads/br_camera-v0.11.0+2_ohos'`）导致 `flutter pub get` 直接失败；
  2. 会把已锁定的 `HelloZeroNick/media-kit`、`material_ui`、`flutter_inappwebview` 等远端分支 SHA 意外漂移到未验证版本。
- **正确做法**：
  - 本轮同步若 `pubspec.yaml` 依赖无增删变化，直接 `git checkout HEAD -- pubspec.lock` 恢复锁文件后再执行 `flutter pub get` 校验；
  - 若确实增删了少量依赖，先 `git checkout HEAD -- pubspec.lock` 再执行 `flutter pub get` 做增量更新，并检查 `git diff pubspec.lock` 确保未漂移无关 git 依赖 SHA。
- 若遇到 `video_player` git 依赖的 LFS 资源拉取失败，设置 `GIT_LFS_SKIP_SMUDGE=1` 后再执行 `flutter pub get`。

---

## 5. 鸿蒙适配层目录边界

以下路径属于鸿蒙平台适配层，同步上游时应保持 OURS 并在接口变动时同步适配：

```text
ohos/                                          # 整个 DevEco 工程
  entry/src/main/cpp/                          # libmpvcompat.so（API 20/musl 缺符号兼容）、libavremux.so（无损合成 MP4）
  entry/src/main/ets/common/AppRestart*.ets    # 显存看门狗（手机/平板/2in1）
  entry/src/main/ets/plugins/HarmonyChannel.ets
  entry/src/main/ets/window/DeviceForm.ets     # 设备形态与折叠状态判定
packages/cnativeapi/                           # cnativeapi build hook ohos 短路 shim
packages/file_picker/                          # file_picker -> file_picker_ohos 桥接 shim
lib/harmony_adapt/
  harmony_channel.dart                         # MethodChannel('harmonyChannel') 桥接
  continuation.dart                            # 跨设备接续（视频/直播/音频/专栏）
  shell_bars_observer.dart                     # 原生 HDS 顶/底栏路由与弹层三通道显隐
  appearance/appearance_sync.dart              # 深色模式/外观同步
  device/{device_form,horizontal_layout_mode}.dart
  download/{cache_export,cache_export_dialog}.dart
  orientation/{harmony_orientation,orientation_policy}.dart
  window/{content_fullscreen,system_bars,window_bridge,window_facts}.dart
lib/plugin/pl_player/models/{ohos_hdr_output,hdr_peak_nits}.dart
lib/plugin/pl_player/utils/player_rebuild_queue.dart
lib/pages/setting/widgets/hdr_settings_dialog.dart
lib/services/media_kit_state.dart              # libmpv 加载失败启动白屏兜底状态
lib/common/widgets/native_top_spacer.dart
lib/common/utils/status_bar_tap.dart
lib/plugin/pl_player/widgets/top_inset_padding.dart
lib/utils/{screenshot,image_memory_cleaner}.dart
.vscode/{tasks.json,build_env.dart}
.github/workflows/{pr-check-ohos.yml,release-ohos.yml}
```

> 注：早期文档中的 `lib/media_kit_adapt/` 已全部收敛回 `HelloZeroNick/media-kit#support-pilinara` fork，工作区不再保留该目录。另见 `docs/` 下各专题设计文档（`HDR.md`、`harmony-app-restart-watchdog.md`、`harmony-playback-state-store.md`、`inapp_pip_implementation.md` 等）。

---

## 6. 高频踩坑与长期差异清单

### 6.1 `media_kit`：`HelloZeroNick/media-kit#support-pilinara`（1.2.3）vs 上游 `Starfallan/media-kit#native`

本仓播放器依赖 `HelloZeroNick/media-kit#support-pilinara`（1.2.3），与上游 `Starfallan/media-kit#native` 存在以下**固定 API 差异**——每次合并上游涉及播放器或测试的代码时务必对照检查，切勿还原成上游写法：

| 上游 `Starfallan/media-kit#native` | 本仓 `HelloZeroNick/media-kit#support-pilinara`（1.2.3） | 本仓固定适配写法 |
| --- | --- | --- |
| `Player.current` | 无此 getter | 改用 `player.state.playlist.medias`（如 `_reopenCurrentMedia` 取 `medias.last`） |
| `PlayerStream.size`（`Stream<(int,int)>`） | 无 `size` 流；有 `width`/`height`/`videoParams` | `SimpleVideo` 已内置于 fork；直播间 `lib/pages/live_room/controller_mixin/size.dart` 改订阅 `stream.videoParams` 解析 `dw/dh` 与 `w/h` |
| `NativePlayer.getProperty(k)` 同步返回 `String` | 返回异步 **`Future<String>`** | `pl_player/controller.dart` 的 `_getNativePosition()` / `_updatePlaybackResume()` 改用 `async`/`.then(...)`（`.then` 可兼容单测 `SynchronousFuture` 同步执行） |
| `NativePlayer.mpv` / `player.ctx` / `commandWithResult` / `playbackRestart` | **全部不存在** | 上游 `51718b8c9` 新增的 `lib/utils/volume_boost.dart` 强依赖这些符号，必须**删除 `volume_boost.dart`**，保留 `lib/models/common/audio_normalization.dart` 中 `AudioNormalizationMixin.setVolumeCapped` 的 `alimiter` 实现（仅保留上游音量模式隔离与 UI 文案） |
| `Player.setProperty` 同步 / `setShader` 双参 | `player.platform!.maybeAsNativePlayer.setProperty(...)` | `setProperty` 经 `maybeAsNativePlayer` 调用；`setShader` 单参调用 |
| 副字幕 `setSecondarySubtitleTrack` & `SubtitleViewConfiguration` 4 参 | fork 已补齐 | 保留完整双语字幕实现 |
| 单测 FakePlayer（`test/audio_progress_sync_test.dart`、`test/player_resume_flow_test.dart`、`test/pip_lifecycle_cleanup_test.dart`、`test/sponsor_block_skip_test.dart`） | 1.2.3 需实现 `Player` + `NativePlayer`、`PlayerState.copyWith`、25 参 `PlayerStream` | 合并上游新增单测后需按 1.2.3 接口补齐 FakePlayer（另 `test/related_video_layout_test.dart` 去掉与 `material_ui` 冲突的 `RenderParagraph` 导入），并用 `dart analyze` 验证 `test/` 0 error |

### 6.2 上游私有 Flutter SDK 补丁与 Flutter 3.50+ 差异收敛（每轮必查）

即使已升级到 `oh-3.47.9-dev`（Dart `3.13.7`），上游 2.2.2 起已升至 Flutter `3.50.2`（Dart `>=3.14.0`）并仍对 Flutter SDK 维护私有补丁（`lib/scripts/*.patch`）。**本仓禁止修改 SDK**，每次合并后必须全仓 grep 并替换为标准 API 或保留 3.47.9 兼容实现：

| 上游私有补丁 / 3.50+ 依赖 API | 本仓等价替换 / 保留策略 | 备注 |
| --- | --- | --- |
| `MediaQuery.isPortraitOf(context)` | `MediaQuery.sizeOf(context).isPortrait` | 需 import `package:PiliPlus/utils/extension/size_ext.dart`（`width < 600 \|\| height >= width`） |
| `MediaQuery.shortestSideOf(context)` | `MediaQuery.sizeOf(context).shortestSide` | 15+ 文件高频出现，含自动合并文件 |
| `MediaQuery.isTabletOf(context)` | `MediaQuery.sizeOf(context).shortestSide >= 600` | — |
| `WidgetSpan(rawText: ...)` | 移除 `rawText` 参数 | — |
| `DynTabBar` | 删除 `dyn_tab_bar.dart`，沿用标准 `TabBar` | 同时删掉上游重新带入的 `lib/scripts/media_query.patch` |
| Flutter 3.50 控件副本（`ui.Hyphens` 等：`lib/common/widgets/flutter/{text,text_field,chat_list_view,live_list_view,popup_menu,vertical_tabs}`、`text_more/*`） | 保持 OURS `oh-3.47.9-dev` 版本，并保持 `text_ellipsis/*` 删除态 | 3.47.9 SDK 无 `ui.Hyphens` 等 3.50 API |
| `piliplus_share` / `extended_nested_scroll_view` 1 参 `pinnedHeaderSliverHeightBuilder` / `nativeapi 0.6.3` 的 `WindowScaleFactorChangedEvent` | `refresh_indicator.dart` 保留 `extended_nested_scroll_view/refresh.dart`；`member/view.dart` 与 `video/view.dart` 保持 0 参 `pinnedHeaderSliverHeightBuilder: ()`；`window_controller.dart` 移除 `WindowScaleFactorChangedEvent` 分支 | 本仓锁定 `extended_nested_scroll_view 6.2.1` 与 `nativeapi 0.5.10` |

### 6.3 每轮同步必须手工复核的 6 大高风险交叉点

1. **全屏布局编辑 × 鸿蒙方向与画中画**：
   - `lib/pages/video/widgets/header_control.dart`：`FullscreenLayoutEditor.supportsPip` 必须包含 `OS.isHarmony`；`headerWidgets[PlayerLayoutControl.pip]` 保留鸿蒙 `Floating().isPipAvailable`、后台音频互斥 SnackBar 与自由窗口 `PiPStatus.unavailable` 提示；`PlayerLayoutControl.pin` 守卫 `!OS.isHarmony`。
   - `lib/plugin/pl_player/controller.dart` & `lib/pages/video/view.dart`：`_scheduleAutoExitFullScreen`、`_onOrientationChanged` 及视频页自由窗口退全屏检测必须加 `!editingFullscreenLayout` 守卫，防止编辑布局切换横竖屏预览时误退全屏。
2. **主框架原生 HDS 顶栏 / 底栏 × 侧边栏互斥**：
   - `lib/pages/main/controller.dart`：保持 `_preferBottomNav` 冷启动初值 `false`、有效底栏变化触发 `_syncNativeTopBarActive()`、`useBottomNav` 与「横屏使用底部导航栏」开关及侧边栏联动。
   - `lib/pages/home/view.dart`：保留 `useNativeTopBar` 门控与 `customAppBar(theme)`；弹窗/选人面板等保留 `ShellBarsObserver.registerOverlay`。
3. **直播间 Mixin 拆分与鸿蒙接续**：
   - `lib/pages/live_room/controller.dart`：保留 `HarmonyChannel.holdContinuation`/`releaseContinuation`、`onlyAudio`/`autoplay` 参数、`_queryingLiveUrl` 防重入、`sourceOwner`、`disposeAfterPip()`。
   - `lib/pages/live_room/controller_mixin/size.dart`：改用 `stream.videoParams` 推断竖屏直播。
   - `lib/pages/live_room/view.dart`：保留鸿蒙 PiP `paused` 豁免与 `videoController != null` 空守卫。
4. **跨设备接续契约（`lib/harmony_adapt/continuation.dart`）**：
   - 上游一旦重构路由参数或页面类型（如 2.2.1 把专栏 `ArticleController.type` 从 `String` 改为 `ArticleType` 枚举），`dart analyze` 不一定能发现 JSON 序列化或 `Get.arguments` 键名不匹配，必须手工复核 `continuation.dart` 的状态采集与还原入口。
5. **播放器流错误恢复与 `media_kit` 事件时序**：
   - 正常播放途中 CDN 关闭空闲 Keep-Alive TCP 连接会触发 `tcp: ffurl_read returned ...` / `Stream ends prematurely`，但 mpv 已开启 `stream-lavf-o: reconnect=1`；**绝不能在收到错误时 0ms 无条件调 `refreshPlayer()`**，必须保留 3s 自愈观察期（`_streamRetryInitialDelay`）+ 进度停滞校验（`_shouldProceedWithStreamRecover`）。
   - `media_kit` 的 `open(play: true)` 联网前就会同步推 `stream.playing == true`，**绝不能在 `stream.playing` 里清零重试计数**，须在 `stream.position` 确认非缓冲推进满 `500ms` 后清零；`refreshPlayer()` 经 `_buildPlaybackMedia` 统一补齐 `httpHeaders`/`buffer`/`audioFilterExtras`/`vid`/`video-rotate` 并用 `_lastValidPosition` + `_isRefreshingPlayer` 防止 `stop(open: true)` 归零进度。
6. **被上游删除但鸿蒙仍引用的基础扩展**：
   - 如 `lib/utils/extension/context_ext.dart`（保留 OURS）。

### 6.4 `share_plus` 必须使用旧 `Share.*` 静态 API

鸿蒙 `dependency_overrides` 指向 `br_share_plus-v10.1.1_ohos`，该分支**没有 `SharePlus.instance` 和 `ShareParams`**，只有 `Share.share(...)` / `Share.shareXFiles(...)`。全仓 4 处调用点（`share_utils.dart`、`image_utils.dart`、`save_panel/view.dart`、`bili_download_entry_info.dart`）不得改回 `SharePlus.instance`。

### 6.5 `flutter_math_fork` 必须保留 override（Nara 独有）

由 `flutter_markdown_plus_latex` 间接引入，`PiliPlus` 无此依赖。pub 原版 0.7.4 缺少 `TargetPlatform.ohos` 穷举分支，**`dart analyze` 抓不到，只有 `flutter build hap` 时才报 `Target kernel_snapshot_program failed`**。必须保留 `dependency_overrides` 中指向 `CPF-Flutter/flutter_math_fork#br_v0.7.4_flutter3.35.7_ohos` 的条目。

### 6.6 `playerStatus` 是普通字段不是 `Rx`

`PlPlayerController.playerStatus` 为普通 `PlayerStatus` 字段，没有 `.value`。`pip_overlay_service.dart` / `live_pip_overlay_service.dart` 中监听播放状态必须用 `StreamBuilder<bool>` 订阅 `videoPlayerController?.stream.playing`，切勿写回 `Obx(() => ... playerStatus.value)`。

### 6.7 JNI / Android 绑定替身与 `tool/jnigen.dart`

`lib/utils/android/bindings.g.dart` 为无 JNI 空替身（`jni`/`jnigen` build hook 在鸿蒙不可用），`analysis_options.yaml` 已排除 `tool/jnigen.dart`。**不要**在同步上游时误把 `jni`/`jnigen` 加回 `pubspec.yaml` 或把 `bindings.g.dart` 覆盖回生成物（注意安卓侧 `DeviceUtils.sdkInt` 恒为 0 与系统字体枚举缺失为已知取舍）。

### 6.8 Windows 宿主机运行 `flutter test` 的已知限制

在 Windows 宿主机直接执行 `flutter test` 时，`packages/cnativeapi/hook/build.dart` 会触发 MSVC 编译 Windows 原生资产，在 Windows 10 SDK `10.0.19041.0` 环境下会因 `NOMINMAX` 导致系统头文件 `GdiplusTypes.h` 报 `error C3861: 'min'/'max'`。此为宿主机 Windows SDK 既有问题，**不影响鸿蒙 `flutter build hap`**（OpenHarmony 工具链已短路）。验证测试代码正确性以 `dart analyze`（覆盖 `test/`）+ `flutter build hap` 为准。

### 6.9 其它已知待整理项

- `lib/harmony_adapt/harmony_channel.dart` 中的 `static Future csy(value)` 为历史残留死代码（原生 `HarmonyChannel.ets` 无 handler，全仓无调用），后续可择机清理。
- `lib/utils/extension/scroll_controller_ext.dart` 回顶阈值以本仓现状为准。

---

## 7. 版本号更新与每轮验证清单

### 7.1 版本号更新约定

1. 修改 `.vscode/build_env.dart` 中的 `const versionName = '<ver>-ohos';`（应用内显示版本）。
2. 将 `pubspec.yaml` 顶部 `version:` 主版本号更新为 `<ver>`，然后执行：
   ```powershell
   dart .vscode/build_env.dart
   ```
   脚本会自动把 `pubspec.yaml` 的 build number 更新为当前 `HEAD` 提交数并生成 `.vscode/env.json`（`.vscode/env.json` 不入库）。

### 7.2 必跑 6 步验收（不建议直接依赖旧脚本）

> ⚠️ `tool_merge/verify.ps1` 与 `tool_merge/RESOLUTION_POLICY_v*.md` 仍停留在早期 `3.44.9` 基线（硬编码校验已删除的 `packages/material_ui`、`lib/media_kit_adapt` 与 `sdk >=3.12.2`），升级脚本前以下列 6 步为准：

```powershell
# 1) 确认无未合并文件与冲突标记（均必须为空）
git diff --name-only --diff-filter=U
git grep -n -E '^(<<<<<<<|=======$|>>>>>>>)' -- lib/ ohos/ packages/ test/ pubspec.yaml

# 2) 禁用 / 私有补丁 API 全仓清零检查（均必须为 0 命中）
git grep -n -E 'MediaQuery\.(isPortraitOf|shortestSideOf|isTabletOf)' -- lib/ test/
git grep -n -E 'SharePlus\.instance|ShareParams' -- lib/
git grep -n -E 'WidgetSpan\([^)]*rawText:' -- lib/
git grep -n 'playerStatus\.value' -- lib/

# 3) 鸿蒙关键词删减审计（逐条核对删掉的每一行，确认仅为迁移而非误删）
git diff -U0 HEAD -- lib/ ohos/ packages/ |
  Select-String -Pattern '^-.*(OS\.isHarmony|HarmonyChannel|OhosHdrOutput|Floating\(|ShellBarsObserver|useNativeTabs|useNativeTopBar|OrientationPolicy|WindowFacts|editingFullscreenLayout)'

# 4) 全量静态分析（覆盖 lib/ 与 test/，要求 0 error）
dart analyze --no-fatal-warnings

# 5) 鸿蒙完整打包验证（捕获 analyze 查不到的编译期错误，如 TargetPlatform.ohos 穷举与 BuildHooks）
flutter build hap --dart-define-from-file=.vscode/env.json

# 6) 文档同步复核（每次跟进上游同步必检）
#    - 检查 AGENT.md：§1.2 同步基线、§4 依赖清单、§6 差异与踩坑、§8 历史里程碑是否需要更新
#    - 检查 README.md 与 README.en.md：上游基线、构建环境/SDK 说明与功能清单是否需要同步更新
```

### 7.3 PowerShell 5.1 避坑提示

- Windows PowerShell 5.1 **不支持 `&&` / `||`**，改用 `;` 并检查 `$LASTEXITCODE`；
- `Select-String -Pattern '^<<<<<<<' -SimpleMatch` 永远匹配不到（`-SimpleMatch` 下 `^` 是字面量）；
- `[regex]::Replace(input, pattern, replacement, 1)` 中第 4 参数是 `RegexOptions`（`1` = `IgnoreCase`）而**不是**替换次数 `count`（替换一次需用 `([regex]$pattern).Replace($text, $repl, 1)`）；
- 暂存前务必用 `git status -sb` 确认 `.vscode/settings.json`、`ohos/build-profile.json5`、`.vscode/env.json` 均未被暂存，且无增删鸿蒙插件时不要误暂存 `GeneratedPluginRegistrant.ets`。

---

## 8. 历史同步里程碑

| 本仓版本 | 上游基线 | Flutter OHOS SDK | 关键变更 |
| --- | --- | --- | --- |
| `2.1.5.1-Pearl-ohos` | 初版移植（merge-base `32538c4d7`） | `3.44.9`（Dart 3.12.2） | 首次将 PiliPlus `ohos` 适配层合入 PiliNara，补 `flutter_math_fork`、`share_plus` 降级与 HDR 体系 |
| `2.6.2-ohos`（PR #7） | `a80c655ac`（`2.6.2 -[Aha]`） | **`oh-3.47.9-dev`**（Dart 3.13） | 升级至 Flutter 3.47.9 鸿蒙分支，移除 `3.44.9` 降级，引入 `packages/cnativeapi` & `packages/file_picker`，随后 `material_ui`/`cupertino_ui` 迁至远程 git fork，并引入智感旋转与设备形态方向策略 |
| `2.2.1-ohos`（PR #16，`b0eaa1ff6`） | `5b5fd2004`（`2.2.1 -[Tsaritsa]`） | `oh-3.47.9-dev` | 跟进 55 个上游提交（全屏布局编辑、双栏比例、弹幕规则即时生效、粉丝勋章、多账号续播等）；保留 `AudioNormalizationMixin.setVolumeCapped` 并移除不兼容的 `volume_boost.dart`；修复流空闲断连误重载、弹幕合并小窗丢失、看门狗扩展平板/2in1 与专栏选词 |
| `2.2.2-ohos`（`sync-2.2.2`） | `661ebe469`（`2.2.2 -[Anastasya]`） | `oh-3.47.9-dev` | 跟进 58 个上游提交：修复非标端口残留与 `/v1/resource` MCDN 换源失败（含 `*.edge.mountaintoys.cn` 子域名与 `VideoUtils.openFailureHint()` 接入弱网恢复提示，解决 #22）、弹幕合并共享 Worker 与两阶段发射（保留 `DanmakuControllerPool` 与 `DanmakuMergeCancelled`）、应用内小窗生命周期与缩放修复、双指双击开关弹幕、SponsorBlock ReBSB 节点选择器与 AIGC 标签、AI 多P上下文与可搜索虚拟化选择器、HTTP/2 `http/1.1` 回退等；跳过上游 Flutter 3.50.2 控件与依赖升级，保持 `oh-3.47.9-dev` 与锁定依赖零漂移 |
