import AppKit
import CoreGraphics
import Foundation

// 生成 1024×1024 的 App 图标源图。build_app.sh 会用 sips/iconutil 转成 icns。
// 用法：swift Sources/IconGen/render.swift Sources/IconGen/MacTools.png
//
// 设计方案 C「功能环」——连接万物的精神：
// 中心枢纽代表 MacTools 本体，四条连线伸向四个抽象功能节点（图形设计，不一一对应具体工具），
// 顶部节点用暖黄强调，表达「以一个小工具连接起桌面上的各种能力」。
// 纯色 teal 底 + 白色粗线 + 单点暖黄，两色一强调，缩到 32pt 仍清晰可辨。

let output = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "Sources/IconGen/MacTools.png"

let s: CGFloat = 1024
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor {
    NSColor(calibratedRed: r, green: g, blue: b, alpha: 1).cgColor
}
let teal = rgb(12 / 255, 166 / 255, 120 / 255)
let amber = rgb(255 / 255, 212 / 255, 59 / 255)
let white = NSColor.white.cgColor

let image = NSImage(size: NSSize(width: s, height: s))
image.lockFocus()
guard let ctx = NSGraphicsContext.current?.cgContext else { fatalError("no cgContext") }

// 底色：圆角方形，纯色 teal
let outer = NSRect(x: 0, y: 0, width: s, height: s)
NSBezierPath(roundedRect: outer, xRadius: s * 0.22, yRadius: s * 0.22).addClip()
ctx.setFillColor(teal)
ctx.fill(outer)

// 四条连接线：从中心枢纽辐射到四个功能节点
ctx.setStrokeColor(white)
ctx.setLineWidth(s * 0.042)
ctx.setLineCap(.round)
for (dx, dy) in [(0, 1), (0, -1), (1, 0), (-1, 0)] {
    let line = NSBezierPath()
    line.move(to: NSPoint(x: s * 0.5, y: s * 0.5))
    line.line(to: NSPoint(x: s * (0.5 + 0.292 * CGFloat(dx)),
                          y: s * (0.5 + 0.292 * CGFloat(dy))))
    ctx.addPath(line.cgPath)
    ctx.strokePath()
}

func fillCircle(_ cx: CGFloat, _ cy: CGFloat, _ radius: CGFloat, _ color: CGColor) {
    ctx.setFillColor(color)
    let circle = NSBezierPath(ovalIn: NSRect(x: cx - radius, y: cy - radius,
                                             width: radius * 2, height: radius * 2))
    ctx.addPath(circle.cgPath)
    ctx.fillPath()
}

let nodeR = s * 0.0625
// 四个功能节点：顶部暖黄强调，其余白色
fillCircle(s * 0.5, s * 0.792, nodeR, amber)
fillCircle(s * 0.5, s * 0.208, nodeR, white)
fillCircle(s * 0.792, s * 0.5, nodeR, white)
fillCircle(s * 0.208, s * 0.5, nodeR, white)

// 中心枢纽：白圆 + teal 内核，与节点同半径内核，视觉成体系
fillCircle(s * 0.5, s * 0.5, s * 0.156, white)
fillCircle(s * 0.5, s * 0.5, nodeR, teal)

image.unlockFocus()
guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    fatalError("PNG 生成失败")
}
try png.write(to: URL(fileURLWithPath: output), options: .atomic)
print("✓ 图标源图已生成：\(output)")
