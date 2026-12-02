import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// README 截图生成工具 用演示数据渲染三个窗口 不含真实进程
/// 用法 先 ./build.sh 再把本工具编译进应用包的副本运行 传输出目录 可再传演示动图输出路径
/// 必须放在应用包内运行 才能读到界面文字资源表 语言由启动参数 AppleLanguages 指定
/// 生成 main panel panel-menu panel-notice settings 五张图 自动裁掉窗口阴影边距 传了第二参数时再生成 demo.gif

/// 全局实例 工具内自行提供 应用入口文件不参与编译
extension AppModel {

    /// 全局唯一实例
    static let shared = AppModel()
}

/// 演示数据 用开发者熟悉的进程名 不含任何真实机器信息
enum DemoData {

    /// 演示行 规格 协议 端口 进程名 编号 内存MB 运行分钟 是否root
    static let specs: [(proto: String, port: Int, name: String, pid: Int, rssMB: Int, upMin: Int, root: Bool)] = [
        ("TCP", 80, "nginx", 901, 12, 5820, false),
        ("UDP", 161, "snmpd", 1810, 8, 3960, true),
        ("TCP", 443, "nginx", 901, 12, 5820, false),
        ("TCP", 3000, "node", 1042, 182, 192, false),
        ("TCP", 3001, "node", 1042, 182, 192, false),
        ("TCP", 3306, "mysqld", 880, 412, 432, false),
        ("TCP", 5000, "Code Helper", 6100, 310, 420, false),
        ("TCP", 5173, "node", 7788, 210, 45, false),
        ("UDP", 5353, "mDNSResponder", 433, 14, 580, true),
        ("TCP", 5432, "postgres", 912, 56, 432, false),
        ("TCP", 5672, "beam.smp", 1330, 142, 1900, false),
        ("TCP", 6080, "vncserver", 1500, 48, 3000, true),
        ("TCP", 6379, "redis-server", 1055, 24, 1300, false),
        ("TCP", 8000, "uvicorn", 5120, 96, 35, false),
        ("TCP", 8080, "java", 2210, 1284, 1260, false),
        ("TCP", 8081, "python3", 3350, 88, 96, false),
        ("TCP", 9000, "php-fpm", 1660, 76, 720, false),
        ("TCP", 9092, "kafka", 1401, 1180, 1900, false),
        ("TCP", 9229, "node", 1042, 182, 192, false),
        ("UDP", 12345, "docker", 700, 95, 1440, false),
        ("TCP", 11434, "ollama", 4102, 320, 320, false),
        ("TCP", 15672, "beam.smp", 1330, 142, 1900, false),
        ("TCP", 27017, "mongod", 1180, 210, 210, false),
        ("TCP", 1883, "mosquitto", 1900, 9, 2600, false),
        ("TCP", 4369, "epmd", 1330, 6, 1900, false),
        ("TCP", 5037, "adb", 2250, 12, 3000, false),
        ("TCP", 6443, "k3s", 2300, 420, 800, false),
        ("TCP", 9090, "prometheus", 2110, 88, 1300, false),
        ("TCP", 3002, "grafana", 2120, 96, 1300, false),
    ]

    /// 构造演示行
    @MainActor
    static func rows() -> [PortRow] {
        let now = Date()
        var rows: [PortRow] = []
        for s in specs {
            var record = ProcessRecord()
            record.pid = s.pid
            record.uid = s.root ? 0 : 501
            record.name = s.name
            record.exe = s.name == "Code Helper"
                ? "/Applications/Visual Studio Code.app/Contents/Resources/app/out/bootstrap-fork"
                : "/usr/local/bin/\(s.name)"
            record.start = now.addingTimeInterval(-Double(s.upMin) * 60)
            record.uniqKey = "\(s.pid)-1"
            record.kind = s.name == "Code Helper" ? "app" : "cli"
            let rssKB = s.rssMB * 1024
            record.rssKB = rssKB
            record.footprintBytes = rssKB * 1024 / 3 * 2
            var row = PortRow(proto: s.proto, port: s.port, pid: s.pid)
            let local = [3306, 5432, 6379].contains(s.port)
            row.addr = local ? "127.0.0.1:\(s.port)" : "*:\(s.port)"
            row.v46 = !local
            row.families = local ? "IPv4" : "IPv4 · IPv6"
            row.process = record
            row.id = "\(s.proto)-\(s.port)-\(s.pid)"
            rows.append(row)
        }
        return rows.sorted { $0.port < $1.port }
    }
}

/// 菜单项的空动作目标 只为让摆拍的菜单显示为可用
/// NSMenuItem 的 target 是弱引用 必须用单例持有 否则弹出前就被释放 菜单项又变回禁用样式
@MainActor
final class NoopTarget: NSObject {

    /// 全局唯一实例
    static let shared = NoopTarget()

    /// 空动作
    @objc func noop(_ sender: Any?) {
    }
}

/// 截图工具
@main
struct ScreenshotTool {

    /// 输出目录 绝对路径 避免受运行时工作目录影响
    static var outDir = FileManager.default.currentDirectoryPath + "/docs/screenshots"

    /// 演示动图输出路径 空表示不生成
    static var gifPath: String?

    /// 截单个窗口 裁掉阴影边距 截图前核对模型里只有演示行
    @MainActor
    static func capture(_ window: NSWindow, _ name: String) {
        assertDemoData()
        shot(window, "\(outDir)/\(name).png")
        print("shot \(name)")
    }

    /// 核对模型里只剩演示行 自动采集一旦混入真实进程立即中止 防止真实进程进入 README
    @MainActor
    static func assertDemoData() {
        let demoPIDs = Set(DemoData.specs.map(\.pid))
        guard AppModel.shared.rows.allSatisfy({ demoPIDs.contains($0.pid) }) else {
            fputs("演示数据被真实采集覆盖 中止生成\n", stderr)
            exit(1)
        }
    }

    /// 摆出与行右键菜单相同的系统菜单 菜单展开时按区域截取整个面板
    /// 单独截菜单窗口会把它背后被缩放的面板一起带进来 所以不合成 菜单弹在靠上的行 保证完整落在面板内
    /// 菜单跟踪会阻塞主线程 截图放在事件跟踪模式的定时器里 应用未完成激活时 popUp 会直接返回 所以延迟弹并检查是否截到
    @MainActor
    static func captureMenu(_ model: AppModel, panel: NSWindow, attempt: Int = 0, done: @escaping () -> Void) {
        guard let host = panel.contentView,
              let index = model.panelRows.indices.dropFirst().first(where: { !model.panelRows[$0].exited }) else {
            fallbackMenuShot()
            done()
            return
        }
        let row = model.panelRows[index]
        let menu = NSMenu()
        // 没有 target 与 action 的菜单项按禁用样式渲染 挂一个空动作让它显示为可用
        let target = NoopTarget.shared
        let titles = [
            String(localized: "拷贝端口 \(String(row.port))"),
            String(localized: "拷贝 PID \(String(row.pid))"),
            String(localized: "拷贝 lsof 命令"),
            String(localized: "拷贝 kill 命令"),
        ]
        for title in titles {
            let item = NSMenuItem(title: title, action: #selector(NoopTarget.noop(_:)), keyEquivalent: "")
            item.target = target
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let open = NSMenuItem(title: String(localized: "在浏览器中打开"), action: #selector(NoopTarget.noop(_:)), keyEquivalent: "")
        open.target = target
        menu.addItem(open)

        // 选中该行 让高亮与菜单位置一致 菜单弹在该行进程名上
        model.selectFromPanel(row)
        // 宿主视图是翻转坐标系 y 向下为正 直接用自上而下的行位置
        let rowTop = 42 + 36 + PanelHeaderRow.height + PanelRowView.rowHeight * CGFloat(index)
        let y = host.isFlipped ? rowTop + 20 : host.bounds.height - rowTop - 20
        let point = NSPoint(x: 150, y: y)
        var captured = false
        let timer = Timer(timeInterval: 0.8, repeats: false) { _ in
            // 定时器回调本来就在主线程 声明主线程隔离后调用
            MainActor.assumeIsolated {
                captured = true
                capturePanelRegion(panel)
                menu.cancelTracking()
            }
        }
        RunLoop.main.add(timer, forMode: .eventTracking)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        // 等激活生效再弹 否则 popUp 会立即返回
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            menu.popUp(positioning: nil, at: point, in: host)
            if captured || attempt > 0 {
                if !captured { fallbackMenuShot() }
                done()
            } else {
                timer.invalidate()
                captureMenu(model, panel: panel, attempt: attempt + 1, done: done)
            }
        }
    }

    /// 菜单没截到时用普通面板图兜底 保证后续拼图不断
    static func fallbackMenuShot() {
        fputs("右键菜单截图失败 用普通面板图兜底\n", stderr)
        try? FileManager.default.copyItem(atPath: "\(outDir)/panel.png", toPath: "\(outDir)/panel-menu.png")
    }

    /// 按屏幕区域截取面板 连同其上展开的菜单 窗口列表坐标原点在左上 AppKit 在左下 按主屏高度翻转
    @MainActor
    static func capturePanelRegion(_ panel: NSWindow) {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let rect = CGRect(x: panel.frame.minX, y: primaryHeight - panel.frame.maxY,
                          width: panel.frame.width, height: panel.frame.height)
        let region = "\(Int(rect.minX)),\(Int(rect.minY)),\(Int(rect.width)),\(Int(rect.height))"
        captureWithRetry(["-x", "-R\(region)"], "\(outDir)/panel-menu.png")
        print("shot panel-menu")
    }

    /// 按完整路径截单个窗口 窗口刚改过尺寸或刚重新显示时截取会瞬时失败 最多重试五次
    @MainActor
    static func shot(_ window: NSWindow, _ raw: String) {
        captureWithRetry(["-x", "-o", "-l", "\(window.windowNumber)"], raw, window: window)
    }

    /// 运行 screencapture 产物不存在则强制窗口绘制一帧后重试
    @MainActor
    static func captureWithRetry(_ arguments: [String], _ raw: String, window: NSWindow? = nil) {
        for _ in 0..<5 {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            proc.arguments = arguments + [raw]
            try? proc.run()
            proc.waitUntilExit()
            if FileManager.default.fileExists(atPath: raw) { return }
            window?.displayIfNeeded()
            Thread.sleep(forTimeInterval: 0.4)
        }
        fputs("截图失败 \(raw)\n", stderr)
    }

    /// 演示动图的一帧 进入该帧前应用的状态改动与该帧停留时长
    struct DemoFrame {

        /// 停留时长 秒
        let delay: Double

        /// 进入该帧前应用的状态改动
        let apply: () -> Void
    }

    /// 生成演示动图 小窗口依次演示 输入端口过滤 弹层确认 终止成功 清空搜索 无限循环
    @MainActor
    static func makeDemoGIF(_ model: AppModel, panel: NSWindow) {
        let framesDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("portlens-demo-\(UUID().uuidString)").path
        try? FileManager.default.createDirectory(atPath: framesDir, withIntermediateDirectories: true)

        // 每帧只改一处 让观众看清每一步 输入的几帧停留短 模拟打字节奏
        let steps: [DemoFrame] = [
            DemoFrame(delay: 1.4) {
                model.rows = DemoData.rows()
                model.panelView.query = ""
                model.selectedKey = nil
                model.panelConfirmRow = nil
                model.panelNotice = nil
            },
            DemoFrame(delay: 0.22) { model.panelView.query = "8" },
            DemoFrame(delay: 0.22) { model.panelView.query = "80" },
            DemoFrame(delay: 0.22) { model.panelView.query = "808" },
            DemoFrame(delay: 1.2) { model.panelView.query = "8080" },
            DemoFrame(delay: 1.5) {
                // 只摆出确认弹层 不走真实终止入口 演示编号可能撞上真实进程
                if let row = model.panelRows.first {
                    model.selectedKey = row.id
                    model.panelConfirmForce = false
                    model.panelConfirmRow = row
                }
            },
            DemoFrame(delay: 1.8) {
                let killed = model.panelConfirmRow
                model.panelConfirmRow = nil
                model.selectedKey = nil
                if let killed {
                    model.rows.removeAll { $0.id == killed.id }
                }
                model.showPanelNotice(.ok, text: String(localized: "已终止 \("java") 端口 \("8080") 已释放"))
            },
            DemoFrame(delay: 1.2) { model.panelView.query = "" },
            DemoFrame(delay: 1.4) { model.panelNotice = nil },
        ]

        // 设置窗口刚收起 应用可能已退到后台 先激活再显示面板 否则首帧截不到
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
        runDemoFrames(steps, index: 0, panel: panel, framesDir: framesDir) { frames in
            writeGIF(frames, to: gifPath ?? "")
            try? FileManager.default.removeItem(atPath: framesDir)
            panel.orderOut(nil)
            NSApp.terminate(nil)
        }
        }
    }

    /// 逐帧执行 改状态后等界面渲染完成再截图 全部截完后回调
    @MainActor
    static func runDemoFrames(_ steps: [DemoFrame], index: Int, panel: NSWindow, framesDir: String,
                              done: @escaping ([(image: CGImage, delay: Double)]) -> Void) {
        guard index < steps.count else {
            let frames = steps.indices.compactMap { i -> (image: CGImage, delay: Double)? in
                let url = URL(fileURLWithPath: "\(framesDir)/\(i).png") as CFURL
                guard let source = CGImageSourceCreateWithURL(url, nil),
                      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
                return (image, steps[i].delay)
            }
            done(frames)
            return
        }

        steps[index].apply()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            assertDemoData()
            shot(panel, "\(framesDir)/\(index).png")
            runDemoFrames(steps, index: index + 1, panel: panel, framesDir: framesDir, done: done)
        }
    }

    /// 演示动图画布 底色与预览图一致 窗口贴顶带圆角与投影 内容变少时窗口变矮 底部露出底色
    static func demoCanvas(_ image: CGImage, canvas: CGSize) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil, width: Int(canvas.width), height: Int(canvas.height),
            bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }

        // 底色 #F5F5F7
        context.setFillColor(CGColor(colorSpace: colorSpace, components: [CGFloat(245) / 255, CGFloat(245) / 255, CGFloat(247) / 255, 1])!)
        context.fill(CGRect(origin: .zero, size: canvas))

        // 坐标原点在左下 窗口贴顶 四周留白 20 像素
        let rect = CGRect(x: 20, y: canvas.height - 20 - CGFloat(image.height),
                          width: CGFloat(image.width), height: CGFloat(image.height))
        let shape = CGPath(roundedRect: rect, cornerWidth: 20, cornerHeight: 20, transform: nil)

        // 先按圆角形状画投影 再裁剪贴图 裁剪会连带裁掉投影 所以分两步
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -8), blur: 18,
                          color: CGColor(colorSpace: colorSpace, components: [0, 0, 0, 0.2])!)
        context.setFillColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, 1])!)
        context.addPath(shape)
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.addPath(shape)
        context.clip()
        context.draw(image, in: rect)
        context.restoreGState()
        return context.makeImage()
    }

    /// 把帧序列写成无限循环的 GIF 每帧按给定时长停留 统一画布后编码 用系统 ImageIO 不依赖第三方工具
    static func writeGIF(_ frames: [(image: CGImage, delay: Double)], to path: String) {
        // 窗口高度随内容变化 画布取最高一帧 每帧贴顶绘制
        let canvas = CGSize(width: CGFloat((frames.map { $0.image.width }.max() ?? 0) + 40),
                            height: CGFloat((frames.map { $0.image.height }.max() ?? 0) + 40))
        let images = frames.map { demoCanvas($0.image, canvas: canvas) ?? $0.image }
        let url = URL(fileURLWithPath: path) as CFURL
        guard let dest = CGImageDestinationCreateWithURL(url, UTType.gif.identifier as CFString, frames.count, nil) else { return }
        for (index, frame) in frames.enumerated() {
            var gif: [CFString: Any] = [kCGImagePropertyGIFDelayTime: frame.delay]

            // 循环次数写在首帧 0 表示无限循环
            if index == 0 {
                gif[kCGImagePropertyGIFLoopCount] = 0
            }
            CGImageDestinationAddImage(dest, images[index], [kCGImagePropertyGIFDictionary: gif] as CFDictionary)
        }
        guard CGImageDestinationFinalize(dest) else { return }
        ensureLoopForever(path)
        print("gif \(path) \(frames.count) 帧")
    }

    /// 确保 GIF 带无限循环扩展
    /// ImageIO 对循环次数 0 不输出 NETSCAPE 扩展 浏览器就按播一次处理 这里在全局颜色表后补插该扩展
    static func ensureLoopForever(_ path: String) {
        let url = URL(fileURLWithPath: path)
        guard let data = try? Data(contentsOf: url), data.count > 13 else { return }
        guard data.range(of: Data("NETSCAPE2.0".utf8)) == nil,
              data.prefix(3) == Data("GIF".utf8) else { return }
        let packed = data[10]
        var offset = 13
        if packed & 0x80 != 0 {
            offset += 3 * (1 << Int((packed & 0x07) + 1))
        }

        // 应用扩展 三字节引导 标识符十一字节 子块三个数据字节 循环次数全零表示无限 末尾结束符
        var ext = Data([0x21, 0xFF, 0x0B])
        ext.append(Data("NETSCAPE2.0".utf8))
        ext.append(Data([0x03, 0x01, 0x00, 0x00, 0x00]))
        var out = data
        out.insert(contentsOf: ext, at: offset)
        try? out.write(to: url)
    }

    /// 渲染小窗口到无边框宿主
    @MainActor
    static func panelWindow(_ model: AppModel) -> NSWindow {
        let host = NSHostingView(rootView: MenuBarPanelView().environment(model).frame(width: 400))
        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 300, width: 400, height: 560),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFront(nil)
        return window
    }

    /// 主流程 灌入演示数据 截主窗口 再交给小窗口流程
    static func main() {
        if CommandLine.arguments.count > 1 {
            outDir = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL.path
        }
        if CommandLine.arguments.count > 2 {
            gifPath = URL(fileURLWithPath: CommandLine.arguments[2]).standardizedFileURL.path
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let model = AppModel.shared
        // 演示模式 采集入口直接拒绝 可见性回调与时序变化都混不进真实进程
        // 调度器同时切手动 双保险
        model.demoMode = true
        model.setInterval(nil)
        // 界面仍按默认间隔显示 直接赋值不经过 setInterval 调度器保持停用
        model.interval = 2
        WindowManager.shared.attach(model: model)
        model.openMainWindow = { _ in WindowManager.shared.show(selecting: nil) }
        model.openSettingsWindow = { WindowManager.shared.showSettings() }
        model.closePanelWindow = {}
        model.panelPresented = true
        // 语言卡的分段高亮与本次渲染语言保持一致 否则英文图里高亮停在跟随系统
        // language 经单例接管 工具内直接写单例 避免触发应用内的重启流程
        L10n.shared.apply(UserDefaults.standard.stringArray(forKey: "AppleLanguages")?.first == "en" ? "en" : "zh-Hans")

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            let rows = DemoData.rows()
            model.rows = rows
            model.firstLoad = false
            model.lastRefresh = Date()
            // 关闭刷新闸门 截图期间不再自动采集 否则演示数据会被真实进程覆盖
            model.panelPresented = false
            model.openMain(selecting: nil)
            if let target = rows.first(where: { $0.port == 8080 }) {
                model.inspectorOpen = true
                model.selectedKey = target.id
                model.pendingScrollKey = nil
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            if let w = NSApp.windows.first(where: { $0.identifier?.rawValue == "PortLensMain" }) {
                capture(w, "main")
                w.orderOut(nil)
            }
            capturePanel(model)
        }
        app.run()
    }

    /// 小窗口三张图 列表 通知 右键菜单 完成后交给设置图
    @MainActor
    static func capturePanel(_ model: AppModel) {
        let panel = panelWindow(model)
        if model.panelRows.count > 8 { model.selectFromPanel(model.panelRows[8]) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            capture(panel, "panel")
            model.showPanelNotice(.warn,
                text: String(localized: "\("node") 被重新拉起 端口 \(String(3000)) 仍占用"),
                advice: String(localized: "新 PID \(String(2091)) 由主程序托管 在此终止无效 需退出其主程序"))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                capture(panel, "panel-notice")
                // 右键菜单是独立的弹出窗口 演示渲染带不出来 用系统菜单摆一份相同的 先清掉通知
                model.panelNotice = nil
                captureMenu(model, panel: panel) {
                    panel.orderOut(nil)
                    captureSettingsThenGIF(model, panel: panel)
                }
            }
        }
    }

    /// 设置图之后 传了动图路径就继续录小窗口帧序列 否则结束
    @MainActor
    static func captureSettingsThenGIF(_ model: AppModel, panel: NSWindow) {
        model.openSettings()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            if let w = NSApp.windows.first(where: { $0.identifier?.rawValue == "PortLensSettings" }) {
                // 菜单取消跟踪后应用可能已退到后台 设置图必须是键窗口 否则标题栏与开关都是非活动态
                captureWhenKey(w, attempts: 12) {
                    w.orderOut(nil)
                    captureAfterSettings(model, panel: panel)
                }
                return
            }
            captureAfterSettings(model, panel: panel)
        }
    }

    /// 等窗口真正成为键窗口再截 激活是异步的 刚启动的进程可能要等一会 最多等指定次数 每次 0.2 秒
    @MainActor
    static func captureWhenKey(_ window: NSWindow, attempts: Int, done: @escaping () -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        if window.isKeyWindow || attempts <= 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                capture(window, "settings")
                done()
            }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            captureWhenKey(window, attempts: attempts - 1, done: done)
        }
    }

    /// 设置图之后 传了动图路径就继续录小窗口帧序列 否则结束
    @MainActor
    static func captureAfterSettings(_ model: AppModel, panel: NSWindow) {
        if gifPath != nil {
            makeDemoGIF(model, panel: panel)
        } else {
            NSApp.terminate(nil)
        }
    }
}
