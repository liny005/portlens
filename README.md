<div align="center">

<img src="docs/screenshots/logo.png" alt="PortLens" width="128">

# PortLens

macOS 端口查看工具 常驻菜单栏 一眼看清谁占了端口

[![License: MIT](https://img.shields.io/badge/License-MIT-0066CC.svg)](LICENSE)
![Platform](https://img.shields.io/badge/platform-macOS%2014.4%2B-000000?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5.10-F05138?logo=swift&logoColor=white)
![Memory](https://img.shields.io/badge/内存-约%2050%20MB-248A3D)

[功能](#功能) · [截图](#截图) · [构建](#从源码构建)

</div>

---

## 功能

- **常驻菜单栏** 不占程序坞 关闭主窗口后仍常驻 仅在面板或主窗口可见时采集 后台零开销
- **两个窗口 各管各的** 菜单栏小窗口速览与快速终止 主窗口看全量与详情 搜索和筛选互不影响
- **双栈合并** 同时监听 IPv4 与 IPv6 的端口合并为一行 显示 `IPv4 · IPv6`
- **进程详情** 常驻内存 内存足迹 启动时刻 运行时长 可执行文件路径
- **安全终止** 终止前复核 PID 唯一标识与端口归属 防 PID 复用误杀 root 进程走系统提权弹窗 系统关键进程拉黑
- **重拉起识别** 终止后轮询端口 1.2 秒内被新进程占用即判定被守护方拉起 明确告知而不是误报成功
- **搜索语法** 自由文本同时匹配端口 进程名 PID 支持 `port:` `pid:` `name:` 前缀与 `8000-9000` 范围
- **root 进程** 带锁标记 其他用户的进程用 `ps` 补齐内存占用

## 截图

主窗口 单击行展开右侧详情面板

![主窗口](docs/screenshots/main.png)

<p align="center">
  <img src="docs/screenshots/panel.png" alt="菜单栏小窗口" width="280">
  &nbsp;&nbsp;
  <img src="docs/screenshots/panel-notice.png" alt="终止通知" width="280">
  &nbsp;&nbsp;
  <img src="docs/screenshots/settings.png" alt="设置" width="280">
</p>
<p align="center"><sub>左 菜单栏小窗口 · 中 终止结果通知 · 右 设置</sub></p>

## 安装

### 系统要求

- macOS 14.4 或更高版本
- Apple Silicon 或 Intel

### 从源码构建

需要完整 Xcode 15.4 或更高版本 仅 Command Line Tools 不够 缺少 `actool`。

```bash
git clone https://github.com/liny005/portlens.git
cd portlens
./build.sh
open build/PortLens.app
```

`build.sh` 用 `swiftc` 直接编译 不依赖 Xcode 工程 产物是 Apple Silicon 与 Intel 通用二进制 在 `build/PortLens.app`。

本机构建的产物没有隔离属性 可直接打开。若从别处拿到构建产物被 Gatekeeper 拦截 因为是 ad-hoc 签名 在终端执行：

```bash
xattr -cr PortLens.app
```

### 用 Xcode 开发

工程由 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 生成 不入库。

```bash
brew install xcodegen
./gen-project.sh
open PortLens.xcodeproj
```

### 诊断工具

`build.sh` 同时产出命令行工具 `build/PortLensProbe` 直接打印采集结果 用于排查解析问题。

```bash
./build/PortLensProbe                    # 转储全部监听端口
./build/PortLensProbe --pid 1234         # 查单个进程
./build/PortLensProbe --own 1234 8080 tcp # 复核端口归属
```

### 重新生成 README 截图

截图用演示数据渲染 不含真实进程 改动界面后运行：

```bash
./tools/screenshots.sh
```

## 快捷键

| 快捷键 | 作用 |
| --- | --- |
| `⌘ O` | 打开主窗口 |
| `⌘ R` | 立即刷新 |
| `⌘ F` | 聚焦搜索框 |
| `⌘ ⌫` | 终止选中进程 |
| `⌘ ,` | 打开设置 |
| `⌘ Q` | 退出 |
| `Esc` | 小窗口依次 取消确认层 清空搜索 关闭面板 |
| `↑` `↓` | 小窗口上下移动选中 |

## 权限说明

PortLens 不需要任何系统权限就能查看端口与进程。

- **终止本用户进程** 直接发信号 无需授权
- **终止 root 进程** 弹出系统密码框 由 macOS 绘制 密码不经过 PortLens
- **其他用户的进程内存** 通过 `ps` 读取 普通用户只能拿到常驻内存 拿不到内存足迹
- **登录自启** 默认开启 可在设置里关闭 也可在 系统设置 → 登录项与扩展 里关闭

## 技术要点

- **数据源** `netstat -anv` 取端口与 PID 映射 `sysctl KERN_PROC` 取进程信息 `proc_pidfdinfo` 取套接字归属 `proc_pidrusage` 取内存
- **零依赖** 纯 Swift + SwiftUI 单进程 无第三方库 无守护进程
- **内存** 空闲时约 50 MB 采集一次约 30 毫秒
- **进程唯一标识** `PID + 启动时刻` 终止前复核 防 PID 复用
- **已否决的方案** Network Extension 需要签名与授权 `lsof` 比 `netstat` 慢且输出不稳定

## 已知限制

- 仅 macOS Windows 版计划单独实现 不用跨平台框架
- 不支持多选批量终止
- 已退出的进程 PID 来自套接字创建者 不可信 不提供终止
- 由 launchd 或主程序托管的进程 终止后会被拉起 PortLens 会明确告知但无法阻止

## 贡献

欢迎 Issue 与 PR。提交前请跑 `./build.sh` 确认构建通过。

## 许可证

[MIT](LICENSE) © 2026 liny
