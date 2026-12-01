// 拼接 README 预览图 主窗口在上 小窗口 右键菜单 通知 设置四个并排在下
// 用法 swift tools/compose_preview.swift <截图目录> <输出文件>
// 输入为截图工具产出的 main panel panel-menu panel-notice settings 五张图 均按 Retina 原始分辨率使用 不缩放主窗口

import AppKit
import CoreGraphics
import Foundation

/// 检查参数 退出码非零时中止
let arguments = CommandLine.arguments
guard arguments.count >= 3 else {
    fputs("用法 swift compose_preview.swift <截图目录> <输出文件>\n", stderr)
    exit(2)
}

/// 截图目录
let directory = arguments[1]
/// 输出文件
let output = arguments[2]

/// 底色 与 macOS 系统设置的背景一致
let background = "#F5F5F7"

/// 图间距 单位像素 取 14 点的两倍
let gap: CGFloat = 28

/// 读取一张截图
func load(_ name: String) -> CGImage {
    let url = URL(fileURLWithPath: "\(directory)/\(name).png") as CFURL
    guard let source = CGImageSourceCreateWithURL(url, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        fputs("无法读取 \(directory)/\(name).png\n", stderr)
        exit(1)
    }
    return image
}

/// 主窗口图
let main = load("main")
/// 下排四张图
let bottom = [load("panel"), load("panel-menu"), load("panel-notice"), load("settings")]

// 画布宽度与主窗口一致 下排四张等宽 高度按各自比例
let width = CGFloat(main.width)
let columnWidth = floor((width - gap * 3) / 4)
let bottomHeights = bottom.map { columnWidth * CGFloat($0.height) / CGFloat($0.width) }
let bottomHeight = bottomHeights.max() ?? 0
let totalHeight = CGFloat(main.height) + gap + bottomHeight

/// 底色
let colorSpace = CGColorSpaceCreateDeviceRGB()
let hex = UInt32(String(background.dropFirst()), radix: 16) ?? 0xF5F5F7
let context = CGContext(
    data: nil, width: Int(width), height: Int(totalHeight),
    bitsPerComponent: 8, bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
)!
context.setFillColor(CGColor(
    colorSpace: colorSpace, components: [
        CGFloat((hex >> 16) & 0xFF) / 255,
        CGFloat((hex >> 8) & 0xFF) / 255,
        CGFloat(hex & 0xFF) / 255,
        1,
    ])!)
context.fill(CGRect(x: 0, y: 0, width: width, height: totalHeight))
context.interpolationQuality = .high
// 坐标原点在左下 主窗口贴顶 下排紧随其后 顶部对齐
let mainTop = totalHeight
context.draw(main, in: CGRect(x: 0, y: mainTop - CGFloat(main.height), width: width, height: CGFloat(main.height)))
var x: CGFloat = 0
for (image, height) in zip(bottom, bottomHeights) {
    context.draw(image, in: CGRect(x: x, y: mainTop - CGFloat(main.height) - gap - height, width: columnWidth, height: height))
    x += columnWidth + gap
}

// 写出
let result = context.makeImage()!
let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(destination, result, nil)
guard CGImageDestinationFinalize(destination) else {
    fputs("写出失败 \(output)\n", stderr)
    exit(1)
}
print("预览图 \(Int(width))x\(Int(totalHeight)) 输出 \(output)")
