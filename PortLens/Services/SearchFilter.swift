import Foundation

/// 搜索条件项 空格分隔为与关系
enum SearchTerm: Equatable {

    /// 自由文本 同时匹配端口号 进程名 PID
    case text(String)

    /// 端口范围 闭区间
    case portRange(ClosedRange<Int>)

    /// 键值限定的端口号
    case port(Int)

    /// 键值限定的进程编号
    case pid(Int)

    /// 键值限定的进程名 片段匹配不区分大小写
    case name(String)
}

/// 搜索语法解析与行过滤 纯内存操作 不触发采集
enum SearchFilter {

    /// 解析搜索文本 空格分词 支持键值限定与端口范围
    static func parse(_ query: String) -> [SearchTerm] {
        var terms: [SearchTerm] = []
        for token in query.split(separator: " ", omittingEmptySubsequences: true) {
            let text = String(token)
            if let separator = text.firstIndex(of: ":") {
                let key = String(text[..<separator]).lowercased()
                let value = String(text[text.index(after: separator)...])
                if value.isEmpty { continue }
                switch key {
                case "port":
                    if let number = Int(value) { terms.append(.port(number)) }
                case "pid":
                    if let number = Int(value) { terms.append(.pid(number)) }
                case "name":
                    terms.append(.name(value))
                default:
                    terms.append(.text(text))
                }
                continue
            }
            // 纯数字加连字符识别为端口范围
            let parts = text.split(separator: "-")
            if parts.count == 2, let lower = Int(parts[0]), let upper = Int(parts[1]), lower <= upper {
                terms.append(.portRange(lower...upper))
                continue
            }
            terms.append(.text(text))
        }
        return terms
    }

    /// 判断一行是否满足全部搜索条件
    static func matches(_ row: PortRow, terms: [SearchTerm]) -> Bool {
        terms.allSatisfy { term in
            switch term {
            case .text(let text):
                return matchesText(row, text)
            case .port(let number):
                return row.port == number
            case .pid(let number):
                return row.pid == number
            case .name(let value):
                return row.process?.name.lowercased().contains(value.lowercased()) ?? false
            case .portRange(let range):
                return range.contains(row.port)
            }
        }
    }

    /// 自由文本匹配 数值时同时比较端口号与进程编号 文本时匹配进程名与路径
    private static func matchesText(_ row: PortRow, _ text: String) -> Bool {
        if let number = Int(text) {
            if row.port == number { return true }
            if row.pid == number { return true }
            return row.process?.name.contains(text) ?? false
        }
        let lowered = text.lowercased()
        if row.process?.name.lowercased().contains(lowered) == true { return true }
        if let exe = row.process?.exe, exe.lowercased().contains(lowered) { return true }
        return false
    }
}
