import SwiftUI

/// The painted flats stay still behind the players, including during a speaking turn.
struct MerchantScenery: View {
    let setting: MerchantBlocking.Setting

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            guard w > 0, h > 0 else { return }
            let garden = setting == .belmont || setting == .moonlight
            let night = setting == .moonlight
            let floor = h * 0.81
            let ink = Color.ink
            let paper = Color.surface

            func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: Color) {
                context.fill(Path(CGRect(x: x, y: y, width: width, height: height)), with: .color(color))
            }
            func polygon(_ points: [CGPoint], _ color: Color) {
                var shape = Path()
                shape.addLines(points)
                shape.closeSubpath()
                context.fill(shape, with: .color(color))
            }
            func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                             with: .color(color))
            }

            let sky = Gradient(colors: [night ? ink.opacity(0.20) : Color.warn.opacity(0.10), paper])
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: floor)))
            if setting != .court {
                disc(w * 0.77, h * 0.24, h * 0.085, night ? paper : Color.warn.opacity(0.22))
            }
            if garden {
                // Three receding garden terraces and the tapered outlines of cypresses.
                for side: CGFloat in [-1, 1] {
                    let edge = side == 1 ? 0 : w
                    for i in 0..<3 {
                        let top = h * [0.48, 0.31, 0.53][i]
                        let x = edge + side * w * (0.08 + 0.048 * CGFloat(i))
                        let r = min(w * 0.026, h * 0.047)
                        var tree = Path()
                        tree.move(to: CGPoint(x: x, y: top))
                        tree.addQuadCurve(to: CGPoint(x: x, y: floor),
                                          control: CGPoint(x: x - 2 * r, y: top + h * 0.38))
                        tree.addQuadCurve(to: CGPoint(x: x, y: top),
                                          control: CGPoint(x: x + 2 * r, y: top + h * 0.38))
                        context.fill(tree, with: .color(ink.opacity(0.12)))
                    }
                }
                for i in 0..<3 { rect(0, floor - h * (0.15 - CGFloat(i) * 0.05), w, h * 0.15, Color.subtle) }
            } else if setting == .venice {
                let unit = min(h, w) * 0.08
                let shore = h * 0.67
                for i in 0...Int(w / unit) {
                    let x = CGFloat(i) * unit
                    let tower = i == 2
                    let y = tower ? h * 0.31 : shore - unit * (1 + CGFloat((i * 13) % 7) * 0.25)
                    let stone = ink.opacity(tower ? 0.16 : 0.075)
                    rect(x, y, unit, shore - y, stone)
                    polygon([CGPoint(x: x, y: y), CGPoint(x: x + unit / 2, y: y - unit * (tower ? 1.45 : 0.35)),
                             CGPoint(x: x + unit, y: y)], stone)
                    for jamb: CGFloat in [0.2, 0.6] {
                        rect(x + unit * jamb, y + unit * 0.2, unit * 0.2, unit * 0.42, Color.line)
                    }
                    rect(x, shore + unit * 0.36, unit * 0.63, 1, Color.line)
                    rect(x + unit * 0.48, shore + unit * 0.9, unit * 0.42, 1, Color.line)
                }
                rect(0, shore, w, floor - shore, Color.subtle)
            }

            // A colonnade encloses the court and frames the view from Belmont.
            if setting != .venice {
                let bays = setting == .court ? 5 : 3
                let span = w / CGFloat(bays)
                for i in 0..<bays {
                    let x = CGFloat(i) * span
                    var arch = Path()
                    arch.move(to: CGPoint(x: x, y: floor))
                    arch.addLine(to: CGPoint(x: x, y: h * 0.32))
                    arch.addQuadCurve(to: CGPoint(x: x + span / 2, y: h * 0.05),
                                      control: CGPoint(x: x, y: h * 0.13))
                    arch.addQuadCurve(to: CGPoint(x: x + span, y: h * 0.32),
                                      control: CGPoint(x: x + span, y: h * 0.13))
                    arch.addLine(to: CGPoint(x: x + span, y: floor))
                    context.stroke(arch, with: .color(Color.line), lineWidth: h * 0.032)
                    context.stroke(arch, with: .color(paper.opacity(0.65)), lineWidth: h * 0.012)
                    rect(x - h * 0.04, h * 0.32, h * 0.08, h * 0.018, Color.line)
                }
            }

            rect(0, floor, w, h - floor, Color.side)
            rect(0, floor, w, 1, Color.line)
            for i in -10...10 {
                let offset = CGFloat(i) * w / 12
                var seam = Path()
                seam.move(to: CGPoint(x: w / 2 + offset * 0.66, y: floor))
                seam.addLine(to: CGPoint(x: w / 2 + offset, y: h))
                context.stroke(seam, with: .color(Color.line), lineWidth: 0.7)
            }
            for side: CGFloat in [-1, 1] {
                let edge = side == 1 ? 0 : w
                for layer: CGFloat in [0.65, 1] {
                    let a = side * min(w * 0.14, h * 0.36) * layer
                    var drape = Path()
                    drape.move(to: CGPoint(x: edge, y: 0))
                    drape.addLine(to: CGPoint(x: edge + a, y: 0))
                    drape.addQuadCurve(to: CGPoint(x: edge + a * 0.14, y: h * 0.57),
                                       control: CGPoint(x: edge + a * 0.88, y: h * 0.4))
                    drape.addLine(to: CGPoint(x: edge + a * 0.35, y: h))
                    drape.addLine(to: CGPoint(x: edge, y: h))
                    context.fill(drape, with: .color(ink.opacity(0.15)))
                }
            }
        }
        .background(Color.surface)
    }
}
