import AppKit
import Observation
import SwiftUI

/// 键盘焦点所在的面板 决定快捷键路由
enum KeySurface {

    /// 无聚焦面板
    case none

    /// 主窗口
    case main

    /// 菜单栏小窗口
    case panel
}

/// 单个窗口的视图状态 搜索词与筛选 每处窗口各持一份 互不影响
struct WindowViewState: Equatable {

    /// 搜索词
    var query = ""

    /// 协议筛选
    var protoFilter: ProtoFilter = .all

    /// 属主筛选
    var ownerFilter: OwnerFilter = .all

    /// 是否存在搜索或筛选
    var isFiltered: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty || protoFilter != .all || ownerFilter != .all
    }
}

/// 应用视图模型 两处窗口共用同一份快照与选中行 搜索与筛选各自独立
@MainActor
@Observable
final class AppModel {

    /// 全部端口行
    var rows: [PortRow] = []

    /// 首次加载未完成
    var firstLoad = true

    /// 最近一次采集失败的原因 成功时为空
    var loadError: String?

    /// 上次成功采集时刻
    var lastRefresh: Date?

    /// 采集中
    var collecting = false

    /// 主窗口视图状态 搜索词与筛选独立于小窗口
    var mainView = WindowViewState()

    /// 小窗口视图状态 搜索词与筛选独立于主窗口
    var panelView = WindowViewState()

    /// 设置里的默认协议筛选 持久化 仅作为两处窗口启动时的初值
    var defaultProtoFilter: ProtoFilter = UserDefaults.standard.string(forKey: "defaultProtoFilter").flatMap(ProtoFilter.init(rawValue:)) ?? .all {
        didSet {
            UserDefaults.standard.set(defaultProtoFilter.rawValue, forKey: "defaultProtoFilter")
        }
    }

    /// 设置里的默认属主筛选 持久化 仅作为两处窗口启动时的初值
    var defaultOwnerFilter: OwnerFilter = UserDefaults.standard.string(forKey: "defaultOwnerFilter").flatMap(OwnerFilter.init(rawValue:)) ?? .all {
        didSet {
            UserDefaults.standard.set(defaultOwnerFilter.rawValue, forKey: "defaultOwnerFilter")
        }
    }

    /// 自动刷新间隔秒 空表示手动 持久化 存储用负数表示手动 无存储时默认 2
    var interval: Int? = {
        guard UserDefaults.standard.object(forKey: "refreshInterval") != nil else { return 2 }
        let raw = UserDefaults.standard.integer(forKey: "refreshInterval")
        return raw < 0 ? nil : max(1, raw)
    }() {
        didSet {
            UserDefaults.standard.set(interval ?? -1, forKey: "refreshInterval")
        }
    }

    /// 登录后自动启动 持久化 无存储时默认开启 实际注册由应用层按此值执行
    var launchAtLogin: Bool = UserDefaults.standard.object(forKey: "launchAtLogin") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(launchAtLogin, forKey: "launchAtLogin")
        }
    }

    /// 界面语言 system 跟随系统 其余为语言标识 持久化 切换后需重启生效
    var language: String = UserDefaults.standard.string(forKey: "language") ?? "system" {
        didSet {
            UserDefaults.standard.set(language, forKey: "language")
        }
    }

    /// 确认切换界面语言 写 AppleLanguages 覆盖 跟随系统时移除覆盖 由独立 shell 进程在本进程退出后重新拉起
    /// 语言解析依赖包内的 lproj 目录 必须重启进程 不能热切换
    func setLanguage(_ raw: String) {
        guard raw != language else { return }
        language = raw
        if raw == "system" {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([raw], forKey: "AppleLanguages")
        }

        // 偏好默认异步落盘 显式同步一次 保证新进程读到所选语言
        UserDefaults.standard.synchronize()
        // shell 是独立进程 本进程退出后由 launchd 接管 睡一秒等退出完成再拉起
        // 不用 NSWorkspace 的 openApplication 它随本进程终止而被取消 应用退出后不会回来
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", "sleep 1; open \"\(Bundle.main.bundlePath)\""]
        try? proc.run()
        NSApp.terminate(nil)
    }

    /// 登录项注册由应用层注入 设置开关变化时调用
    var applyLaunchAtLogin: (Bool) -> Void = { _ in }

    /// 全局热键组合 空表示停用 持久化 无存储时默认停用
    var hotKey: HotKeyCombo? = UserDefaults.standard.data(forKey: "globalHotKey")
        .flatMap { try? JSONDecoder().decode(HotKeyCombo.self, from: $0) } {
        didSet {
            if let hotKey, let data = try? JSONEncoder().encode(hotKey) {
                UserDefaults.standard.set(data, forKey: "globalHotKey")
            } else {
                UserDefaults.standard.removeObject(forKey: "globalHotKey")
            }
        }
    }

    /// 全局热键注册由应用层注入 返回空表示成功 否则返回失败原因
    var applyHotKey: (HotKeyCombo?) -> String? = { _ in nil }

    /// 全局热键最近一次注册失败的原因 空表示正常 只在设置窗口显示
    var hotKeyError: String?

    /// 小窗口列表高度 点数 持久化 由拖动把手改写 无存储或存储非法时默认 338
    var panelListHeight: Double = {
        guard let raw = UserDefaults.standard.object(forKey: "panelListHeight") as? Double, raw.isFinite, raw > 0 else { return 338 }
        return raw
    }() {
        didSet {
            UserDefaults.standard.set(panelListHeight, forKey: "panelListHeight")
        }
    }

    /// 排序键
    var sortKey: SortKey = .port

    /// 升序标记
    var sortAscending = true

    /// 选中的行键 两处窗口共用
    var selectedKey: String?

    /// 打开主窗口后要滚动到的行键
    var pendingScrollKey: String?

    /// 详情面板展开
    var inspectorOpen = false

    /// 主窗口可见
    var mainVisible = false

    /// 小窗口打开
    var panelPresented = false

    /// 是否有可见界面 小窗口打开或主窗口可见且应用活跃 采集与走秒共用此门控
    var surfaceVisible: Bool {
        panelPresented || (mainVisible && NSApp.isActive)
    }

    /// 主窗口终止中的行键
    var killBusyKey: String?

    /// 小窗口确认弹层对应的行 弹层显示时非空
    var panelConfirmRow: PortRow?

    /// 小窗口确认弹层是否为强制终止
    var panelConfirmForce = false

    /// 小窗口终止中的行键
    var panelBusyKey: String?

    /// 小窗口底部通知
    var panelNotice: NoticeData?

    /// 主窗口通知
    var notice: NoticeData?

    /// 通知被悬停 暂停自动消失
    var noticeHovered = false

    /// 用于时长显示的当前时刻 界面可见时每秒更新
    var now = Date()

    /// 主窗口搜索框聚焦信号
    var mainFocusToken = 0

    /// 小窗口搜索框聚焦信号
    var panelFocusToken = 0

    /// 进程信息库
    private let store: ProcessStore

    /// 快照构建器
    private let builder: SnapshotBuilder

    /// 终止流程执行器
    private let terminator: ProcessTerminator

    /// 刷新调度器
    private let scheduler = RefreshScheduler()

    /// 单飞采集任务 防重入
    private var collectTask: Task<Void, Never>?

    /// 采集请求在任务进行中到达 任务完成后补采一次
    private var pendingCollect = false

    /// 上一份快照的行键集合 用于新行差量
    private var previousKeys: Set<String> = []

    /// 通知自动消失任务
    private var noticeTask: Task<Void, Never>?

    /// 小窗口通知自动消失任务
    private var panelNoticeTask: Task<Void, Never>?

    /// 每秒更新当前时刻的任务 无可见界面时不走秒
    private var tickTimer: Timer?

    /// 打开主窗口的闭包 由应用层注入 避免依赖界面实现
    var openMainWindow: (String?) -> Void = { _ in }

    /// 打开设置窗口的闭包 由应用层注入
    var openSettingsWindow: () -> Void = {}

    /// 收起菜单栏小窗口的闭包 由应用层注入
    var closePanelWindow: () -> Void = {}

    /// 初始化数据层并启动调度 首次采集立即开始 临时筛选取设置默认值
    init() {
        store = ProcessStore()
        builder = SnapshotBuilder(store: store)
        terminator = ProcessTerminator(store: store)
        // 小窗口的筛选初值取设置里的默认值 此后独立 主窗口不受设置影响 固定从全部开始
        panelView.protoFilter = defaultProtoFilter
        panelView.ownerFilter = defaultOwnerFilter
        scheduler.gate = { [weak self] in
            guard let self else { return false }
            return self.surfaceVisible
        }
        scheduler.fire = { [weak self] in
            self?.collect()
        }
        // 调度器间隔取持久化的设置值 手动模式为 0
        scheduler.interval = TimeInterval(interval ?? 0)
        scheduler.start()
        tickTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            Task { @MainActor [weak self] in
                guard let self, self.surfaceVisible else { return }
                self.now = Date()
            }
        }
        collect()
    }

    /// 过滤 排序后的可见行 按主窗口视图状态
    var viewRows: [PortRow] {
        visibleRows(for: mainView)
    }

    /// 小窗口可见行 按小窗口视图状态
    var panelRows: [PortRow] {
        visibleRows(for: panelView)
    }

    /// 按窗口视图状态求可见行 排序时无值行始终排末尾
    private func visibleRows(for state: WindowViewState) -> [PortRow] {
        let terms = SearchFilter.parse(state.query)
        let mine = Int(getuid())
        var visible = rows.filter { row in
            switch state.protoFilter {
            case .all: break
            case .tcp: if row.proto != "TCP" { return false }
            case .udp: if row.proto != "UDP" { return false }
            }
            switch state.ownerFilter {
            case .all: break
            case .mine: if row.process?.uid != mine { return false }
            case .root: if row.process?.uid != 0 { return false }
            }
            if !SearchFilter.matches(row, terms: terms) { return false }
            return true
        }
        visible.sort { a, b in
            let forward = sortAscending
            switch sortKey {
            case .port:
                return forward ? a.port < b.port : a.port > b.port
            case .pid:
                return compareOptional(a.pid, b.pid, forward: forward)
            case .rss:
                return compareOptional(a.process?.rssKB, b.process?.rssKB, forward: forward)
            case .up:
                return compareOptional(a.process?.start, b.process?.start, forward: forward)
            }
        }
        return visible
    }

    /// 选中行
    var selectedRow: PortRow? {
        guard let selectedKey else { return nil }
        return rows.first { $0.id == selectedKey }
    }

    /// 统计文本 端口数按唯一端口计 root 数按唯一进程计
    var summaryText: String {
        let ports = Set(rows.map(\.port)).count
        let root = Set(rows.filter { $0.process?.uid == 0 && !$0.exited }.map(\.pid)).count
        let exited = rows.filter(\.exited).count
        var parts = [String(localized: "\(String(ports)) 个端口")]
        if root > 0 { parts.append(String(localized: "\(String(root)) 个属于 root")) }
        if exited > 0 { parts.append(String(localized: "\(String(exited)) 个进程已退出")) }
        if isFiltered { parts.append(String(localized: "共 \(String(rows.count)) 行")) }
        return parts.joined(separator: " · ")
    }

    /// 小窗口头部统计文本
    var panelSummaryText: String {
        let ports = Set(rows.map(\.port)).count
        let root = Set(rows.filter { $0.process?.uid == 0 && !$0.exited }.map(\.pid)).count
        if root > 0 { return String(localized: "\(String(ports)) 个端口 · \(String(root)) 个属于 root") }
        return String(localized: "\(String(ports)) 个端口")
    }

    /// 主窗口是否存在搜索或筛选
    var isFiltered: Bool {
        mainView.isFiltered
    }

    /// 小窗口是否存在搜索或筛选
    var panelIsFiltered: Bool {
        panelView.isFiltered
    }

    /// 状态栏右侧文本 自动刷新关闭时写明
    var refreshText: String {
        var text = ""
        if let interval {
            text = String(localized: "每 \(String(interval)) 秒自动刷新")
        } else {
            text = String(localized: "自动刷新已关闭")
        }
        if let lastRefresh {
            text += String(localized: " · 上次更新 ") + Format.ago(lastRefresh, now: now)
        }
        return text
    }

    /// 过时横幅文本 采集失败且仍有旧数据时展示
    var staleText: String? {
        guard loadError != nil, !rows.isEmpty, let lastRefresh else { return nil }
        return String(localized: "数据可能已过时 · 上次成功更新 ") + Format.ago(lastRefresh, now: now)
    }

    /// 键盘焦点所在面板 按主窗口为键窗口优先判断
    var keySurface: KeySurface {
        if let keyWindow = NSApp.keyWindow,
           keyWindow.identifier?.rawValue == "PortLensMain" {
            return .main
        }
        if panelPresented { return .panel }
        return .none
    }

    /// 触发一次采集 单飞防重入 忙态至少展示最短时长 避免刷新图标一闪而过
    func collect() {
        guard collectTask == nil else {
            pendingCollect = true
            return
        }
        collecting = true
        collectTask = Task { [weak self] in
            guard let self else { return }
            let started = Date()
            let snapshot = await self.builder.collect(previousKeys: self.previousKeys)
            if !Task.isCancelled {
                self.apply(snapshot)
            }
            let remain = 0.45 - Date().timeIntervalSince(started)
            if remain > 0 {
                try? await Task.sleep(nanoseconds: UInt64(remain * 1_000_000_000))
            }
            self.collecting = false
            self.collectTask = nil
            // 采集期间又有刷新请求到 达成后补采一次 覆盖终止后立即刷新
            if self.pendingCollect {
                self.pendingCollect = false
                self.collect()
            }
        }
    }

    /// 终止后立即刷新 无可见性门控 直接采集并重置自动刷新计时
    func refreshAfterKill() {
        scheduler.reset()
        collect()
    }

    /// 手动刷新 立即采集并重置自动刷新计时
    func refreshNow() {
        guard keySurface != .none || firstLoad else { return }
        scheduler.reset()
        collect()
    }

    /// 门控打开时补一次采集 用于小窗口打开或主窗口重新可见
    func refreshOnVisible() {
        guard panelPresented || mainVisible else { return }
        // 重新可见先更新当前时刻 补齐界面隐藏期间冻结的走秒
        now = Date()
        guard collectTask == nil else { return }
        if let lastRefresh, now.timeIntervalSince(lastRefresh) < Double(interval ?? 2) { return }
        collect()
    }

    /// 应用采集结果 失败时保留旧数据并写明原因
    private func apply(_ snapshot: Snapshot?) {
        if let snapshot {
            previousKeys = Set(snapshot.rows.map(\.id))
            rows = snapshot.rows
            lastRefresh = snapshot.takenAt
            loadError = nil
            firstLoad = false
            if selectedKey != nil, !rows.contains(where: { $0.id == selectedKey }) {
                selectedKey = nil
                inspectorOpen = false
            }
            if let pending = pendingScrollKey, rows.contains(where: { $0.id == pending }) {
                selectedKey = pending
                pendingScrollKey = nil
            }
            scheduleIconWarmup()
        } else {
            loadError = String(localized: "netstat 未在 2 秒内返回，已放弃本次刷新。")
            LogFactory.refresh.error("collect failed keep old snapshot")
        }
    }

    /// 表格点击选中 自动展开详情面板
    func selectFromTable(_ key: String?) {
        if key != nil {
            inspectorOpen = true
        }
        selectedKey = key
    }

    /// 小窗口单击选中 不展开详情面板
    func selectFromPanel(_ row: PortRow) {
        selectedKey = row.id
    }

    /// 双击行或按钮打开主窗口 带入选中行 详情面板不展开
    func openMain(selecting key: String?) {
        selectedKey = key
        pendingScrollKey = key
        panelPresented = false
        openMainWindow(key)
    }

    /// 菜单命令打开主窗口 带入当前选中
    func openMainFromMenu() {
        openMain(selecting: selectedKey)
    }

    /// 打开设置窗口 快捷键与小窗口齿轮共用入口
    func openSettings() {
        openSettingsWindow()
    }

    /// 分批预热应用图标 避免主窗口首次渲染时逐行同步读盘
    private func scheduleIconWarmup() {
        let records = rows.compactMap(\.process).filter { $0.kind == "app" }
        // 进程消失时释放其图标缓存 防止常驻数天后持续增长
        let iconKeys = Set(rows.compactMap(\.process).map { $0.uniqKey.flatMap { $0.isEmpty ? nil : $0 } ?? "\($0.pid)" })
        ProcessStoreIconCache.shared.trimIcons(keeping: iconKeys)
        guard !records.isEmpty else { return }
        var index = 0
        // 每批四个 走完一批让出一次主线程 命中缓存的记录零开销跳过
        func step() {
            let end = min(index + 4, records.count)
            while index < end {
                _ = ProcessStoreIconCache.shared.icon(for: records[index])
                index += 1
            }
            if index < records.count {
                DispatchQueue.main.async { step() }
            }
        }
        step()
    }

    /// 应用排序指令 由表头点击驱动
    func applySortOrder(_ key: SortKey, ascending: Bool) {
        sortKey = key
        sortAscending = ascending
    }

    /// 聚焦当前面板的搜索框 快捷键统一入口
    func focusSearch() {
        switch keySurface {
        case .main: mainFocusToken += 1
        case .panel: panelFocusToken += 1
        case .none: break
        }
    }

    /// 终止选中行 快捷键入口
    func requestKillSelected() {
        guard keySurface == .main, let row = selectedRow else { return }
        requestKill(row)
    }

    /// 主窗口发起终止 确认对话框默认按钮为取消
    func requestKill(_ row: PortRow) {
        guard !row.exited, killBusyKey == nil else { return }
        if ProcessTerminator.isProtected(pid: row.pid, name: row.process?.name, exe: row.process?.exe) {
            showNotice(.error, text: String(localized: "系统关键进程 不允许终止"))
            return
        }
        let confirmed = ConfirmDialogs.confirmKill(row, ports: portsOf(pid: row.pid))
        guard confirmed else { return }
        runKill(row, force: false)
    }

    /// 主窗口执行终止 流程结束后给通知并刷新
    private func runKill(_ row: PortRow, force: Bool) {
        let key = row.id
        killBusyKey = key
        Task { [weak self] in
            guard let self else { return }
            let outcome = await self.terminator.terminate(row: row, force: force)
            self.killBusyKey = nil
            self.handleOutcome(row: row, outcome: outcome)
        }
    }

    /// 处理主窗口终止结果 超时时征询是否强制
    private func handleOutcome(row: PortRow, outcome: KillOutcome) {
        let name = row.process?.name ?? String(localized: "进程")
        switch outcome {
        case .ok:
            let ports = portsOf(pid: row.pid)
            showNotice(.ok, text: String(localized: "已终止 \(name) 端口 \(Format.ports(ports)) 已释放"))
            refreshAfterKill()
        case .respawned(let name, let pid):
            showNotice(.warn,
                       text: String(localized: "\(name) 被重新拉起 端口 \(String(row.port)) 仍占用"),
                       advice: String(localized: "新 PID \(String(pid)) 由主程序托管 在此终止无效 需退出其主程序"))
            refreshAfterKill()
        case .cancelledAuth:
            showNotice(.info, text: String(localized: "已取消授权，未终止任何进程。"))
        case .timeout:
            if ConfirmDialogs.confirmTimeout(row) {
                runKill(row, force: true)
            }
        case .aborted(let reason):
            showNotice(.error, text: String(localized: "无法终止 \(name)：\(reason)。"))
        case .failed(let reason):
            showNotice(.error, text: String(localized: "无法终止 \(name)：\(reason)"))
        }
    }

    /// 小窗口发起终止 在窗口内展示确认弹层
    func panelRequestKill(_ row: PortRow) {
        guard !row.exited else { return }
        if ProcessTerminator.isProtected(pid: row.pid, name: row.process?.name, exe: row.process?.exe) {
            showPanelNotice(.error, text: String(localized: "系统关键进程 不允许终止"))
            return
        }
        panelConfirmForce = false
        panelConfirmRow = row
    }

    /// 确认小窗口弹层 执行终止
    func panelConfirmDialog() {
        guard let row = panelConfirmRow else { return }
        let force = panelConfirmForce
        panelConfirmRow = nil
        panelConfirmForce = false
        panelRunKill(row, force: force)
    }

    /// 取消小窗口确认弹层
    func panelCancelDialog() {
        panelConfirmRow = nil
        panelConfirmForce = false
    }

    /// 小窗口执行终止 忙态标记 流程结束后处理结果
    private func panelRunKill(_ row: PortRow, force: Bool) {
        panelBusyKey = row.id
        Task { [weak self] in
            guard let self else { return }
            let outcome = await self.terminator.terminate(row: row, force: force)
            self.panelBusyKey = nil
            self.handlePanelOutcome(row: row, outcome: outcome, force: force)
        }
    }

    /// 处理小窗口终止结果 未响应时弹窗征询是否强制
    private func handlePanelOutcome(row: PortRow, outcome: KillOutcome, force: Bool) {
        let name = row.process?.name ?? String(localized: "进程")
        switch outcome {
        case .ok:
            let ports = portsOf(pid: row.pid)
            showPanelNotice(.ok, text: String(localized: "已终止 \(name) 端口 \(Format.ports(ports)) 已释放"))
            refreshAfterKill()
        case .respawned(let name, let pid):
            showPanelNotice(.warn,
                            text: String(localized: "\(name) 被重新拉起 端口 \(String(row.port)) 仍占用"),
                            advice: String(localized: "新 PID \(String(pid)) 由主程序托管 在此终止无效 需退出其主程序"))
            refreshAfterKill()
        case .cancelledAuth:
            showPanelNotice(.info, text: String(localized: "已取消授权，未终止任何进程。"))
        case .timeout:
            if force {
                showPanelNotice(.error, text: String(localized: "进程不响应强制信号，无法终止。"))
            } else {
                panelConfirmForce = true
                panelConfirmRow = row
            }
        case .aborted(let reason):
            showPanelNotice(.error, text: String(localized: "无法终止：\(reason)。"))
        case .failed(let reason):
            showPanelNotice(.error, text: String(localized: "无法终止：\(reason)"))
        }
    }

    /// 主窗口 Esc 依次处理 收起详情 取消选择
    func exitCommandFromMain() {
        if inspectorOpen {
            inspectorOpen = false
        } else if selectedKey != nil {
            selectedKey = nil
        }
    }

    /// 方向键移动小窗口选中 越界即停 无选中时按下取首行或末行
    /// 小窗口方向键移动选中 按小窗口自己的列表 左右方向不处理
    func moveSelection(_ direction: MoveCommandDirection) {
        // 左右无语义 直接忽略 显式写出以消除非穷尽警告
        guard direction == .up || direction == .down else { return }
        let list = panelRows
        guard !list.isEmpty else { return }
        let index = list.firstIndex { $0.id == selectedKey }
        let next: Int
        switch direction {
        case .up:
            next = index.map { $0 - 1 } ?? list.count - 1
        case .down:
            next = index.map { $0 + 1 } ?? 0
        default:
            return
        }
        if next < 0 || next >= list.count { return }
        selectedKey = list[next].id
    }

    /// 小窗口 Esc 依次处理 取消确认弹层 清空搜索 关闭小窗口
    func exitCommandFromPanel() {
        if panelConfirmRow != nil {
            panelCancelDialog()
        } else if !panelView.query.trimmingCharacters(in: .whitespaces).isEmpty {
            panelView.query = ""
        } else {
            panelPresented = false
            closePanelWindow()
        }
    }

    /// 显示主窗口通知 6 秒后自动消失 悬停时暂停
    func showNotice(_ kind: NoticeKind, text: String, advice: String? = nil) {
        notice = NoticeData(kind: kind, text: text, advice: advice)
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard let self, !Task.isCancelled else { return }
            self.notice = nil
        }
    }

    /// 通知悬停状态变化 悬停时暂停自动消失
    func setNoticeHovered(_ hovered: Bool) {
        noticeHovered = hovered
        if hovered {
            noticeTask?.cancel()
        } else if notice != nil {
            noticeTask?.cancel()
            noticeTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                guard let self, !Task.isCancelled else { return }
                self.notice = nil
            }
        }
    }

    /// 显示小窗口底部通知 6 秒后恢复提示文字
    func showPanelNotice(_ kind: NoticeKind, text: String, advice: String? = nil) {
        panelNotice = NoticeData(kind: kind, text: text, advice: advice)
        panelNoticeTask?.cancel()
        panelNoticeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard let self, !Task.isCancelled else { return }
            self.panelNotice = nil
        }
    }

    /// 拷贝 kill 命令 root 进程带 sudo
    /// 拷贝排查命令 进程已退出时编号不可信 只拷贝查询命令不拷贝 kill
    func copyKillCommand(_ row: PortRow) {
        let command: String
        if row.exited {
            // 编号不可信 改为按端口查当前占用者
            command = lsofCommand(row)
        } else {
            let isMine = row.process?.uid == Int(getuid())
            command = isMine ? "kill -TERM \(row.pid)" : "sudo kill -TERM \(row.pid)"
        }
        copyToClipboard(command, notice: row.exited ? String(localized: "已拷贝排查命令。") : String(localized: "已拷贝 kill 命令。"))
    }

    /// 在 Finder 中显示可执行文件
    func revealInFinder(_ row: PortRow) {
        guard let exe = row.process?.exe else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: exe)])
    }

    /// 按端口查当前占用者的 lsof 命令 协议不同参数不同 TCP 只列监听
    func lsofCommand(_ row: PortRow) -> String {
        row.proto == "UDP"
            ? "lsof -nP -iUDP:\(row.port)"
            : "lsof -nP -iTCP:\(row.port) -sTCP:LISTEN"
    }

    /// 拷贝文本到剪贴板 小窗口为键面时在底部通知 否则在主窗口通知
    func copyToClipboard(_ text: String, notice: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        // 右键菜单两处窗口共用 通知跟随发起拷贝的窗口
        if keySurface == .panel {
            showPanelNotice(.info, text: notice)
        } else {
            showNotice(.info, text: notice)
        }
    }

    /// 在默认浏览器中打开本地端口
    func openInBrowser(_ row: PortRow) {
        guard let url = URL(string: "http://localhost:\(row.port)") else { return }
        NSWorkspace.shared.open(url)
    }

    /// 小窗口打开状态变化 打开时补一次采集
    func setPanelPresented(_ presented: Bool) {
        if panelPresented == presented { return }
        panelPresented = presented
        if presented {
            refreshOnVisible()
        }
    }

    /// 主窗口可见状态变化 重新可见时补一次采集
    func setMainVisible(_ visible: Bool) {
        if mainVisible == visible { return }
        mainVisible = visible
        if visible {
            refreshOnVisible()
        }
    }

    /// 设置间隔 手动模式不自动采集
    func setInterval(_ seconds: Int?) {
        interval = seconds
        scheduler.interval = TimeInterval(seconds ?? 0)
        if seconds != nil {
            scheduler.reset()
        }
    }

    /// 设置小窗口默认协议筛选 持久化 小窗口无筛选控件 故立即同步到当前小窗口
    func setDefaultProtoFilter(_ filter: ProtoFilter) {
        defaultProtoFilter = filter
        panelView.protoFilter = filter
    }

    /// 设置小窗口默认属主筛选 持久化 小窗口无筛选控件 故立即同步到当前小窗口
    func setDefaultOwnerFilter(_ filter: OwnerFilter) {
        defaultOwnerFilter = filter
        panelView.ownerFilter = filter
    }

    /// 设置登录后自动启动 持久化 并立即注册或注销登录项 失败时回滚开关
    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLogin = enabled
        applyLaunchAtLogin(enabled)
    }

    /// 登录项注册失败时回滚开关 并给出通知
    func launchAtLoginFailed(_ enabled: Bool) {
        launchAtLogin = !enabled
        showNotice(.error, text: String(localized: "登录项设置失败 请到系统设置的登录项与扩展里手动调整"))
    }

    /// 设置全局热键 持久化并立即注册 注册失败时回滚到原组合 并把原组合注册回去
    func setHotKey(_ combo: HotKeyCombo?) {
        let previous = hotKey
        hotKey = combo
        if let error = applyHotKey(combo) {
            hotKey = previous
            hotKeyError = error
            // 原组合也注册失败时 改显示它的原因
            if let again = applyHotKey(previous) {
                hotKeyError = again
            }

            return
        }

        hotKeyError = nil
    }

    /// 让主窗口搜索框获得焦点
    func focusMainSearch() {
        mainFocusToken += 1
    }

    /// 清除主窗口搜索与筛选 回到全部
    func clearFilters() {
        mainView.query = ""
        mainView.protoFilter = .all
        mainView.ownerFilter = .all
    }

    /// 进程占用的全部端口 同进程多行合并展示
    func portsOf(pid: Int) -> [Int] {
        let set = Set(rows.filter { $0.pid == pid }.map(\.port))
        return set.sorted()
    }

    /// 可选值比较 无值行始终排在末尾
    private func compareOptional<T: Comparable>(_ a: T?, _ b: T?, forward: Bool) -> Bool {
        switch (a, b) {
        case (nil, nil): return false
        case (nil, _): return false
        case (_, nil): return true
        case (.some(let x), .some(let y)): return forward ? x < y : x > y
        }
    }
}
