#!/usr/bin/env swift
// Parley 앱 아이콘 생성기. Xcode 없이 Command Line Tools만으로 동작.
// 사용: swift scripts/make-icon.swift [작업 폴더]
//   - 결과물: Resources/AppIcon.icns (저장소에 커밋해 두므로 빌드 때 다시 만들 필요 없음)
//   - 작업 폴더(기본: 임시 폴더)에 iconset 과 미리보기 PNG(1024, 64, 32)를 남긴다.
import AppKit
import CoreGraphics
import Foundation

// MARK: - 색

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func gradient(_ stops: [(CGColor, CGFloat)]) -> CGGradient {
    CGGradient(
        colorsSpace: sRGB,
        colors: stops.map { $0.0 } as CFArray,
        locations: stops.map { $0.1 }
    )!
}

// MARK: - 도형

/// macOS 아이콘처럼 모서리가 연속 곡률로 이어지는 둥근 사각형.
func continuousRoundedRect(_ rect: CGRect, radius r: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let (x0, y0, x1, y1) = (rect.minX, rect.minY, rect.maxX, rect.maxY)
    let a: CGFloat = 1.528665, b: CGFloat = 1.08849296, c: CGFloat = 0.86840694
    let d: CGFloat = 0.63149379, e: CGFloat = 0.07491139, f: CGFloat = 0.37282383
    let g: CGFloat = 0.16905956

    path.move(to: CGPoint(x: x0 + a * r, y: y0))
    path.addLine(to: CGPoint(x: x1 - a * r, y: y0))
    path.addCurve(to: CGPoint(x: x1 - d * r, y: y0 + e * r),
                  control1: CGPoint(x: x1 - b * r, y: y0), control2: CGPoint(x: x1 - c * r, y: y0))
    path.addCurve(to: CGPoint(x: x1 - e * r, y: y0 + d * r),
                  control1: CGPoint(x: x1 - f * r, y: y0 + g * r), control2: CGPoint(x: x1 - g * r, y: y0 + f * r))
    path.addCurve(to: CGPoint(x: x1, y: y0 + a * r),
                  control1: CGPoint(x: x1, y: y0 + c * r), control2: CGPoint(x: x1, y: y0 + b * r))
    path.addLine(to: CGPoint(x: x1, y: y1 - a * r))
    path.addCurve(to: CGPoint(x: x1 - e * r, y: y1 - d * r),
                  control1: CGPoint(x: x1, y: y1 - b * r), control2: CGPoint(x: x1, y: y1 - c * r))
    path.addCurve(to: CGPoint(x: x1 - d * r, y: y1 - e * r),
                  control1: CGPoint(x: x1 - g * r, y: y1 - f * r), control2: CGPoint(x: x1 - f * r, y: y1 - g * r))
    path.addCurve(to: CGPoint(x: x1 - a * r, y: y1),
                  control1: CGPoint(x: x1 - c * r, y: y1), control2: CGPoint(x: x1 - b * r, y: y1))
    path.addLine(to: CGPoint(x: x0 + a * r, y: y1))
    path.addCurve(to: CGPoint(x: x0 + d * r, y: y1 - e * r),
                  control1: CGPoint(x: x0 + b * r, y: y1), control2: CGPoint(x: x0 + c * r, y: y1))
    path.addCurve(to: CGPoint(x: x0 + e * r, y: y1 - d * r),
                  control1: CGPoint(x: x0 + f * r, y: y1 - g * r), control2: CGPoint(x: x0 + g * r, y: y1 - f * r))
    path.addCurve(to: CGPoint(x: x0, y: y1 - a * r),
                  control1: CGPoint(x: x0, y: y1 - c * r), control2: CGPoint(x: x0, y: y1 - b * r))
    path.addLine(to: CGPoint(x: x0, y: y0 + a * r))
    path.addCurve(to: CGPoint(x: x0 + e * r, y: y0 + d * r),
                  control1: CGPoint(x: x0, y: y0 + b * r), control2: CGPoint(x: x0, y: y0 + c * r))
    path.addCurve(to: CGPoint(x: x0 + d * r, y: y0 + e * r),
                  control1: CGPoint(x: x0 + g * r, y: y0 + f * r), control2: CGPoint(x: x0 + f * r, y: y0 + g * r))
    path.addCurve(to: CGPoint(x: x0 + a * r, y: y0),
                  control1: CGPoint(x: x0 + c * r, y: y0), control2: CGPoint(x: x0 + b * r, y: y0))
    path.closeSubpath()
    return path
}

// MARK: - 그리기

/// 1024 기준 좌표로 아이콘 한 장을 그린다. `pixels` 크기에 맞춰 통째로 축소.
func drawIcon(pixels: Int) -> CGImage {
    let ctx = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    let s = CGFloat(pixels) / 1024
    ctx.scaleBy(x: s, y: s)
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // 그림자는 CTM 영향을 받지 않으므로 직접 배율을 곱한다
    func setShadow(dy: CGFloat, blur: CGFloat, alpha: CGFloat) {
        ctx.setShadow(offset: CGSize(width: 0, height: dy * s), blur: blur * s,
                      color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: alpha))
    }

    // 1) 판: 824x824, 여백 100. 깊은 남색 바탕.
    let plateRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let plate = continuousRoundedRect(plateRect, radius: 185.4)

    ctx.saveGState()
    setShadow(dy: -12, blur: 24, alpha: 0.32)
    ctx.addPath(plate)
    ctx.setFillColor(rgb(0x15132E))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(plate)
    ctx.clip()
    ctx.drawLinearGradient(
        gradient([(rgb(0x262356), 0), (rgb(0x16142F), 0.55), (rgb(0x0D0B1F), 1)]),
        start: CGPoint(x: plateRect.minX, y: plateRect.maxY),
        end: CGPoint(x: plateRect.maxX, y: plateRect.minY),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    // 가운데에서 번지는 은은한 보랏빛
    ctx.drawRadialGradient(
        gradient([(rgb(0x7C6CFF, 0.38), 0), (rgb(0x7C6CFF, 0.10), 0.55), (rgb(0x7C6CFF, 0), 1)]),
        startCenter: CGPoint(x: 512, y: 512), startRadius: 0,
        endCenter: CGPoint(x: 512, y: 512), endRadius: 470,
        options: []
    )
    // 위쪽 가장자리 빛
    ctx.addPath(plate)
    ctx.setLineWidth(4)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    ctx.drawLinearGradient(
        gradient([(rgb(0xFFFFFF, 0.30), 0), (rgb(0xFFFFFF, 0.04), 1)]),
        start: CGPoint(x: 512, y: plateRect.maxY),
        end: CGPoint(x: 512, y: plateRect.minY),
        options: []
    )
    ctx.restoreGState()

    // 2) 겹치는 두 원: 서로 다른 두 의견. 겹친 부분이 합의다.
    let radius: CGFloat = 198
    let offset: CGFloat = 112
    let leftCenter = CGPoint(x: 512 - offset, y: 512)
    let rightCenter = CGPoint(x: 512 + offset, y: 512)
    func circle(_ center: CGPoint) -> CGPath {
        CGPath(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2),
               transform: nil)
    }
    let left = circle(leftCenter)
    let right = circle(rightCenter)

    // 왼쪽 원: 푸른 남보라
    ctx.saveGState()
    ctx.addPath(left)
    ctx.clip()
    ctx.drawLinearGradient(
        gradient([(rgb(0x7A8BFF, 0.95), 0), (rgb(0x4B55E8, 0.95), 1)]),
        start: CGPoint(x: leftCenter.x - radius, y: leftCenter.y + radius),
        end: CGPoint(x: leftCenter.x + radius, y: leftCenter.y - radius),
        options: []
    )
    ctx.restoreGState()

    // 오른쪽 원: 보라에서 분홍
    ctx.saveGState()
    ctx.addPath(right)
    ctx.clip()
    ctx.drawLinearGradient(
        gradient([(rgb(0xC58BFF, 0.95), 0), (rgb(0x8B5CF6, 0.95), 1)]),
        start: CGPoint(x: rightCenter.x - radius, y: rightCenter.y + radius),
        end: CGPoint(x: rightCenter.x + radius, y: rightCenter.y - radius),
        options: []
    )
    ctx.restoreGState()

    // 두 원이 만나는 곳에서 번지는 부드러운 빛
    ctx.saveGState()
    ctx.setBlendMode(.plusLighter)
    ctx.drawRadialGradient(
        gradient([(rgb(0xFFFFFF, 0.20), 0), (rgb(0xFFFFFF, 0), 1)]),
        startCenter: CGPoint(x: 512, y: 512), startRadius: 0,
        endCenter: CGPoint(x: 512, y: 512), endRadius: 240,
        options: []
    )
    ctx.restoreGState()

    // 겹친 부분: 밝게 빛나는 렌즈
    ctx.saveGState()
    ctx.addPath(left)
    ctx.clip()
    ctx.addPath(right)
    ctx.clip()
    ctx.drawLinearGradient(
        gradient([(rgb(0xFFFFFF), 0), (rgb(0xECE7FF), 1)]),
        start: CGPoint(x: 512, y: 512 + radius),
        end: CGPoint(x: 512, y: 512 - radius),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    ctx.restoreGState()

    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) throws {
    let rep = NSBitmapImageRep(cgImage: image)
    rep.size = NSSize(width: image.width, height: image.height)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "make-icon", code: 1, userInfo: [NSLocalizedDescriptionKey: "PNG 인코딩 실패"])
    }
    try data.write(to: url)
}

// MARK: - 실행

let fm = FileManager.default
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let work: URL = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : fm.temporaryDirectory.appendingPathComponent("parley-icon")
let iconset = work.appendingPathComponent("AppIcon.iconset")
let output = root.appendingPathComponent("Resources/AppIcon.icns")

do {
    try? fm.removeItem(at: iconset)
    try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
    try fm.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)

    // 크기마다 벡터에서 바로 그려 작은 크기도 또렷하게 한다
    for base in [16, 32, 128, 256, 512] {
        try writePNG(drawIcon(pixels: base), to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
        try writePNG(drawIcon(pixels: base * 2), to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
    }
    for size in [1024, 64, 32] {
        try writePNG(drawIcon(pixels: size), to: work.appendingPathComponent("preview-\(size).png"))
    }

    let iconutil = Process()
    iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
    try iconutil.run()
    iconutil.waitUntilExit()
    guard iconutil.terminationStatus == 0 else {
        throw NSError(domain: "make-icon", code: 2, userInfo: [NSLocalizedDescriptionKey: "iconutil 실패"])
    }
    print("완성: \(output.path)")
    print("미리보기: \(work.appendingPathComponent("preview-1024.png").path)")
} catch {
    FileHandle.standardError.write("실패: \(error.localizedDescription)\n".data(using: .utf8)!)
    exit(1)
}
