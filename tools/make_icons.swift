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

/// 饱和度 通道最大值与最小值之差 中性灰底色上混合像素的饱和度与前景占比成正比
func saturation(_ r: Int, _ g: Int, _ b: Int) -> Int {
    max(r, g, b) - min(r, g, b)
}

/// 设计稿底色 取四角小块的平均值 避开图标与阴影
func sampleBackground() -> (Int, Int, Int) {
    let patch = 24
    var total = [0, 0, 0]
    var count = 0
    // 四角各取一小块累加
    let origins = [(0, 0), (imgW - patch, 0), (0, imgH - patch), (imgW - patch, imgH - patch)]
    for origin in origins {
        for y in origin.1..<(origin.1 + patch) {
            for x in origin.0..<(origin.0 + patch) {
                let offset = y * bpr + x * 4
                total[0] += Int(pixels[offset])
                total[1] += Int(pixels[offset + 1])
                total[2] += Int(pixels[offset + 2])
                count += 1
            }
        }
    }

    return (total[0] / count, total[1] / count, total[2] / count)
}

/// 包围盒中心
let centerX = (minX + maxX) / 2
let centerY = (minY + maxY) / 2

/// 从某点朝包围盒中心方向向内行进 进入前景后再深入四个像素取色 避免取到过渡带 找不到返回空
func foregroundNear(_ x: Int, _ y: Int) -> (Int, Int, Int)? {
    let dx = Double(centerX - x)
    let dy = Double(centerY - y)
    let length = (dx * dx + dy * dy).squareRoot()
    // 已在中心附近 直接取自身
    if length < 1 {
        let offset = y * bpr + x * 4
        return (Int(pixels[offset]), Int(pixels[offset + 1]), Int(pixels[offset + 2]))
    }

    // 逐像素前进 最多六十像素
    var entered = 0.0
    for step in stride(from: 1.0, through: 60.0, by: 1.0) {
        let sx = min(imgW - 1, max(0, x + Int((dx / length * step).rounded())))
        let sy = min(imgH - 1, max(0, y + Int((dy / length * step).rounded())))
        let offset = sy * bpr + sx * 4
        let r = Int(pixels[offset]), g = Int(pixels[offset + 1]), b = Int(pixels[offset + 2])
        if entered == 0 {
            if saturation(r, g, b) >= 100 {
                entered = step
            }

            continue
        }

        if step >= entered + 4 {
            return (r, g, b)
        }
    }

    return nil
}

/// 按最小二乘把混合像素投影到底色与前景色的连线上 估计前景占比 不依赖色度 抵抗压缩的色度抽样
func coverage(_ r: Int, _ g: Int, _ b: Int, background: (Int, Int, Int), foreground: (Int, Int, Int)) -> Double {
    let observedR = Double(background.0 - r), observedG = Double(background.1 - g), observedB = Double(background.2 - b)
    let spanR = Double(background.0 - foreground.0)
    let spanG = Double(background.1 - foreground.1)
    let spanB = Double(background.2 - foreground.2)
    let spanSquared = spanR * spanR + spanG * spanG + spanB * spanB
    // 前景色与底色几乎相同 无法判断 按全透明处理
    if spanSquared < 1 {
        return 0
    }

    let projection = observedR * spanR + observedG * spanG + observedB * spanB
    return min(1, max(0, projection / spanSquared))
}

/// 整数线性插值
func interpolated(_ from: Int, _ to: Int, _ t: Double) -> Int {
    Int((Double(from) + Double(to - from) * t).rounded())
}

/// 平滑阶梯 在下限以下为 0 上限以上为 1
func smoothStep(_ low: Double, _ high: Double, _ value: Double) -> Double {
    let t = min(1, max(0, (value - low) / (high - low)))
    return t * t * (3 - 2 * t)
}

/// 按估计的前景占比从混合像素反推真实前景色 去掉底色成分
func unmixed(_ value: Int, _ background: Int, _ alpha: Double) -> Int {
    let restored = (Double(value) - (1 - alpha) * Double(background)) / alpha
    return min(255, max(0, Int(restored.rounded())))
}

/// 抠图外扩带宽度 单位像素 只有这一圈按底色反推透明度
let band = 6

/// 包围盒四个角的区域边长 取边长的四分之一 既要盖住圆角 圆角约为边长的 22.5% 又不能触及镜头环 镜头环最近处离角约 28%
let cornerSize = boxWidth / 4

/// 透明度低于此值视为完全透明 滤掉压缩噪声
let alphaFloor = 0.08

/// 抠出图标 返回图像与其像素缓冲 缓冲须在图像使用期间保持存活
func extractArtwork() -> (CGImage, [UInt8]) {
    let x0 = max(0, minX - band)
    let y0 = max(0, minY - band)
    let width = min(imgW - 1, maxX + band) - x0 + 1
    let height = min(imgH - 1, maxY + band) - y0 + 1
    var buffer = [UInt8](repeating: 0, count: width * height * 4)
    let background = sampleBackground()
    for row in 0..<height {
        for column in 0..<width {
            let x = x0 + column
            let y = y0 + row
            let offset = y * bpr + x * 4
            let r = Int(pixels[offset]), g = Int(pixels[offset + 1]), b = Int(pixels[offset + 2])
            // 距包围盒各边的最小距离
            let inside = min(x - minX, maxX - x, y - minY, maxY - y)
            // 离边不小于带宽且不在四个角的区域 即图标内部深处 原样保留
            let inCorner = min(x - minX, maxX - x) < cornerSize && min(y - minY, maxY - y) < cornerSize
            var alpha = 1.0
            var color = (r, g, b)
            if inside < band || inCorner {
                // 找不到前景说明离图标太远 保持透明
                guard let near = foregroundNear(x, y) else {
                    continue
                }

                let raw = coverage(r, g, b, background: background, foreground: near)
                if raw < alphaFloor {
                    continue
                }

                // 压缩振铃会让边缘内侧略微发透 把接近不透明的像素拉满
                let lift = smoothStep(0.55, 0.9, raw)
                alpha = raw + (1 - raw) * lift
                // 外半圈以邻近前景色为准 越往内侧越信任反推出的颜色 最内侧即原始像素
                let trust = min(1, max(0, (raw - 0.5) * 2))
                color = (
                    interpolated(near.0, unmixed(r, background.0, raw), trust),
                    interpolated(near.1, unmixed(g, background.1, raw), trust),
                    interpolated(near.2, unmixed(b, background.2, raw), trust)
                )
            }

            let target = (row * width + column) * 4
            buffer[target] = UInt8(min(255, (Double(color.0) * alpha).rounded()))
            buffer[target + 1] = UInt8(min(255, (Double(color.1) * alpha).rounded()))
            buffer[target + 2] = UInt8(min(255, (Double(color.2) * alpha).rounded()))
            buffer[target + 3] = UInt8((alpha * 255).rounded())
        }
    }

    let context = CGContext(
        data: &buffer, width: width, height: height,
        bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    return (context.makeImage()!, buffer)
}

// App 图标 1024 母版 从设计稿抠图 去掉与底色的混合 包围盒放大到 824 居中放入画布 四周留白 100
let artworkSide: CGFloat = 824
let (artwork, artworkBuffer) = extractArtwork()
let master: CGImage = withExtendedLifetime(artworkBuffer) {
    let bandScale = artworkSide / CGFloat(boxWidth)
    let fullSide = CGFloat(artwork.width) * bandScale
    let upscaled = lanczosUpscale(
        artwork,
        crop: CGRect(x: 0, y: 0, width: artwork.width, height: artwork.height),
        targetSide: fullSide
    )
    let masterContext = CGContext(
        data: nil, width: 1024, height: 1024,
        bitsPerComponent: 8, bytesPerRow: 1024 * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    // 抠图时向四周外扩的透明边距 换算到母版尺寸
    let leftBorder = CGFloat(minX - max(0, minX - band)) * bandScale
    let bottomBorder = CGFloat(minY - max(0, minY - band)) * bandScale
    let originX = 100 - leftBorder
    let originY = 100 - bottomBorder
    masterContext.draw(upscaled, in: CGRect(x: originX, y: originY, width: fullSide, height: fullSide))
    return masterContext.makeImage()!
}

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
