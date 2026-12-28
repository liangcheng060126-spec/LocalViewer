# 实施验证与首次编译关注点

日期：2026-12-29。实施工作树：`E:/GPT/LocalViewer-ios-custom`，分支 `ios-custom`。设计契约为 `E:/GPT/LocalViewer-ios-design-spec-63a.md` 全部 16 节。

## 已执行与未执行的边界

已执行 Windows Python 静态预检，以及两个脚本的 Git for Windows Bash `-n` 语法检查。预检同时运行自带受限 YAML 解析器；有 PyYAML 时增加独立解析。另用 `python -S` 验证无第三方 Python 包的云端路径。

本机没有 `swift` / Xcode，因此 **没有执行 `swift test` 或 `xcodebuild`，没有产出或安装 IPA，没有做 iPhone 真机验收**。SwiftPM 测试已实现并接入双云共用脚本，不能将“测试方法已登记”当作“测试通过”。当前交付为 Stage 0 + Stage 1 的待云编译、待真机验收实现。

未推送远端，未更改 Android 源码/工作区，未切换原工作树分支，未执行任何 ADB 操作。根提交 SHA 和无父提交证明由交付回复提供；该文档不嵌入自身提交 SHA。

## Windows 结果

最终实际输出保存在 `docs/windows-verification.txt`，包含静态检查、Bash 语法检查和工具可用性说明。检查范围包括：

- 工程、Scheme、Bundle ID、版本、iOS 16、Swift 5、`minimal` 并发、Target 源文件归属。
- YAML、JSON、XML/plist、经典 `.strings` 语法；106 组双语键与占位符，五条精确连翻文案。
- 图标 PNG 签名、IHDR、1024×1024 RGB/无透明通道、CRC 与完整像素长度。
- 唯一 `@main`、Swift 源码词法括号、Core/UI 框架边界、禁止的 iOS 17/18 API、零远程运行时依赖。
- ZIP/XML 安全守卫、稳定偏好键、枚举值、Kotlin 舍入、诊断报告字段白名单。
- XcodeGen 2.44.1 官方摘要、两云共用脚本、禁签、arm64、iphoneos、Mach-O IOS、Payload 与最终 IPA 资源/摘要校验。
- UTF-8 / LF、Android/密钥/构建产物污染扫描。

结构脚本无法证明 Swift 泛型、SDK 标签、隔离语义或 UIKit 手势行为正确；未把它们列为已通过的编译检查。

## Swift 核心测试

18 个 XCTest 方法，包含多场景循环：

| 文件 | 覆盖 |
|---|---|
| ReaderRulesTests | 三个速度端点与 201 点单调性、越界、半值舍入、默认模式、图片/TXT 独立模式记忆与共享速度、点击区域、0…11 页双页/RTL/封面回环 |
| GestureTests | 119.9/120pt、1.25 临界、方向锁、近/远/超时双击、重置、图片/TXT 准备态与 PDF 即播、首翻、帧差截断、每帧单翻、布局未就绪保留播放 |
| DocumentTests | 中文/繁体/罗马数字/Markdown/卷/特殊标题与 UTF-16 偏移、保留换页符后正文、印刷目录折叠、多编码与 64KiB 截断样本、BOM、XML 大小/深度/DTD/外部实体/字段限制 |
| ArchiveTests | Stored/Deflate/data descriptor、CRC、截断、空目录、路径穿越/绝对路径/盘符、加密、ZIP64、符号链接、资源上限、本地头不一致、损坏 Deflate |
| PrivacyTests | 精确顶层键与探针键/状态集合、Markdown/JSON 同源、文件名/地址/凭据/标识/堆栈等负向字符串 |

## 自审修正

- 速度/模式持久化不触发阅读布局刷新，避免拖动速度条停止自身播放。
- 连翻模式只在一次有效水平锁定时保存一次；PDF 没有独立模式记忆键。
- TXT 分页与绘制统一 CoreText，按实际排版行记录 UTF-16 锚点，重新分页通过字符位置映射新页面。
- 预取限定至最多两个相邻槽，当前页/预取/高清请求可取消；所有源的重渲染串行，复用与异步完成检查代次。
- 放大后图像长边≤8192，并增加 24MP 解码面积预算，避免方形页面仅靠长边上限导致过大解码；首次仍≤4096，封面≤512。
- 长按识别器与捏合允许协同，第二指加入时保留已放大的比例；长按拖动以放大后偏移为原点。
- 自检探针使用一次完成锁和超时返回，单探针≤1.2s、总预算约 5s；超时后的有限内置探针可完成清理，但不能覆盖已返回状态。失活取消任务并丢弃过期结果，自动检查回前台可重试。
- 中文资源采用直接 UTF-8 文件写入，预检能拒绝管道编码损坏。

## 6.3A 二审与首次 macOS 云编译

1. Swift 语义：CoreFoundation 编码枚举到 UInt32/NSStringEncoding 的转换，XMLParserDelegate 签名，Compression 枚举 rawValue、指针作用域和 END/无进展分支。
2. iOS SDK：UICollectionViewDataSourcePrefetching、UIViewControllerRepresentable 的 Void Coordinator、CoreText 行数组/原点桥接、PDFPage cropBox/rotation/thumbnail、SwiftUI 的 MainActor 初始化与 Task/Dispatch 回调边界。
3. `swift test` 全部 18 方法真实执行，重点观察 Apple Compression 对原始 DEFLATE 末尾标志和空缓冲行为，以及中文编码在真实 CoreFoundation 上的支持结果。
4. XcodeGen 项目生成与 en/zh-Hans VariantGroup、单图标目录、隐私清单资源归属；GitHub checkout/upload Actions 和 macOS 镜像可用性以实际运行日志为准。
5. 未签名产物是否确为 iphoneos / IOS / arm64，版本是否 1.0.0 (1)，IPA 内资源与 SHA256SUMS 是否完整。`swift test` 或构建任何一步失败都应停止打包。

## iPhone / iPad 真机重点

按蓝图 D01–D20 完整执行。尤其需真机校准长按 500ms/放大 200ms、120pt/104pt 水平阈值、目录 24×200pt 中段、捏合与滚动竞争、浮条 3 秒折叠、长按松手边界，以及锁屏/来电/后台后保持停止。横屏双页、RTL、自动横图封面、PDF CropBox 与页面旋转、TXT 字号/横竖屏字符锚点要分别验收。

高速 12 页/秒和大文件书库要观察真实内存峰值、串页/空白、队列取消、进度写盘，以及导入/回收站操作中断后的恢复。ZIP 的额外安全上限（膨胀比≤1000、声明总计≤8GiB、输入单条≤128MiB）可能拒绝极端但合法的压缩包，界面会给固定格式/安全上限错误，外部原文件保留。

离线探针不访问用户书籍内容来推断手势验收；真实手势字段保持 `untested`。
