import AppKit
import SwiftUI

/// README 截图生成工具 用演示数据渲染三个窗口 不含真实进程
/// 用法 先 ./build.sh 再 swiftc 同应用源文件一起编译本项目文件 运行时传输出目录
/// 生成 main panel panel-notice settings 四张图 自动裁掉窗口阴影边距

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

/// 截图工具
@main
struct ScreenshotTool {

    /// 输出目录 绝对路径 避免受运行时工作目录影响
    static var outDir = FileManager.default.currentDirectoryPath + "/docs/screenshots"

    /// 截单个窗口 裁掉阴影边距
    @MainActor
    static func capture(_ window: NSWindow, _ name: String) {
        let raw = "\(outDir)/\(name).png"
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        proc.arguments = ["-x", "-o", "-l", "\(window.windowNumber)", raw]
        try? proc.run()
        proc.waitUntilExit()
        // -o 参数已去阴影 无需二次裁剪
        print("shot \(name)")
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

    /// 依次截图
    static func main() {
        if CommandLine.arguments.count > 1 {
            outDir = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL.path
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let model = AppModel.shared
        WindowManager.shared.attach(model: model)
        model.openMainWindow = { _ in WindowManager.shared.show(selecting: nil) }
        model.openSettingsWindow = { WindowManager.shared.showSettings() }
        model.closePanelWindow = {}
        model.panelPresented = true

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
            }
            NSApp.windows.first(where: { $0.identifier?.rawValue == "PortLensMain" })?.orderOut(nil)
            let panel = panelWindow(model)
            if model.panelRows.count > 8 { model.selectFromPanel(model.panelRows[8]) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                capture(panel, "panel")
                model.showPanelNotice(.warn,
                    text: "node 被重新拉起 端口 3000 仍占用",
                    advice: "新 PID 2091 由主程序托管 在此终止无效 需退出其主程序")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    capture(panel, "panel-notice")
                    panel.orderOut(nil)
                    model.openSettings()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                        if let w = NSApp.windows.first(where: { $0.identifier?.rawValue == "PortLensSettings" }) {
                            capture(w, "settings")
                        }
                        app.terminate(nil)
                    }
                }
            }
        }
        app.run()
    }
}
