// 从设计稿切出 App 图标与状态栏模板图标 用法 swift make_icons.swift <设计稿路径> <Assets.xcassets 输出目录>

import AppKit
import CoreImage

/// 检查参数 退出码非零时中止
let arguments = CommandLine.arguments
guard arguments.count >= 3 else {
    fputs("用法 swift make_icons.swift <设计稿路径> <Assets.xcassets 目录>\n", stderr)
    exit(2)
}

/// 设计稿路径
let sourceURL = URL(fileURLWithPath: arguments[1])
/// 输出目录
let outputRoot = URL(fileURLWithPath: arguments[2])

// 读取设计稿
guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    fputs("无法读取设计稿 \(sourceURL.path)\n", stderr)
    exit(1)
}

/// 获取像素缓冲区 宽度 高度 每行字节数
func raster(_ cgImage: CGImage) -> (data: [UInt8], width: Int, height: Int, bytesPerRow: Int) {
    let width = cgImage.width
    let height = cgImage.height
    let bytesPerRow = width * 4
    var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
    let context = CGContext(
        data: &pixels,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: bytesPerRow,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
    return (pixels, width, height, bytesPerRow)
}

// 扫描饱和像素求 App 图标包围盒 排除灰色背景与阴影
let (pixels, imgW, imgH, bpr) = raster(image)
var minX = imgW, minY = imgH, maxX = 0, maxY = 0
for y in 0..<imgH {
    for x in 0..<imgW {
        let offset = y * bpr + x * 4
        let r = Int(pixels[offset]), g = Int(pixels[offset + 1]), b = Int(pixels[offset + 2])
        let channelMax = max(r, g, b), channelMin = min(r, g, b)
        // 饱和度阈值 区分彩色图标与灰底
        if channelMax - channelMin > 45 && channelMax > 60 {
            minX = min(minX, x); maxX = max(maxX, x)
            minY = min(minY, y); maxY = max(maxY, y)
        }
    }
}
let boxWidth = maxX - minX + 1
let boxHeight = maxY - minY + 1
print("检测到图标包围盒 x=\(minX) y=\(minY) w=\(boxWidth) h=\(boxHeight)")

/// 图像缩放 高质量
func scaled(_ cgImage: CGImage, to size: Int) -> CGImage {
    let context = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.interpolationQuality = .high
    context.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))
    return context.makeImage()!
}

/// Lanczos 放大裁剪区域到目标边长
func lanczosUpscale(_ cgImage: CGImage, crop: CGRect, targetSide: CGFloat) -> CGImage {
    let ciImage = CIImage(cgImage: cgImage).cropped(to: crop)
    let scale = targetSide / crop.width
    let filter = CIFilter(name: "CILanczosScaleTransform")!
    filter.setValue(ciImage, forKey: kCIInputImageKey)
    filter.setValue(scale, forKey: kCIInputScaleKey)
    filter.setValue(1.0, forKey: kCIInputAspectRatioKey)
    let result = filter.outputImage!
    let context = CIContext(options: [.useSoftwareRenderer: false])
    return context.createCGImage(result, from: result.extent)!
}

/// 给方形图加圆角透明蒙版
func roundedMask(_ cgImage: CGImage, radius: CGFloat) -> CGImage {
    let side = CGFloat(cgImage.width)
    let maskContext = CGContext(
        data: nil, width: cgImage.width, height: cgImage.height,
        bitsPerComponent: 8, bytesPerRow: cgImage.width,
        space: CGColorSpaceCreateDeviceGray(),
        bitmapInfo: CGImageAlphaInfo.none.rawValue
    )!
    maskContext.setFillColor(gray: 0, alpha: 1)
    maskContext.fill(CGRect(x: 0, y: 0, width: side, height: side))
    maskContext.setFillColor(gray: 1, alpha: 1)
    let rect = CGRect(x: 0, y: 0, width: side, height: side)
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    maskContext.addPath(path)
    maskContext.fillPath()
    let mask = maskContext.makeImage()!
    return cgImage.masking(mask)!
}

// App 图标 1024 母版 裁剪 放大 居中放入 macOS 图标画布 画布留白 100 圆角按 824 的 22.5%
let artworkSide: CGFloat = 824
let cropRect = CGRect(
    x: CGFloat(minX) + 1,
    y: CGFloat(minY) + 1,
    width: CGFloat(boxWidth) - 2,
    height: CGFloat(boxHeight) - 2
)
let upscaled = lanczosUpscale(image, crop: cropRect, targetSide: artworkSide)
let masked = roundedMask(upscaled, radius: artworkSide * 0.225)
let masterContext = CGContext(
    data: nil, width: 1024, height: 1024,
    bitsPerComponent: 8, bytesPerRow: 1024 * 4,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
)!
masterContext.draw(masked, in: CGRect(x: 100, y: 100, width: artworkSide, height: artworkSide))
let master = masterContext.makeImage()!

// 导出函数
func writePNG(_ cgImage: CGImage, to url: URL) {
    let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, cgImage, nil)
    guard CGImageDestinationFinalize(destination) else {
        fputs("写出失败 \(url.path)\n", stderr)
        exit(1)
    }
}

// AppIcon 全尺寸清单 尺寸与文件名对应
let appIconSizes: [(size: Int, name: String)] = [
    (16, "icon_16x16"), (32, "icon_16x16@2x"),
    (32, "icon_32x32"), (64, "icon_32x32@2x"),
    (128, "icon_128x128"), (256, "icon_128x128@2x"),
    (256, "icon_256x256"), (512, "icon_256x256@2x"),
    (512, "icon_512x512"), (1024, "icon_512x512@2x"),
]

/// AppIcon 目录
let appIconDir = outputRoot.appendingPathComponent("AppIcon.appiconset")
try FileManager.default.createDirectory(at: appIconDir, withIntermediateDirectories: true)
for entry in appIconSizes {
    writePNG(scaled(master, to: entry.size), to: appIconDir.appendingPathComponent("\(entry.name).png"))
}

/// 生成 AppIcon 清单 全部使用 mac idioms
let appIconEntries = appIconSizes.map { entry -> String in
    let dimension = entry.name.hasSuffix("@2x")
        ? String(entry.size / 2) + "x" + String(entry.size / 2)
        : String(entry.size) + "x" + String(entry.size)
    return "    {\"filename\":\"\(entry.name).png\",\"idiom\":\"mac\",\"scale\":\"\(entry.name.hasSuffix("@2x") ? "2x" : "1x")\",\"size\":\"\(dimension)\"}"
}
let appIconJSON = "{\n  \"images\" : [\n" + appIconEntries.joined(separator: ",\n") + "\n  ],\n  \"info\" : {\"author\":\"xcode\",\"version\":1}\n}\n"
try appIconJSON.write(to: appIconDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
print("AppIcon 已生成 \(appIconSizes.count) 个尺寸")

/// 状态栏模板图标绘制 画布边长 对应设计稿粗外圈加细内圈加右上小点
func drawTemplateIcon(side: CGFloat) -> CGImage {
    let context = CGContext(
        data: nil, width: Int(side), height: Int(side),
        bitsPerComponent: 8, bytesPerRow: Int(side) * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    // 模板图要求黑色形状 透明底
    context.setFillColor(CGColor(gray: 0, alpha: 1))
    context.setStrokeColor(CGColor(gray: 0, alpha: 1))
    let center = side / 2
    // 粗外圈描边
    let outerStroke = side * 0.100
    let outerRadius = center - side * 0.069 - outerStroke / 2
    context.setLineWidth(outerStroke)
    context.strokeEllipse(in: CGRect(
        x: center - outerRadius, y: center - outerRadius,
        width: outerRadius * 2, height: outerRadius * 2
    ))
    // 细内圈描边
    let innerStroke = side * 0.042
    let innerRadius = side * 0.250
    context.setLineWidth(innerStroke)
    context.strokeEllipse(in: CGRect(
        x: center - innerRadius, y: center - innerRadius,
        width: innerRadius * 2, height: innerRadius * 2
    ))
    // 右上小圆点
    let dotRadius = side * 0.0625
    let dotOffset = side * 0.097
    context.fillEllipse(in: CGRect(
        x: center + dotOffset - dotRadius, y: center + dotOffset - dotRadius,
        width: dotRadius * 2, height: dotRadius * 2
    ))
    return context.makeImage()!
}

// 状态栏图标 18pt 1x/2x
let templateMaster = drawTemplateIcon(side: 72)
/// LensIcon 目录
let lensIconDir = outputRoot.appendingPathComponent("LensIcon.imageset")
try FileManager.default.createDirectory(at: lensIconDir, withIntermediateDirectories: true)
writePNG(scaled(templateMaster, to: 18), to: lensIconDir.appendingPathComponent("lens_18.png"))
writePNG(scaled(templateMaster, to: 36), to: lensIconDir.appendingPathComponent("lens_36.png"))

/// 生成 LensIcon 清单 声明模板渲染意图
let lensJSON = """
{
  "images" : [
    {"filename":"lens_18.png","idiom":"universal","scale":"1x"},
    {"filename":"lens_36.png","idiom":"universal","scale":"2x"}
  ],
  "info" : {"author":"xcode","version":1},
  "properties" : {"template-rendering-intent":"template"}
}
"""
try lensJSON.write(to: lensIconDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

/// 资源目录根清单
let rootJSON = "{\n  \"info\" : {\"author\":\"xcode\",\"version\":1}\n}\n"
try rootJSON.write(to: outputRoot.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
print("LensIcon 模板图标已生成 18px 36px")
print("完成 输出目录 \(outputRoot.path)")
