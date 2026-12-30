# DeepSeekBar

[简体中文](README.md) | [English](README_EN.md)

macOS 菜单栏小工具，实时显示 DeepSeek 平台用量：余额、今日 / 本月 / 累计消费、Token 构成、近 7 日 / 近一个月消费趋势。

- 应用显示名 **DeepSeekBar**；菜单栏与弹层使用 DeepSeek 官方鲸鱼标志，App 图标为「鲸鱼 + 用量柱状图」（源文件 `Resources/icon/deepseekbar-icon.svg` → `scripts/make-icon.sh` → `Resources/AppIcon.icns`）。
- 可执行文件名、SwiftPM 模块名、构建产物路径 `dist/DeepSeekBar.app`、`CFBundleIdentifier`（`com.zhliu.deepseekbar`）与钥匙串服务名统一为 `DeepSeekBar`；安装到程序文件夹后的应用为 `/Applications/DeepSeekBar.app`。
- 开源协议：[MIT](LICENSE)（源码文件均带 `SPDX-License-Identifier: MIT` 头）。

## 截图

> 以下截图使用内置演示数据（`DEEPSEEKBAR_MOCK=1`）生成，不包含任何真实账号信息。

<p align="center">
  <img src="docs/screenshots/menubar.png" width="220" alt="菜单栏：鲸鱼图标 + 余额文案">
</p>

| 今日 | 本月（近一个月趋势） |
| :-: | :-: |
| <img src="docs/screenshots/popover-today.png" width="330" alt="今日弹层"> | <img src="docs/screenshots/popover-month.png" width="330" alt="本月弹层"> |
| **累计** | **设置** |
| <img src="docs/screenshots/popover-cumulative.png" width="330" alt="累计弹层"> | <img src="docs/screenshots/settings.png" width="330" alt="设置"> |

## 功能

- **菜单栏**：显示「今日消费 + 余额 / 仅余额 / 仅今日消费 / 本月消费」四种样式（设置里切换，带实时预览）；快照非当天（离线/过期）时自动改为日期/月份标注，不再误标「今日/本月」。
- **弹层**：
  - 可用总余额、充值 / 赠送余额、≈ 可用 tokens
  - 今日 / 本月 / 累计 切换（右侧显示对应日期范围）
  - 消费金额 / Tokens / 请求数三张等宽卡片（累计展示累计消费、累计 Tokens、请求数与均价）
  - Token 构成（命中缓存 / 未命中缓存 / 输出）堆叠条 + 图例
  - 近 7 日 / 近一个月消费柱状图，悬停查看每日消费
- **累计**：从平台最早可选日期 2024-04-26 起汇总 Token / 请求数。
  - 先尝试一次宽范围请求：校验回显 `start`/`end`（兼容秒与毫秒，容差 2 小时）与请求范围一致；被拒绝或截断时按 31 天窗口分段请求并累加（按显式墙钟日边界过滤桶，跨夏令时也不会漏算或重复）。
  - 任一窗口失败则整体放弃，沿用旧值或回退显示「— / 仅近 30 天」；结果按天缓存，跨天自动重算；同账号同日的在途计算不会被后续刷新打断。
- **语言**：设置 → 通用 → 语言，简体中文 / English 即时切换（默认跟随系统语言，持久化到 `UserDefaults` 的 `settings.language`）。
- **状态**：正常 / 加载中（骨架屏）/ 数据过期（保留上次快照 + 顶部横幅重试）/ 未登录 / 加载失败。
- **登录**：应用内打开 DeepSeek 官方登录页（WKWebView），从 `localStorage.userToken` 读取凭证并存入本机钥匙串；重登复用已有窗口；会话过期（401）或退出登录时清空 WebKit 网站数据；登录监听脚本以 `sessionStorage` 保存基线，忽略打开窗口前已存在的旧 token，跨页面跳转不丢新 token；登录前会等待待处理的网站数据清理完成。
- **数据**：平台用量页私有接口 `get_user_summary`、`usage/by_api_key/amount`、`usage/by_api_key/cost`。
  - 普通刷新一次请求覆盖本月 + 近 30 天，派生今日 / 本月 / 趋势；查询带 `start/end/tz`，按本地日历日 wall-clock 计算边界（含夏令时地区处理）。
  - 显示币种优先取钱包实际余额最大的币种（平手时 CNY 优先），只累加同币种 cost 序列。
  - 原生请求被风控 challenge 时回退到隐藏 WKWebView 同源 `fetch`（共享登录数据存储）：并发调用共享同一个加载任务、加载完成才执行 JS、JS `fetch` 15 秒超时、闲置 180 秒自动销毁，登出 / 换账号 / 401 时立即销毁。
- **设置**：点弹层右上角齿轮进入，与用量视图同尺寸（最小 568pt，高字号可自适应增高）卡片，右上「完成」或 Esc 返回：
  - 账号：重新登录 / 退出登录
  - 通用：语言、开机自动启动（处理 `.requiresApproval`，提示并打开系统登录项设置）、打开弹层时刷新、自动刷新间隔 1/5/15/30 分钟（修改后立即重启调度器且不打断在途刷新）
  - 菜单栏：样式预览 + 4 种样式切换
  - 通知：低余额提醒、每日消费提醒（阈值输入自动夹到 ≥ 0；首次启动申请授权；按账号作用域哈希 + 日期去重，仅发送成功后记录）
- **缓存**：最近一次快照与当日累计结果写入 `~/Library/Application Support/DeepSeekBar/snapshot.json`，启动即显示，离线时提示已过期。
- **内存**：冷启动约 20 MB（phys_footprint），首次打开弹层后峰值约 38–39 MB；关闭弹层并触发后台 `malloc_zone_pressure_relief` 后常驻约 33 MB；风控回退隐藏 WKWebView 闲置 3 分钟自动释放。
- **调试**：`DEEPSEEKBAR_MOCK=1` 使用内置演示数据且不会读写真实钥匙串 / 缓存；`--render-preview` 可无界面渲染弹层 / 设置 / 未登录等状态为 PNG（支持 `DEEPSEEKBAR_LANG=en`）。

## 安装

要求：macOS 14+；构建需要完整 Xcode（UI 使用 SwiftUI 宏，Command Line Tools 缺少 `SwiftUIMacros` 插件无法编译；本机验证环境为 Xcode 27.3 / Swift 6.4.4）。

```bash
# 首次使用：创建本地自签名代码签名证书「DeepSeekBar Dev」（只需一次，保证钥匙串授权不随重打包失效）
./scripts/setup-signing.sh

# 构建 release → 安装/替换 /Applications/DeepSeekBar.app → 从该位置启动
./scripts/install.sh

# 仅重新安装现有 dist 产物（不重新构建）
./scripts/install.sh --no-build
```

安装后「开机自动启动」的登录项会自动指向 `/Applications/DeepSeekBar.app`。

## 构建 / 运行 / 测试

```bash
# 自检（321 项断言：解码、时区/DST、聚合、累计校验/毫秒回显/容差、币种选择、格式化、中英文、缓存、demo 数据）
swift run DeepSeekBarSelfTest
# 或沿用 SwiftPM 原生构建后端：swift run --build-system native DeepSeekBarSelfTest

# 重新生成 App 图标（需要 Google Chrome；仅修改 Resources/icon/deepseekbar-icon.svg 后需要）
./scripts/make-icon.sh

# 仅打包到 dist/DeepSeekBar.app（不安装）
./scripts/bundle.sh release
open dist/DeepSeekBar.app

# 用 mock 数据启动（不登录也能看界面）
DEEPSEEKBAR_MOCK=1 /Applications/DeepSeekBar.app/Contents/MacOS/DeepSeekBar

# 无界面预览：把弹层各状态与设置页渲染成 PNG
BIN="$(swift build --show-bin-path)/DeepSeekBar"
DEEPSEEKBAR_MOCK=1 "$BIN" --render-preview /tmp/dsb_preview
# 英文预览（仅本次进程生效，不写入设置）
DEEPSEEKBAR_MOCK=1 DEEPSEEKBAR_LANG=en "$BIN" --render-preview /tmp/dsb_preview_en
```

## 目录结构

```
Package.swift                    SwiftPM 清单（macOS 14+，tools 6.0，MIT）
LICENSE                          MIT 开源协议
README.md / README_EN.md         中文 / 英文文档
.gitignore                       忽略 .build、dist、.DS_Store、Xcode 用户数据
docs/screenshots/                README 截图（内置演示数据，已脱敏）
Resources/
  Info.plist                     LSUIElement=true，bundle id com.zhliu.deepseekbar，显示名 DeepSeekBar
  AppIcon.icns                   应用图标（由 scripts/make-icon.sh 生成）
  icon/deepseekbar-icon.svg            App 图标源文件（鲸鱼 + 用量柱状图）
scripts/
  setup-signing.sh               创建本地自签名代码签名证书「DeepSeekBar Dev」（只需一次）
  make-icon.sh                   用无头 Chrome 渲染 SVG → iconset → AppIcon.icns
  bundle.sh                      构建并组装 dist/DeepSeekBar.app（固定身份签名，缺失时回退 ad-hoc）
  install.sh                     构建并替换 /Applications/DeepSeekBar.app，然后从该位置启动
Sources/DeepSeekBarCore/         纯逻辑库（无 UI 依赖，可单测）
  Models.swift                   API DTO、FlexDecimal、领域快照模型（含 lifetime）
  PlatformClient.swift           平台接口客户端（请求头、信封校验、错误映射、中英文错误文案）
  Language.swift                 语言枚举（zh / en）
  UsageTime.swift                时区/日期范围/日桶划分（DST 安全的分段窗口与显式日边界）
  Aggregator.swift               三个接口响应 → 展示快照；币种选择、累计汇总与校验、桶日期过滤
  Formatting.swift               金额 / Tokens（K/M/B/T）/ 百分比 / 相对时间格式化
  SnapshotCache.swift            快照 JSON 缓存
  DemoData.swift                 mock 数据（mock 模式、预览渲染与测试）
Sources/DeepSeekBar/             应用层（SwiftUI + AppKit）
  DeepSeekBarApp.swift           @main：MenuBarExtra(.window) + 注入 AppModel 环境 + bootstrap
  AppModel.swift                 全局状态：刷新（含并发换 token 补齐）、累计任务、登录/登出、通知评估
  Support/
    AppGlyph.swift               应用内图标（鲸鱼）与菜单栏 NSImage
    AppSettings.swift            设置存储（UserDefaults，@Observable）
    KeychainStore.swift          登录 token 的钥匙串读写
    L10n.swift                   中英文文案与可观察语言状态
    LaunchAtLogin.swift          SMAppService 开机自启（含待批准处理）
    LoginWindowController.swift  WKWebView 登录窗与 token 监听脚本
    Motion.swift                 统一动效参数（spring / crossFade / hover；减弱动效时降级）
    NotificationService.swift    低余额 / 每日消费通知（授权、按账号去重、异步发送）
    PreviewRenderer.swift        `--render-preview` 渲染预览 PNG（开发/调试用）
    Theme.swift                  自适应颜色、字体缩放、卡片样式（@Environment 无障碍）
    WebViewFetcher.swift         风控回退的隐藏 WKWebView 同源 fetch
    WhaleLogo.swift              DeepSeek 鲸鱼矢量路径解析与 Shape
  Views/
    Components.swift             分段控件、按压反馈、图标按钮、次级按钮
    MenuBarLabel.swift           菜单栏图标 + 文案
    PopoverView.swift            弹层：头部/余额/周期切换/过期横幅/页脚/未登录/错误/骨架屏
    SettingsCardView.swift       弹层内设置卡片
    StatTilesView.swift          等宽统计卡片行与等分布局
    TokenCompositionView.swift   Token 构成堆叠条与图例
    TrendChartView.swift         消费趋势柱状图与悬停提示
Tests/DeepSeekBarSelfTest/       自检可执行程序（CLT 环境没有 xctest 宿主时也能跑）
  main.swift / Harness.swift     轻量测试运行器
  DecodingTests.swift            API 响应解码与错误映射
  UsageTimeTests.swift           日桶、时区、DST、累计窗口
  AggregatorTests.swift          快照聚合、累计校验、毫秒回显、DST 过滤、币种选择
  FormattingTests.swift          金额 / Tokens / 相对时间 / 错误文案（中英文）
  SnapshotCacheTests.swift       缓存往返与 demo 数据
```

## 开发注意事项

- **常规 SwiftUI 写法**：`@State` 管理局部状态；`@Bindable` 生成绑定（如 `$model.period`、`$settings.refreshInterval`）；`@Environment(AppModel.self)` 读取全局模型（`DeepSeekBarApp` 在 `MenuBarExtra` 的 content/label 上注入 `.environment(model)`，`PreviewRenderer` 同样注入）；无障碍设置直接读环境值 `@Environment(\.accessibilityReduceMotion)`、`@Environment(\.accessibilityReduceTransparency)`、`@Environment(\.colorSchemeContrast)`。模型 `AppModel`、`AppSettings`、`L10n` 为 `@Observable`。
- 这些宏依赖完整 Xcode 自带的 `SwiftUIMacros` 插件，仅 Command Line Tools 环境无法编译。
- `UNUserNotificationCenter.current()` 在非 `.app` 进程里会抛异常，`NotificationService` 已做 bundle 判断。
- 首屏若看不到状态栏图标：菜单栏空间不足（或刘海遮挡）时 macOS 会把新状态项折叠进 `<<` 溢出区，减少其他状态栏图标即可。
- **动效与无障碍**：统一参数在 `Support/Motion.swift`。用量/设置切换为同路径 push/pop（`.move` + 透明度），状态变化用临界阻尼弹簧（response 0.32 / 0.34, damping 1.0），小控件用 response 0.26 弹簧，按压 100ms、悬停 150ms；分段控件滑块按测量宽度平移；刷新图标由 `TimelineView` 驱动、可停在当前角度；悬停提示淡入淡出。通过 SwiftUI 环境值实时响应系统「减弱动态效果 / 降低透明度 / 增强对比度」。
- **签名与钥匙串**：app 用本地自签名证书「DeepSeekBar Dev」签名，designated requirement 固定为 `identifier "com.zhliu.deepseekbar" and certificate leaf = H"..."`，重新打包不变，所以钥匙串条目授权一次「始终允许」后长期有效。证书缺失回退 ad-hoc 时每次重打包 cdhash 都会变，macOS 会再次弹钥匙串密码框。

## 隐私与安全

- 登录 token 仅保存在本机登录钥匙串（service `com.zhliu.deepseekbar`，account `platform-user-token`），不写入配置文件或日志。
- 通知去重 key 只保存 token 的 SHA-256 前 6 字节，不保存明文。
- 应用不包含统计 / 遥测 / 第三方 SDK，只访问 `platform.deepseek.com` 的平台接口。
- 快照缓存保存在 `~/Library/Application Support/DeepSeekBar/snapshot.json`；退出登录（含 401）会删除缓存与钥匙串条目并清理 WebKit 网站数据。

## 已知限制

- 平台用量接口为网页端私有接口，平台改版可能导致解析失败（弹层提示并保留上次快照）。
- 累计数据最早从 2024-04-26 起（与网页日期选择器下限一致）；若平台收紧单次查询范围，分段窗口数会相应增加。
- 仅支持 macOS 14+；通知与开机自启依赖规范签名的 `.app`，ad-hoc 签名下可能受限。
- 有夏令时的时区在回拨日的小时级归属受平台单一 `tz` 参数限制（窗口与边界已按本地日历日处理，不影响中国时区）。

## 开源协议

本项目基于 [MIT License](LICENSE) 开源，Copyright (c) 2026 zhliu。你可自由使用、修改、分发，包括商业用途，但需保留版权声明与许可声明。
