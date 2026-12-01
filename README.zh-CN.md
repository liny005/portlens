<div align="center">

<img src="docs/screenshots/logo.png" alt="PortLens" width="128">

# PortLens

macOS 端口查看工具 常驻菜单栏 一眼看清谁占了端口

[![License: MIT](https://img.shields.io/badge/License-MIT-0066CC.svg)](LICENSE)
![Platform](https://img.shields.io/badge/platform-macOS%2014.4%2B-000000?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5.10-F05138?logo=swift&logoColor=white)
![Memory](https://img.shields.io/badge/内存-启动约%2050%20MB-248A3D)

[功能](#功能) · [截图](#截图) · [安装](#安装)

[English](README.md) | **简体中文**

</div>

---

<p align="center">
  <img src="docs/screenshots/demo.gif" alt="PortLens 演示 输入端口 过滤 终止进程" width="420">
</p>

## 功能

- **查端口** 哪个进程在监听哪个端口 进程名 PID 内存 运行时长
- **看详情** 常驻内存 内存足迹 启动时刻 可执行文件路径 IPv4 与 IPv6
- **终止进程** 终止前复核进程身份与端口归属 防 PID 复用误杀 root 进程走系统授权
- **识别重拉起** 被守护方拉起的进程明确告知 不误报成功
- **搜索** 端口 进程名 PID 支持 `port:` `pid:` `name:` 与 `8000-9000` 范围
- **右键菜单** 拷贝端口 PID `lsof` 与 `kill` 命令 一键在浏览器打开 `localhost:端口`
- **小窗口可拉高** 拖动底边把手调整可见行数 宽度固定 高度记住
- **中英双语** 跟随系统语言

## 检测范围

PortLens 只检测网络端口 且只有两类

- **TCP 监听端口** 处于 LISTEN 状态的
- **UDP 端口** 绑定了端口号的

不检测

- Mach 端口 进程间通信用 活动监视器“内存”页的“端口”列统计的是它
- 已建立的连接 ESTABLISHED TIME_WAIT 等状态 只有监听才算被占用
- Unix 域套接字 走文件路径的本地通信 没有端口号
- ICMP 等其他协议

## 截图

主窗口 单击行展开右侧详情面板 下方依次 菜单栏小窗口 右键菜单 终止结果通知 设置

![界面预览](docs/screenshots/preview.png)

## 安装

### 系统要求

- macOS 14.4 或更高版本
- Apple Silicon 或 Intel

### 下载安装

在 [Releases](https://github.com/liny005/portlens/releases) 下载 `PortLens.dmg` 把 PortLens 拖进应用程序。

应用是 ad-hoc 签名 没有 Apple 开发者证书 首次打开会被 Gatekeeper 拦截。macOS 15 上先双击一次 再到 系统设置 → 隐私与安全性 点 仍要打开 或在终端执行：

```bash
xattr -cr /Applications/PortLens.app
```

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

截图与演示动图用演示数据渲染 不含真实进程 中英各一套 改动界面后先构建再运行：

```bash
./build.sh
./tools/screenshots.sh
```

输出在 `docs/screenshots`：中文 `preview.png` `demo.gif`，英文 `preview-en.png` `demo-en.gif`。运行期间会结束正在运行的 PortLens 并在桌面短暂弹出窗口。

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
| 全局热键 | 在设置里录入 默认停用 在任何应用里呼出主窗口并聚焦搜索 |

## 权限说明

PortLens 不需要任何系统权限就能查看端口与进程。

- **终止本用户进程** 直接发信号 无需授权
- **终止 root 进程** 弹出系统密码框 由 macOS 绘制 密码不经过 PortLens
- **其他用户的进程内存** 通过 `ps` 读取 普通用户只能拿到常驻内存 拿不到内存足迹
- **登录自启** 默认开启 可在设置里关闭 也可在 系统设置 → 登录项与扩展 里关闭

## 技术要点

- **数据源** `netstat -anv` 取端口与 PID 映射 `sysctl KERN_PROC` 取进程信息 `proc_pidfdinfo` 取套接字归属 `proc_pidrusage` 取内存
- **零依赖** 纯 Swift + SwiftUI 单进程 无第三方库 无守护进程
- **内存** 启动后约 50 MB 打开过窗口后常驻 70 到 90 MB 关窗不释放是有意为之 换来再次打开秒开 采集一次约 30 毫秒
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
