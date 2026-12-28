# LocalViewer 阅读增强版 1.14.28.1 / 55

2026-12-29。本轮在 `local-custom` 完成正式版同步、审计修复、构建和一加 PKX110 覆盖安装验证。**未推送 `public` / `origin`，未创建或修改 GitHub Release，未改动 `main` / `local-custom-archive`。**

## 1. 同步与修复

- 起点：`1c69f4fd9fe4d396f5268e6f67f106c203b077dc`（1.14.25.2 / 54）。
- 唯一合并目标：正式 tag `1.14.28`，`366e3ad8db54e4e9573f6d66cfb055923c9db5e9`。
- 源码合并提交：`58e0818cddecc01324e4b15b8d4e82adee8c6818`，两个父提交分别为上述起点和正式 tag。构建开始时工作区干净。
- 1.14.25 到 1.14.28 共 134 个上游提交，包含 Plex / Emby / Jellyfin / Navidrome / OPDS、ComicInfo 系列与章节、图库排序、备用服务器地址及 FFmpeg 9.1 等上游更新。
- 未合入 `5f4edc7dd1`、`3550e4372e`、`fab09d83d3`，未移植旧 forced-update 的 `489408ff21` / `fe61fc962b`。五项均不是本轮 HEAD 的祖先。

三处文本冲突已解决：`.gitignore` 保留双方并集；中文定制 README 保留定制下载、包名、四段版本更新规则、Windows 构建和 GPL 致谢；`README.upstream.md` 与正式 tag README 原文逐字节一致。已删除的上游签名文件保持删除，密钥未重新纳入 Git。

Gradle 保留 `rebuildNative=false`、`localAbis`、本地签名、预编译库保留策略和 `localRelease` 的 `.debug` 后缀 / `isDebuggable=false`，补齐 Media3 HLS 和 OkHttp 数据源。版本为 1.14.28.1 / 55，上游版本为 1.14.28；snapshot 名为 1.14.28.1-SNAPSHOT。

**只读目录修复：**从 `source.isCatalog` 派生独立的文件修改能力，覆盖 WebDAV 浏览器九个菜单构造点，包括文件、文件夹、图库、压缩包与特殊列表。`BrowseItemOverflow` 的删除、恢复、清空回收站共同使用受能力限制的修改来源；`FolderPick` 保留该能力，混合多选仅提交可修改项。读取、下载、另存和 `uploadSource` 保持可用。后端 `WebDavClient.absoluteUrl` 的只读校验保留。

修正已有 Size 文件夹排序被显示为名称的问题：显示大小、不误选名称，并在切换回名称时使用正确方向。未向上游阅读菜单额外增加 Size 排序选项。

八个自动合并文件的语义检查完成：

- `Settings.kt`：双击默认 OFF、定制偏好、两处 `remember(this)`、22 / 21 主题默认值、彩色暗色主题和默认自动去隔行保留。
- `ReaderScreen.kt`：`manualAutoTurn`、加载器生命周期和手动连翻互斥保留；排序、设置参数和加载器重建兼容。
- `NetworkPlaybackRetry.kt`、`VideoPlayerActivity.kt`、`MusicPlayer.kt` 与正式 tag 内容完全一致，无重复重试执行器。
- 基础和简中字符串分别 1,547 / 1,502 项，重复键均为 0，五个连翻文案完整，公共键占位符无不一致。
- Java 25、Ktor 3.6.3、Media3 1.11.0 及两项新依赖已核对。

## 2. 官方 APK 与原生库

官方附件为 `zmz125000/LocalViewer` 正式 1.14.28 的 `LocalViewer-1.14.28-default-universal.apk`，73,511,505 字节；SHA-256 与 GitHub Release API 的 `digest` 一致：

```text
ca4616714232e579b33fd5574c9f03809f005e86556fbde9af9892eef5d2e3f2
```

以下六份库均提取自该已校验官方附件，已更新 `native-prebuilt.json` 和对应预编译文件。

| ABI | 库 | 官方附件内 SHA-256 |
| --- | --- | --- |
| arm64-v8a | libehviewer.so | `23fc84171dd3ed6ae24a27df191c6a5a5a98d953be50cca850436547a3103901` |
| armeabi-v7a | libehviewer.so | `7b4c6d4551edd2fff311f42d9442fe66fbe02edd291fb446d2c0ddf4743623d2` |
| x86_64 | libehviewer.so | `a1e82fc0b1c09c7e153bf8f378ac3508adde14a9c2b565c4cc7bf2e4b45b1542` |
| arm64-v8a | libffmpegJNI.so | `118b74243136d8813edbb40ccb81e8e2373dcd04eeea42f2c23d6acd36830c85` |
| armeabi-v7a | libffmpegJNI.so | `e0ad86d9d31583787bb596f4b1cfbc302a3b95a74946321cbad550a3db5305d1` |
| x86_64 | libffmpegJNI.so | `56aaeb165588ae17dd28f099927d7d701090cc5013417b351c9b3605e1f45170` |

**FFmpeg 的 tag 文件摘要与 APK 文件摘要不同，已查明区别。** 下表为 tag 原始 Git 对象：

| ABI | tag 原始 SHA-256 |
| --- | --- |
| arm64-v8a | `67fdb5427209693440b4fe0ea855b338d27331c5f6a9eaee8157d04fb39072c0` |
| armeabi-v7a | `9d7f320ef7984f9ddae4c7619731bc8c769b158573342efadba0358919e254e9` |
| x86_64 | `32db4368ebdcafae135cae76889065e6f58121006ccd0cb026cfd7468b4c88ac` |

三个 ABI 的官方发布库均去掉了非加载符号信息；与 tag 比较的全部 `SHF_ALLOC` 段逐字节一致，包括代码、常量、动态符号和重定位数据。清单记录实际交付的官方 APK 内摘要，不把未去符号的 tag 摘要混作打包摘要。

本轮官方 `libehviewer.so` 完整摘要也与旧版不同，采用正式附件对应版本。`app/src/main/cpp` / Rust 源码在两个正式基线间无差异，三架构 JNI 导出集合分别为 149 / 141 / 149 项且与旧版一致，ELF 架构一致；未将差异未经核实地当成相同二进制。

真机播放自建 MPEG-2 + TrueHD 测试片时，APK 映射偏移确认两份 ARM64 库已加载，原生线程回溯包含 `base.apk!libffmpegJNI.so`。seek 后未见 `UnsatisfiedLinkError` 或缺失 JNI 实现。

## 3. 构建、单测与交付 APK

Windows 使用 JDK 25、现有 Android SDK 37 和预编译 JNI。

```powershell
.\gradlew.bat :app:compileDefaultDebugKotlin -PrebuildNative=false -PlocalAbis=arm64-v8a --no-daemon
.\gradlew.bat :app:testDefaultDebugUnitTest -PrebuildNative=false -PlocalAbis=arm64-v8a --no-daemon
.\gradlew.bat :app:assembleDefaultLocalRelease -PlocalAbis=arm64-v8a -PrebuildNative=false -Prelease --no-daemon
```

- 首次在线编译通过，5m 15s。
- 定向 38 类、264 项全部通过，包括原九类定制回归、题定新功能测试、Plex / Server 匹配测试和新增只读目录测试。
- 新增 `CatalogFileOperationsTest` 四项，覆盖普通 WebDAV、五类目录、多种菜单类型、显式压缩包删除来源及混合选择，确认导出不受只读限制。
- `NetworkPlaybackRetryTest` 从两项补至四项，增加包装的 `MediaServerHttpError` 排除和 HTTP 5xx 分类。
- Release 构建通过，6m 21s；随后对同一 ARM64 Release 任务执行 `--offline`，21s 通过，APK 未改变。未调用会把本轮日志与 APK 复制到仓库根目录的旧脚本路径。

| 全量单测 | 总数 | 通过 | 失败 | 跳过 |
| --- | ---: | ---: | ---: | ---: |
| 1.14.25.2 保存的基线 | 1,527 | 1,475 | 23 | 29 |
| 本轮最终源码 | 1,664 | 1,612 | 23 | 29 |

**全量 Gradle 测试任务仍然失败，不能称为全绿。** 23 个失败的类名和方法名与基线逐项相同；新增失败 0，消失失败 0。137 项新增测试均通过。18 项既有 Android / native / 初始化依赖问题和 5 项既有断言问题未在本轮扩大范围修复。后者包括 CoverPathFetcher HEIC 策略、StillExport `_gainmap` 命名、两项 FolderSelect 队列断言和 Slideshow 5× / 3× 时长差异。比较依据是上一轮保存的逐项 XML / JSON，未另行重建旧 APK 做同环境 A/B。

最终 APK：

- 文件名：`LocalViewer-1.14.28.1-arm64-v8a.apk`，没有 `-local-`。
- 交付位置：`E:/GPT/LocalViewer-validation-1.14.28.1/LocalViewer-1.14.28.1-arm64-v8a.apk`。
- 大小：38,087,856 字节。
- SHA-256：`a7b89cdd1c7576648eb0708789a078c55dd36dcdf30b6cdeee2df1455a478b1d`。
- 证书 SHA-256：`b6427c21fea6a589b3408463e657463d289346c0fe2fddf591bb9819b4c0c473`，与已装旧版一致。
- `verification/verify-apk.py`、`zipalign -c -P 16 -v 4`、`apksigner verify --verbose --print-certs` 均通过。
- BuildConfig：`APPLICATION_ID=moe.tarsin.localviewer.debug`、`BUILD_TYPE=localRelease`、`VERSION_CODE=55`、`VERSION_NAME=1.14.28.1`、`UPSTREAM_VERSION_NAME=1.14.28`、`REPO_NAME=liangcheng060126-spec/LocalViewer`、`RELEASE_CHANNEL=default`、`SNAPSHOT=false`、`COMMIT_SHA=58e0818`、`DEBUG=false`。

APK 对应前述源码合并提交。后续文档提交只补验证说明、能力边界说明和摘要文件，不把 APK 伪称为从文档提交构建。

## 4. 一加 PKX110 实测与恢复

设备仅为 OnePlus PKX110，ADB 序列号 `3B15B100Z1H00000`。所有 ADB 命令均显式指定该序列号。按约定使用 `adb -s 3B15B100Z1H00000 install -r`，未卸载、未清数据，未操作 vivo。

| 验收项 | 本轮实测范围及结论 |
| --- | --- |
| 覆盖升级 | 1.14.25.2 / 54 → 1.14.28.1 / 55 成功；`firstInstallTime` 均为 `2026-11-05 22:45:36`；回读设备 base.apk 与交付包 SHA-256 相同 |
| Room 10 → 11 | 安装前完整数据库快照已备份；迁移后原来源、根目录、历史和进度业务行核对保留；三个数据库完整性均为 `ok` |
| 默认点击 | 单击翻页、反向翻页、快速点按保持原文件通过；未做毫秒级延迟测量或所有快速点按逐次计数 |
| 连翻与菜单 | 长按、松手续播、抑制原长按菜单、双击 / `×` 停止、`⋯` 打开当前页菜单通过 |
| 调速 | 上滑加速、下滑减速、先纵向后大横移不切模式、速度记忆、非零 `1×` 复位、3 秒收起 / 展开通过 |
| 独立模式 | 两图片、两小说、冷启动与交叉切换的独立模式记忆通过；速度仍按原设计共用 |
| 横屏与缩放 | LTR / RTL 横屏、双页、双指缩放、1.6× 长按放大及松手恢复完成；未穷举所有组合 |
| 小说 | 左缘中段目录、明确选择 Chapter 5、章节内翻页、正常返回后冷启动恢复、目录定位，以及右缘 / 左缘中段外 / 系统返回键退出通过 |
| 图库排序 | 直接点第三张进入 3/8、名称降序 `-1` / 升序 `1`、日期排序 `-2` 持久化、按数字页码重载和 Home 返回完成；Size 显示修复经静态和相关单测核验，锁定 Size 的真机菜单未测；连翻中重排与快速退出交错未完整实测 |
| ComicInfo | 正常系列识别作者与三章；显式进入第二章、页码进度及冷启动恢复最后章节通过；缺失与异常 XML 样本可打开，未崩溃 |
| 本地回收站 | 原 SAF 授权目录内自建 71 字节文本文件，真实移入 `.trash`、恢复、内容 SHA-256 核对通过 |
| 纯 MediaStore 边界 | 在已有图片 / 视频权限内临时切到媒体模式，实测保留读取 / 另存，无回收站入口；原目录访问模式已恢复。**未实现也未声称完成纯 MediaStore 移入 / 恢复。** 媒体文件夹入口另请求音频权限时取消，未扩大运行时权限 |
| FFmpeg / 视频 | 自建短 MPEG-2 + TrueHD 片正常播放；seek、双指暂停 / 恢复、双指下滑 PiP 完成；映射与回溯确认 FFmpeg 原生库参与；没有 JNI 缺失异常 |
| 音乐与阅读器 | 自建 WavPack / FLAC 播放、浏览页卡片完成；阅读器内 AudioPlaybackConfiguration 为本包 `state:started`。上游明确隐藏阅读器内的主 MiniPlayer，实测符合该行为，**不把主卡片可见共存记作通过**；未新增浮层 |
| 设置与备份 | 设置、隐私、高级页、备份内容选择和导入文件选择器打开 / 取消通过；未导出、导入或恢复用户备份；安全选择框的截图保护保留 |
| 更新器 | 固定定制仓库、四段版本、附件版本 / 渠道 / ABI 选择静态核验及 ReleaseVersionTest 五项通过；未创建 Release 做在线升级下载 |
| 稳定性 | 已采集本包日志和退出记录未见 FATAL EXCEPTION、ANR、UnsatisfiedLinkError 或 Room migration 异常；主动 force-stop 按 USER REQUESTED 识别 |

**未实测 / 条件跳过：**专用 SMB / WebDAV 写操作、Plex / Emby / Jellyfin / Navidrome / OPDS 服务联调、真实 180 秒断网计时、HDR / 隔行 / DVD 专用样本、视频切集、锁屏往返，以及前表列出的排序 / 并发组合。相关 JVM 测试或静态检查不冒充这些真实业务通过。

小说进度的冷启动验收采用正常返回完成后等待 0.8 秒再强停。早期立即强停试跑曾在返回尚未完成时退回章节起点；未对旧 APK 同条件 A/B，不承诺异常强杀时最新一页已持久化。早期坐标脚本将 Chapter 3 当作 Chapter 5，以及重复标题误选，均已改为明确目录行定位，由最终 `novel-regression` 补充证据替代，原始失败日志保留。

收尾恢复与清理：

- 原 DataStore 和三个 SharedPreferences 逐字节恢复，文件集合、大小、SHA-256、模式、UID / GID 全部与安装前一致。
- DataStore：674 字节，`e677a7135238e3bc113b2655ed21f21b7f8927c41ecef8a02379cfa29c23ba82`，模式 0600，UID / GID 10509；三个 XML 模式 0660、UID / GID 10509。
- 旋转恢复：`accelerometer_rotation=1`、`user_rotation=0`；媒体音量恢复原 150 / 160；运行时权限及标志与安装前一致。
- 清理自建 QA 文件、41 个仅属于 QA 子树的 MediaStore 索引项和所有本轮临时 DEX / 偏好上传 / 恢复工具。
- 根据唯一 QA 路径标记和安装前 41 个 GID 保护集合，仅清理本轮 18 个图库记录、17 个历史项、9 个进度项；未改动原有业务行。清理使用最新测试后 v26 历史库副本，校验事务、外键、结构和版本后写回当前历史库；**未回写旧 v10 本地书库，迁移后的 v11 一直保留**。FTS 物理段目录在正常插入 / 删除后自动重组，逻辑记录保留。
- 早期 root Java 清理辅助进程被系统终止，未据此误报应用崩溃；采用上述当前快照保护清理后重新完成完整性、原业务行和冷启动核验。
- 最后一次正常冷启动检查完成后强停应用，再恢复偏好；结束保持应用停止，避免再次启动改写已恢复文件。

全部证据仅在仓库外 `E:/GPT/LocalViewer-validation-1.14.28.1/`：`native-audit.json`、`ffmpeg-tag-vs-official.json`、`static-audit.json`、`targeted-summary.json`、`full-summary.json`、`full-baseline-comparison.json`、各场景脚本与截图、`install-summary.json`、`native-runtime.json`、`databases-final-comparison.json`、`qa-record-cleanup.json`、`restoration-final.json` 和 `device-final-audit.json`。早期验证脚本异常与最后补充实测分别保留，不声称全部历史脚本一次通过。

## 5. 本地 Git 交付

仅 `local-custom` 前进。源码合并提交为 `58e0818cddecc01324e4b15b8d4e82adee8c6818`，本说明和摘要随后以本地文档提交交付。APK、截图、偏好 / 数据库备份、日志、临时工具及密钥未纳入提交；本轮仅六份经核验的预编译库作为既有受跟踪文件更新。

最终检查：无冲突标记，`git diff --check` 通过；远程引用与受保护分支对照安装前快照不变。此次没有 push 或发布动作。
