# LocalViewer 阅读增强版

[**下载已发布安装包**](https://github.com/liangcheng060126-spec/LocalViewer/releases) · [版本更新与源码](https://github.com/liangcheng060126-spec/LocalViewer/releases) · [上游项目](https://github.com/zmz125000/LocalViewer)

在手机上看漫画、读 TXT 和 PDF。轻点翻页区就能翻页，长按让书页自动前进。图片和小说分别记住阅读方式，切换书籍时不用重新调。

**开发版本 1.14.28.1（尚未发布）** · Android 12 及以上 · ARM64 · 基于 [LocalViewer 1.14.28](https://github.com/zmz125000/LocalViewer/releases/tag/1.14.28) 的社区分支。

## 上手试试

看长条漫画时，长按下一页区域，向左滑约 2 厘米后松手，画面就会连续滚动。觉得太快，向下拖右侧的半透明滑条，松手就能保持这个速度。想停下来仔细看，双击屏幕即可。

| 操作 | 图片与漫画 | 小说与 TXT |
| --- | --- | --- |
| 轻点翻页区 | 抬手翻页 | 抬手翻页 |
| 长按翻页区 | 按上次选择自动阅读 | 恢复小说上次使用的方式 |
| 长按后左滑约 2 厘米 | 连续滚动 | 按行滚动 |
| 长按后右滑约 2 厘米 | 整页翻动 | 按页滚动 |
| 向上或向下拖动 | 上滑加速，下滑减速 | 上滑加速，下滑减速 |
| 自动阅读时双击 | 停止 | 停止 |

- **快速翻页**　单击省去约 300 毫秒的双击等待。快速点按不会跳到相邻文件夹或压缩包，自动阅读在当前文件末尾停止。
- **记忆模式与速度**　图片和小说各记一种模式，共用上次的速度。更换文件或重启应用后，下次长按才会开始。先上下调速会锁定方向，轻微横移不会切到另一种模式。
- **随时调速**　长按后可直接上下滑，也可拖动右侧调速条。整页模式从约 60 秒一页到每秒 12 页，点 `1×` 回到每秒约 2 页。闲置 3 秒后调速条会收起，点边缘半圆展开。
- **横屏与图片菜单**　横屏和双页也能用这套手势。双指缩放保留，点调速条下方的 `⋯` 打开当前图片菜单。图片或 PDF 长按出现放大镜时，在阅读设置里关闭「长按放大」即可使用长按连翻。
- **小说目录**　从屏幕左缘中段向内滑，打开目录并定位当前章节。阅读进度记到章节内的位置。
- **文件管理**　启用文件删除和回收站后，可在已获授权的本地文件访问目录、SMB 和 WebDAV 文件菜单里选择「移到回收站」。纯系统媒体库模式保留读取与另存，本轮未实现其回收站移入/恢复；本地回收站需使用已授权的文件访问目录。网络操作取决于来源权限。

## 同步的上游功能

从图库顶部下拉可切换到音乐库，按艺术家、年份或专辑整理音乐。文件夹也可以切到「音乐」视图。保留 CUE、无缝播放、FFmpeg 视频解码和去隔行、TXT 无缝滚动修复。

1.14.25.1 合入官方 1.14.18–1.14.25 的 161 个提交，固定基线 `aa36b1dd8f7c3255e4d4e0802522a24b6f273dc5`：历史文件类型筛选、音乐/视频播放器增强、Media3 章节与光盘媒体、备份恢复、外部打开与分享隐私控制，以及上游修复。阅读菜单重置沿用上游的局部范围，不清除图片/小说各自的连翻模式记忆。全局重置仍按用户确认恢复全部默认值。

此处提供 default 版，内置 AList、OpenList 或 EasyTier 的版本由上游单独分发。

1.14.25.2 额外同步上游 `4cb786ab` 的网络播放重试（最长三分钟），恢复未设置双击动作时的即时翻页默认值，并要求更新 APK 的文件名版本与发布 tag 一致。原生库仍对应 1.14.25；需要新 JNI 接口的未发布 HDR 更新尚未合入。详见 `RELEASE-1.14.25.2.md`。

1.14.28.1 合入正式 1.14.28（`366e3ad8db54e4e9573f6d66cfb055923c9db5e9`）相对 1.14.25 的 134 个提交：Plex / Emby / Jellyfin / Navidrome / OPDS 目录、`ComicInfo.xml` 章节、图库排序与 FFmpeg 9.1。补齐只读目录单项和混合多选的文件操作权限，保留读取、下载与另存。定制四段版本号为 `1.14.28.1`，versionCode 为 `55`。本轮不合入正式 tag 之后的未发版提交；验收范围与已知限制见 `RELEASE-1.14.28.1.md`。

## 安装和更新

在 [Releases](https://github.com/liangcheng060126-spec/LocalViewer/releases/latest) 下载以 `.apk` 结尾的文件。包名为 `moe.tarsin.localviewer.debug`，可与上游正式版并存。已有同签名的本分支版本可直接覆盖升级。从 1.14.25.1 起，应用内正式更新固定查询本分支 Releases，比较完整版本号，仅接受更高版本，并选择同系列同架构的定制 APK。不会把旧发布或上游正式包当作本包更新。暂未发布时不会提示回退。CI 渠道需要另行配置本分支构建产物，日常使用正式发布渠道。

## 从源码构建

`local-custom` 是本仓库的阅读增强分支，`main` 保留上游原版。[查看定制改动](https://github.com/liangcheng060126-spec/LocalViewer/compare/7f507dc8a1f616045fad9eb0f3771d9efa2a50ec...local-custom)

Windows 需要 JDK 25、Android SDK Platform 37 和 Build Tools 37.0.0。设置 `JAVA_HOME`、`ANDROID_HOME` 后，在项目根目录运行下列命令。默认使用 Gradle Wrapper 9.8.0，也可用 `GRADLE_HOME` 指向本地 Gradle 9.8.0。

```powershell
# 首次联网获取依赖
.\build-local.ps1 -Online

# 缓存齐全后离线构建 ARM64 包
.\build-local.ps1
```

脚本在构建前核对[预编译库清单](native-prebuilt.json)，复用匹配上游版本的原生库。默认任务为 `assembleDefaultLocalRelease`，产物在 `app/build/outputs/apk/default/localRelease/`。本机构建使用本机 Android 调试签名，签名不同的包无法互相覆盖。

## 项目与许可

感谢 [zmz125000/LocalViewer](https://github.com/zmz125000/LocalViewer) 和原项目贡献者。本分支沿用 [GPL-3.0-or-later](LICENSE)。参见[原项目说明与致谢](README.upstream.md)、[上游中文说明](docs/README/zh-cn.md)和[第三方声明](NOTICE)。
