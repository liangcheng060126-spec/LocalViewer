# LocalViewer 1.14.25.2 核查与交付记录

日期：2026-12-24（Asia/Shanghai）。本版为本地定制构建；不创建或修改 GitHub Release。

## 上游与原生兼容边界

- 已执行 `git fetch origin --tags`，并独立读取 GitHub API 的 `releases/latest` 与 `commits/main`。
- 最新正式版仍为 `1.14.25`，tag 提交 `aa36b1dd8f7c3255e4d4e0802522a24b6f273dc5`。
- `origin/main` 为 `fe61fc962b3505907a9ebb16da7995724922d021`，正式版之后三个提交未变。
- 合入 `4cb786ab93ac8e4ac48b8f8fa4e59f0d65833402` 的三个 Kotlin 文件：网络播放错误后有界重试，最长三分钟；播放成功、切换媒体和结束时复位。保留本地 `.gitignore`，未带入该提交的忽略规则修改。
- 未合入 `489408ff2`、`fe61fc962`：它们修改 HDR C++/JNI 参数、tone controls 长度及相互依赖代码，不可配用旧 `.so`。
- 本机有 NDK `28.2.13676358`，但没有 SDK CMake 和可用 Cargo；未安装额外原生工具链。
- `native-prebuilt.json` 保持 1.14.25；三架构 `libehviewer.so` 与 Media3 `libffmpegJNI.so` 共六份 SHA-256 均与清单一致。`HdrConvert.kt`、`hdr_convert.cpp`、`hdr_encode.h`、`hdr_stubs.cpp` 与 1.14.25 tag 无差异。交付 ARM64 APK 内两份库摘要也一致。

## 本轮修复

1. 未设置 `reader_double_tap_action` 时恢复为关闭，避免上游“默认双击切换文件”改变定制版即时点按行为；保留用户显式保存的动作。
2. `ReaderAutoTurnHost` 只在连翻中启用父容器的备用双击停止识别，避免闲置父容器接收普通快速点按。
3. 连翻容器接管长按时，通过局部所有权标记抑制子图片阅读器的长按菜单回调。真机曾出现“连翻浮条与图片菜单同时打开，停止点按被菜单接收”，已修复并重建重测。浮条 `⋯` 仍可打开图片菜单；长按放大启用时保留自身手势。
4. 定制更新附件必须与 release tag 的完整版本号一致，并匹配 default 渠道与 ABI，避免新 release 中误选旧版附件。新增对应负例单测。仓库继续固定为 `liangcheng060126-spec/LocalViewer`。

## 定制功能审查

比对了历史 `local-custom-archive`、检查点 `29b70eab1`、上一版 `988534daa` 和当前阅读增强说明；未做无关重构。

| 范围 | 本轮结论 |
| --- | --- |
| 即时单击、快速点按不误跳文件 | 修复默认双击动作及闲置父识别器；单击前进、反向操作和快速点按后原文件标题实测；未做毫秒级延迟计时或所有转场下逐次点按计数验收 |
| 长按连翻、松手续播、双击/×停止 | 修复长按菜单冲突；最终包松手续播、双击/×停止后页面稳定实测通过，普通点按和连翻态各自验证 |
| 调速、锁速、复位、速度记忆、浮条 | 上滑 1.77×、下滑减速、保存速度后再次长按恢复、非零速度点 1× 复位、三秒收起/展开实测通过；轴锁与边界由 ReaderTurnSpeedTest 覆盖 |
| 长按左右滑切换模式 | 图片滚动/翻页、小说按行/按页均实测；短横移不切模式，长横移切换并持久化 |
| 图片/小说独立模式记忆 | 两类分别在两个 QA 文件、冷启动和交叉切换中验证，通过 |
| 横屏、双页、RTL、缩放、长按放大 | LTR 横屏双页、RTL 双页顺序及左侧前进、双页连翻停止、双指缩放、1.6× 长按放大及松手复原通过；未穷举所有组合 |
| 小说目录、章节、进度、侧滑避让 | 中段左缘打开目录，选择 Chapter 5，章节内翻页后冷启动保持位置；中段之外侧滑返回 MainActivity，通过 |
| 本地/MediaStore/SMB/WebDAV 回收站 | 静态检查共享文件菜单和能力边界，22+3+14 项回收站单测通过；未对真实用户文件执行移入/恢复，四来源真实入口和权限矩阵未完整实测 |
| 更新器隔离 | 固定仓库；完整版本、附件 tag、渠道和 ABI 静态审查及 5 项单测通过；没有发布新 Release 来实测自动更新下载 |
| 生命周期 | Home 后返回、冷启动均不自行连翻；ON_PAUSE/销毁清理静态检查。锁屏往返未实测 |
| 原生 JNI | 保持正式 tag 接口和匹配原生库，未混入未发布 ABI；普通 SDR 图片实测，真实 HDR 未实测 |
| 版本与资源 | 1.14.25.2 / 54；构建字段已核对；应用资源及公共 1,476 字符串未发现占位符不一致；五个连翻文案在基础语言和简中齐全，其余十个语言目录按 Android 规则回退，未声称全部已翻译 |

## 构建产物与来源

- 包名：`moe.tarsin.localviewer.debug`，保持原调试签名系列，release 优化且 `debuggable=false`。
- 版本：`1.14.25.2`，versionCode `54`；minSdk `31` / targetSdk `37`；仅 `arm64-v8a`。
- 构建源提交：`59065f3ded3664ef108f4b40d0797a8d37c6ac23`；最终 release 构建开始时工作区干净。
- APK `COMMIT_SHA` 为 `59065f3`；`UPSTREAM_VERSION_NAME=1.14.25`、`RAW_VERSION_NAME=1.14.25.2`、`RELEASE_CHANNEL=default`，`REPO_NAME` 指向定制仓库。其后提交仅补交付文档和摘要，不重新伪称 APK 对应文档提交。
- 构建命令：`./gradlew.bat :app:assembleDefaultLocalRelease -PlocalAbis=arm64-v8a -Prelease --no-daemon`；最终构建通过，耗时 1m 49s。
- 仓库产物：`app/build/outputs/apk/default/localRelease/app-default-arm64-v8a-localRelease.apk`。
- 交付副本：`E:/GPT/LocalViewer-validation-1.14.25.2/LocalViewer-1.14.25.2-arm64-v8a.apk`。
- 大小：`36,928,113` 字节。
- SHA-256：`990bd1fd61e2dbba9e81497c686b8b37e9ec7d86d1c6eed16b62dee77ba01524`。
- `zipalign -c -P 16 -v 4` 与 `apksigner verify` 通过。
- 新旧 APK 签名证书 SHA-256 相同：`b6427c21fea6a589b3408463e657463d289346c0fe2fddf591bb9819b4c0c473`。

## 自动化结果

最终源码执行 `:app:compileDefaultDebugKotlin` 通过。定向测试在最终源码上重跑：

| 测试类 | 项数 | 失败 | 跳过 |
| --- | ---: | ---: | ---: |
| ReleaseVersionTest | 5 | 0 | 0 |
| ReaderTurnSpeedTest | 10 | 0 | 0 |
| FastTapPairTest | 5 | 0 | 0 |
| PressHoldZoomTest | 3 | 0 | 0 |
| NetworkPlaybackRetryTest | 2 | 0 | 0 |
| TrashFilesTest | 22 | 0 | 0 |
| SmbTrashPathsTest | 3 | 0 | 0 |
| WebDavTrashTest | 14 | 0 | 0 |
| DualPageSpreadTest | 11 | 0 | 0 |
| 合计 | 75 | 0 | 0 |

最终源码完整 `:app:testDefaultDebugUnitTest`：`1,527` 项，`1,475` 通过、`23` 失败、`29` 跳过；**全量任务失败，不能报作通过**。

- 18 项为 JVM 中 Android/native/初始化依赖问题，包括 `android.app.ActivityThread` 缺失、Settings/HdrConvertCache 等初始化失败和原生文件路径依赖。
- 5 项为断言失败，不能简单归入环境限制：CoverPathFetcher 的 HEIC 策略、StillExport 的 `_gainmap` 命名、FolderSelectState 的两个队列断言、SlideshowMotionDurationScale 的 5×/3× 差异。相关测试和实现未在本轮修改，上一版记录也为 23 项失败；本轮没有单独在旧提交重新运行 A/B，保留为未解决的既有测试问题。
- 网络重试的两项单测覆盖错误分类，不能当作真实断网三分钟计时验证。
- 宿主原始结果位于 `E:/GPT/LocalViewer-validation-1.14.25.2/full-test-results-delivery` 和 `targeted-results-delivery`；最终全量汇总为 `full-tests-delivery-summary.json`，定向汇总为 `targeted-tests-delivery-summary.json`。

## 一加真机与恢复

- 仅操作 OnePlus PKX110（`3B15B100Z1H00000`）；全部 ADB 调用显式指定该序列号，没有对 vivo 执行 ADB 操作。
- 原设备版本 `1.14.25.1 / 53`；最终以 `adb -s 3B15B100Z1H00000 install -r` 覆盖为 `1.14.25.2 / 54`，未卸载、未清数据。
- `firstInstallTime` 安装前后均为 `2026-11-05 22:45:36`。回读设备 `base.apk` 的 SHA-256 与交付 APK 一致。
- 最终冷启动页面保持稳定；崩溃缓冲中未见本包 FATAL EXCEPTION、UnsatisfiedLinkError。缓冲中存在其他应用的早期崩溃，未误计为本包故障，也未声称全机无崩溃。
- 设置、高级设置、导出/导入入口以及导出选择对话框已实测打开；取消后退出，未实际导出、导入、恢复或覆盖备份数据。
- 测试前备份原 DataStore 及三个 SharedPreferences 文件；测试后强停本包，四文件与原始备份逐字节一致。原 DataStore 674 字节，SHA-256 恢复为 `e677a7135238e3bc113b2655ed21f21b7f8927c41ecef8a02379cfa29c23ba82`。
- 旋转逐项恢复：`accelerometer_rotation=1`、`user_rotation=0`。恢复后保持本包停止，避免再次启动改写原偏好。临时多指输入 DEX 已从设备移除。
- 真实视频/音乐、SMB/WebDAV、HDR、网络中断三分钟重试和真实回收站写入：**条件跳过**，未接触用户真实媒体或远端文件来补数字。锁屏往返、精确点按时延和所有阅读/转场/缩放组合：**未实测**。

真机证据只保留在仓库外 `E:/GPT/LocalViewer-validation-1.14.25.2/`：`device-validation-summary.json`、`restoration-final.json`、截图、UI XML、安装/构建/校验日志。原始 extra 脚本曾因 `dumpsys window windows` 不含 focus 字段误报最后一个返回断言；改用 `dumpsys window` 重测后明确由 PdfReaderActivity 返回 MainActivity，见 `back-regression.json` 与截图 57/58，未把该脚本错误算成产品问题。

## Git 交付约束

只在 `local-custom` 提交并推送 `public local-custom`，不推送 `origin`，不用 force，不改 `main` 或 `local-custom-archive`，不创建或修改 GitHub Release。APK、截图、偏好备份、原始日志和密钥不纳入本轮提交；推送后的远端 SHA 与工作区状态另在交付报告核验。
