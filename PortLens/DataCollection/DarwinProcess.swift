import Darwin
import Foundation

/// Darwin 系统接口封装 进程信息 内存 端口归属
enum DarwinProcess {

    /// kinfo_proc 结构体字节数 已实测
    private static let kinfoSize = 648

    /// socket_fdinfo 结构体字节数 已实测
    private static let socketInfoSize = 792

    /// 本机字节读取辅助 绕开 Swift 对 C 联合体的导入限制
    private static func read<T>(_ data: Data, offset: Int, as type: T.Type) -> T {
        data.withUnsafeBytes { raw in
            raw.loadUnaligned(fromByteOffset: offset, as: type)
        }
    }

    /// kinfo_proc 解析结果
    struct KInfo {

        /// 进程编号
        var pid: Int = 0

        /// 进程名 截断到 16 字符
        var comm: String = ""

        /// 真实用户编号
        var ruid: Int = 0

        /// 有效用户编号
        var uid: Int = 0

        /// 父进程编号
        var ppid: Int = 0

        /// 绝对启动时刻 Unix 秒
        var startSeconds: Int64 = 0

        /// 进程状态 等于 5 为僵尸 已退出但未被父进程回收
        var stat: UInt8 = 0
    }

    /// 查询进程基础信息 任意进程可读 进程不存在返回 nil
    static func info(pid: Int) -> KInfo? {
        var buffer = Data(count: kinfoSize)
        var size = kinfoSize
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, Int32(pid)]
        let result = buffer.withUnsafeMutableBytes { raw in
            sysctl(&mib, 4, raw.baseAddress, &size, nil, 0)
        }
        guard result == 0, size >= kinfoSize else { return nil }
        var item = KInfo()
        item.pid = Int(read(buffer, offset: 40, as: Int32.self))
        // 按编号查询时编号必须吻合 不吻合说明布局错位 按失败处理
        guard item.pid == pid else {
            LogFactory.collect.error("kinfo pid mismatch \(pid)")
            return nil
        }
        let commBytes = buffer.subdata(in: 243..<243 + 16)
        item.comm = String(data: commBytes, encoding: .utf8)?
            .split(separator: "\0").first.map(String.init) ?? ""
        item.ruid = Int(read(buffer, offset: 392, as: UInt32.self))
        item.uid = Int(read(buffer, offset: 420, as: UInt32.self))
        item.ppid = Int(read(buffer, offset: 560, as: Int32.self))
        item.startSeconds = read(buffer, offset: 0, as: Int64.self)
        item.stat = read(buffer, offset: 36, as: UInt8.self)
        return item
    }

    /// 进程是否真正存活 僵尸状态视为已退出 发信号对僵尸无效
    static func isAlive(pid: Int) -> Bool {
        guard let item = info(pid: pid) else { return false }
        return item.stat != SZOMB
    }

    /// 读取可执行文件完整路径 任意进程可读 显式补零避免字符串越界
    static func executablePath(pid: Int) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096)
        let length = proc_pidpath(Int32(pid), &buffer, UInt32(buffer.count))
        guard length > 0, length < buffer.count else { return nil }
        buffer[Int(length)] = 0
        return String(cString: buffer)
    }

    /// 读取常驻内存与内存足迹 仅本用户进程可读 其他用户返回 EPERM
    static func memoryUsage(pid: Int) -> (residentBytes: Int, footprintBytes: Int)? {
        var buffer = [UInt8](repeating: 0, count: 296)
        let result = buffer.withUnsafeMutableBytes { raw in
            proc_pid_rusage(Int32(pid), RUSAGE_INFO_V4, raw.baseAddress?.assumingMemoryBound(to: rusage_info_t?.self))
        }
        guard result == 0 else { return nil }
        let data = Data(buffer)
        let resident = read(data, offset: 64, as: UInt64.self)
        let footprint = read(data, offset: 72, as: UInt64.self)
        return (Int(resident), Int(footprint))
    }

    /// 读取进程文件描述符表 仅本用户进程可读
    static func fileDescriptors(pid: Int) -> [proc_fdinfo]? {
        var capacity = 4096
        for _ in 0..<4 {
            var buffer = [UInt8](repeating: 0, count: capacity * MemoryLayout<proc_fdinfo>.size)
            let bytes = buffer.withUnsafeMutableBytes { raw in
                proc_pidinfo(Int32(pid), PROC_PIDLISTFDS, 0, raw.baseAddress, Int32(raw.count))
            }
            if bytes < 0 { return nil }
            let count = bytes / Int32(MemoryLayout<proc_fdinfo>.size)
            if count < capacity {
                return buffer.withUnsafeBytes { raw in
                    (0..<Int(count)).map { raw.loadUnaligned(fromByteOffset: $0 * MemoryLayout<proc_fdinfo>.size, as: proc_fdinfo.self) }
                }
            }
            capacity *= 4
        }
        return nil
    }

    /// 读取单个套接字描述的详情 套接字描述走 proc_pidfdinfo 入口 本地端口为网络字节序需转主机序
    static func socketDetail(pid: Int, fd: Int32) -> (localPort: Int, sockType: Int, family: Int)? {
        var buffer = [UInt8](repeating: 0, count: socketInfoSize)
        let bytes = buffer.withUnsafeMutableBytes { raw in
            proc_pidfdinfo(Int32(pid), fd, PROC_PIDFDSOCKETINFO, raw.baseAddress, Int32(raw.count))
        }
        guard bytes == socketInfoSize else { return nil }
        let data = Data(buffer)
        let rawPort = read(data, offset: 268, as: UInt16.self)
        let sockType = Int(read(data, offset: 176, as: Int32.self))
        let family = Int(read(data, offset: 184, as: Int32.self))
        return (Int(UInt16(bigEndian: rawPort)), sockType, family)
    }

    /// 复核进程是否确实持有目标端口 返回 nil 表示无法复核
    static func ownsPort(pid: Int, port: Int, proto: String) -> Bool? {
        guard DarwinProcess.isAlive(pid: pid) else { return nil }
        guard let current = DarwinProcess.info(pid: pid) else { return nil }
        guard getuid() == current.uid else { return nil }
        let expectType = proto == "TCP" ? Int32(SOCK_STREAM) : Int32(SOCK_DGRAM)
        guard let fds = fileDescriptors(pid: pid) else { return nil }
        for fd in fds where fd.proc_fdtype == PROX_FDTYPE_SOCKET {
            guard let detail = socketDetail(pid: pid, fd: fd.proc_fd) else { continue }
            if detail.localPort == port && detail.sockType == Int(expectType) {
                return true
            }
        }
        return false
    }
}
