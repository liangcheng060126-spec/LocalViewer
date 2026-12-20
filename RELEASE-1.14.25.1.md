# LocalViewer 1.14.25.1 适配记录

状态：本地构建、覆盖安装和真机回归完成；未推送 GitHub 或公开发布。

## 基线与构建

- 上游仓库：`https://github.com/zmz125000/LocalViewer.git`
- 上游 tag：`1.14.25`，提交 `aa36b1dd8f7c3255e4d4e0802522a24b6f273dc5`。
- 本地定制检查点：`29b70ea`；原有 1.14.19.1 暂存差异先导出到 `E:/GPT/LocalViewer-custom-1.14.19.1-premerge.patch`，未丢弃。
- 定制版本：`1.14.25.1`，versionCode `53`，包名 `moe.tarsin.localviewer.debug`。
- 更新检查固定指向 `liangcheng060126-spec/LocalViewer`，并继续按完整版本号、渠道和 ABI 过滤 APK。
- `native-prebuilt.json` 已更新为官方 1.14.25 default universal APK 摘要；Media3 FFmpeg 三架构库使用 1.14.25 上游版本。

构建命令：

```powershell
.\gradlew.bat :app:assembleDefaultLocalRelease -PlocalAbis=arm64-v8a -Prelease --no-daemon
```

产物：`app/build/outputs/apk/default/localRelease/app-default-arm64-v8a-localRelease.apk`

- 大小：36,928,113 字节
- SHA-256：`15e3e9d69bbfdad3bd57dabf950d8452ad86c67255d59fb18f4c0a2ea0d99b75`
- 应用内版本：`1.14.25.1` / `53`
- minSdk / targetSdk：31 / 37
- `debuggable=false`
- `zipalign -c -P 16 -v 4`：通过

## 定制与上游合入

保留了图片/小说独立连翻模式和速度记忆、即时翻页、长按连翻/调速、双击停止、X 停止、图片和 TXT/PDF 阅读增强、章节/进度处理、更新器仓库隔离。ReaderAutoTurnHost 与上游 ReaderTaps 共存时，自动连翻期间暂时屏蔽子阅读器的双击动作，避免双击被误判为退出；自动连翻结束后恢复普通双击策略。

上游 1.14.18–1.14.25 的 Media3 播放器、章节/光盘媒体、音乐、外部打开与分享隐私、备份恢复、网络和 SMB 修复等文件均保留。备份设置页已在真机显示；未在本轮对用户备份执行写入性导出或恢复。

## 一加真机

- 设备：OnePlus PKX110，ADB 序列号 `3B15B100Z1H00000`，Android 16。
- root：普通 shell 为 uid 2000，`su -c id` 返回 uid 0（KSU 上下文）。该设备不适用 vivo 专用 root 安装规则，按项目允许的 `adb install -r` 覆盖安装。
- 安装结果：`Success`；安装前 `1.14.19.1` / versionCode 52，安装后 `1.14.25.1` / versionCode 53。
- `firstInstallTime` 保持 `2026-11-05 22:45:36`，数据目录和数据库文件仍在，说明未卸载、未清数据。
- 启动后 `MainActivity` resumed；安装后日志未发现本包 `FATAL EXCEPTION`。

## 真机回归记录

- **通过**：冷启动；QA 图片 `MemoryImages14191B.cbz` 打开；左右即时点击翻页；长按后持续翻页；速度面板显示 `1.00×`、X 停止入口；双击停止后面板消失且页码不再自动变化；X 停止；QA 小说 `MemoryNovel1417A.txt` 打开并显示 Chapter 1 文本；小说长按滚动面板显示“按页滚动”。
- **通过**：设置页和高级设置页可打开；高级设置中备份/导出/导入/恢复相关入口可见；安装后数据保留。
- **条件跳过**：真实视频、音乐文件、Media3 三播放器路线、备份导出/恢复、真实 SMB/WebDAV、HDR/旧视频完整矩阵，本机本轮没有准备可安全写入/播放的专用样本，因此没有把静态代码或入口显示算作真机通过。
- **未实测**：横屏、双页、RTL、目录定位、返回手势、旋转恢复、图片/小说模式切换后的独立记忆往返，以及完整冷启动/加载顺序矩阵。

## 自动化验证

- `:app:compileDefaultDebugKotlin`：通过。
- `:app:assembleDefaultLocalRelease ... -Prelease`：通过。
- 定向 `ReleaseVersionTest`、`ReaderTurnSpeedTest`、`FastTapPairTest`、`PressHoldZoomTest`：通过。
- 完整 `:app:testDefaultDebugUnitTest`：1526 tests completed，23 failed，29 skipped。失败主要是 JVM 环境下的 Android/native 类加载、外部图像/文件测试和既有异步队列断言；未将其计入通过。详细报告在 `app/build/reports/tests/testDefaultDebugUnitTest/index.html`。
