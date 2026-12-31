import SwiftUI

enum BreathingFigure {
    case resonance, box, sigh, alternate, belly, meditation
}

struct BreathingArtwork: View {
    let figure: BreathingFigure
    let elapsed: TimeInterval
    let fullness: Double?
    let reduceMotion: Bool

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 232
            guard scale > 0 else { return }
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: scale)

            let drawing = BreathingDrawing(
                g: context,
                time: reduceMotion || !elapsed.isFinite ? 0 : elapsed,
                level: reduceMotion ? nil : fullness.map { min(1, max(0, $0)) }
            )
            switch figure {
            case .resonance: drawing.resonance()
            case .box: drawing.box()
            case .sigh: drawing.sigh()
            case .alternate: drawing.alternate()
            case .belly: drawing.belly()
            case .meditation: drawing.meditation()
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private struct BreathingDrawing {
    let g: GraphicsContext
    let time: TimeInterval
    let level: Double?

    // In a session every moving part follows the same input, including during holds.
    private func angle(_ period: Double, travel: Double = 0.5) -> Double {
        let turns = level.map { $0 * travel } ?? (time.truncatingRemainder(dividingBy: period) / period)
        return 2 * .pi * turns
    }

    private func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, tilt: Double = 0) -> Path {
        if tilt == 0 {
            return Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry))
        }
        let rect = CGRect(x: -rx, y: -ry, width: 2 * rx, height: 2 * ry)
        let transform = CGAffineTransform(translationX: x, y: y).rotated(by: tilt)
        return Path(ellipseIn: rect).applying(transform)
    }

    private func line(_ path: Path, opacity: Double = 0.68) {
        g.stroke(path, with: .color(.white.opacity(opacity)), lineWidth: 0.82)
    }

    private func dot(_ x: Double, _ y: Double) {
        g.fill(oval(x, y, 2.7, 2.7), with: .color(.white))
    }

    private func pair(_ x: Double, _ y: Double) {
        dot(x, y)
        dot(-x, -y)
    }

    // A hollow radial wash leaves construction lines visible through the centre.
    private func sphere(_ radius: Double, x: Double = 0, y: Double = 0,
                        clear: Double = 0.48, opacity: Double = 0.13) {
        let gradient = Gradient(colors: [.white.opacity(0), .white.opacity(opacity)])
        g.fill(oval(x, y, radius, radius), with: .radialGradient(
            gradient, center: CGPoint(x: x, y: y), startRadius: radius * clear, endRadius: radius
        ))
    }

    func resonance() {
        let phase = angle(4)
        let lift = level ?? (0.5 - 0.5 * cos(phase - .pi / 8))
        let edge = 109.5
        var grid = Path(CGRect(x: -edge, y: -edge, width: 2 * edge, height: 2 * edge))
        grid.move(to: CGPoint(x: -edge, y: 0))
        grid.addLine(to: CGPoint(x: edge, y: 0))
        grid.move(to: CGPoint(x: 0, y: -edge))
        grid.addLine(to: CGPoint(x: 0, y: edge))

        // Four inward bows, anchored to the corners, meet at the centre on the out-breath.
        var bow = Path()
        let controlY = (edge - 4 * 41 * lift) / 3
        bow.move(to: CGPoint(x: -edge, y: -edge))
        bow.addCurve(to: CGPoint(x: edge, y: -edge),
                     control1: CGPoint(x: -68, y: controlY), control2: CGPoint(x: 68, y: controlY))
        for quarter in 0..<4 {
            grid.addPath(bow, transform: CGAffineTransform(rotationAngle: Double(quarter) * .pi / 2))
        }
        line(grid, opacity: 0.12)
        sphere(edge, clear: 0.2 + 0.47 * lift, opacity: 0.135)

        let radius = 61 + 16 * (level ?? 0.5)
        let offset = edge - radius
        line(oval(0, -offset, radius, radius))
        line(oval(0, offset, radius, radius))
        pair(edge, edge)
        pair(edge, -edge)
        pair(edge, 0)
        dot(0, 0)
        let orbit = phase - .pi / 8
        pair(radius * sin(orbit), -offset - radius * cos(orbit))
    }

    func box() {
        let corners = [
            CGPoint(x: 0, y: -110.5), CGPoint(x: 95.5, y: -57), CGPoint(x: 95.5, y: 57),
            CGPoint(x: 0, y: 110.5), CGPoint(x: -95.5, y: 57), CGPoint(x: -95.5, y: -57)
        ]
        var outline = Path()
        outline.addLines(corners)
        outline.closeSubpath()
        line(outline, opacity: 0.13)

        let lift = level ?? (0.5 - 0.5 * cos(angle(12) + 0.45))
        let radius = 55 + 18 * lift
        sphere(radius, y: -3, clear: 0.56)
        var spokes = Path()
        for index in [1, 3, 5] {
            spokes.move(to: CGPoint(x: 0, y: -3))
            spokes.addLine(to: corners[index])
        }
        line(spokes)

        dot(0, -3)
        pair(0, 110.5)
        dot(0, -3 - radius)
        for side in [-1.0, 1.0] {
            dot(side * 95.5, 0)
            dot(side * 47.75, -30)
            dot(side * 47.75, 83.75)
            dot(side * radius * 0.842, -3 + radius * 0.54)
        }

        // Two pairs of points follow consecutive edges, opposite each other across the cube.
        let progress = angle(7, travel: 1.0 / 3) * 3 / .pi
        for start in [0.3, 1.3] {
            let position = start - progress
            let edge = Int(floor(position))
            let fraction = position - Double(edge)
            let index = (edge % 6 + 6) % 6
            let a = corners[index], b = corners[(index + 1) % 6]
            pair(a.x + (b.x - a.x) * fraction, a.y + (b.y - a.y) * fraction)
        }
    }

    // Compensate for the faster travel at the narrow waist of an elliptical orbit.
    private func orbit(_ phase: Double, eccentricity: Double) -> Double {
        phase + eccentricity * sin(2 * phase) + 1.3 * eccentricity * eccentricity * sin(4 * phase)
    }

    func sigh() {
        let spread = level ?? (0.5 + 0.5 * cos(angle(4.5)))
        line(oval(0, 0, 103.5, 103.5), opacity: 0.09)
        for x in [-1.0, 1.0] {
            for y in [-1.0, 1.0] {
                line(oval(41 * x, 50 * y, 70.5, 36, tilt: x * y * 0.63), opacity: 0.10)
                sphere(28 - 15 * spread, x: 90 * x * spread, y: 81 * y * spread,
                       clear: 0.45, opacity: 0.05 + spread * 0.04)
            }
        }

        line(oval(0, 0, 67, 98))
        line(oval(0, 0, 98, 37.5))
        let phase = angle(5) + .pi / 8
        let meridian = orbit(phase, eccentricity: 0.095)
        pair(-67 * sin(meridian), -98 * cos(meridian))
        let equator = orbit(phase, eccentricity: 0.215)
        pair(98 * cos(equator), -37.5 * sin(equator))
        let trailing = orbit(phase - .pi / 2, eccentricity: 0.215)
        dot(98 * cos(trailing), -37.5 * sin(trailing))
        dot(0, 0)
    }

    func alternate() {
        let phase = angle(5)
        let tilt = phase / 2 - 0.26
        for side in [-1.0, 1.0] {
            for end in [-1.0, 1.0] {
                line(oval(42 * side, 50 * end, 65, 40, tilt: side * end * tilt), opacity: 0.1)
            }
        }
        sphere(47 + 11 * (level ?? 0), clear: 0.52)
        line(oval(-69.5, 0, 40, 65))
        line(oval(69.5, 0, 40, 65))
        let orbitAngle = orbit(phase + 1.47, eccentricity: -0.12)
        pair(-69.5 - 40 * cos(orbitAngle), 65 * sin(orbitAngle))
        pair(0, 89.5)
        dot(0, 0)
    }

    func belly() {
        let phase = angle(3.2) + 1.47
        let lift = level ?? (0.5 - 0.5 * cos(phase))
        let height = 99 + 12 * ((level ?? 0.5) - 0.5)
        let wash = Gradient(colors: [.white.opacity(0.11), .white.opacity(0)])
        for end in [-1.0, 1.0] {
            for x in [-61.5, 0, 61.5] {
                g.fill(oval(x, 40 * end, 42, height - 40), with: .linearGradient(
                    wash, startPoint: CGPoint(x: x, y: height * end), endPoint: CGPoint(x: x, y: 40 * end)
                ))
            }
        }
        g.fill(oval(0, 0, 99, 42), with: .linearGradient(
            Gradient(colors: [.white.opacity(0.1), .white.opacity(0), .white.opacity(0), .white.opacity(0.1)]),
            startPoint: CGPoint(x: -99, y: 0), endPoint: CGPoint(x: 99, y: 0)
        ))

        // Alternate groups of columns lead and follow the wave. Keep the two rows in each group apart.
        let lead = level ?? (0.5 - 0.5 * cos(phase + 0.25))
        for side in [-1.0, 1.0] {
            for x in [21, 36.5, 78.5, 94] {
                dot(x * side, -8 - 64 * lift)
                dot(x * side, 8 - 17 * lead)
            }
            for x in [5.5, 51.5, 63, 109.5] {
                dot(x * side, -23 + 66 * lead)
                dot(x * side, 23 + 46 * lift)
            }
        }
    }

    func meditation() {
        let lift = level ?? (0.5 - 0.5 * cos(angle(14)))
        let y = -17 - 9 * lift
        let radius = 43 + 13 * lift
        sphere(radius, y: y, clear: 0.15)
        line(oval(0, y, radius, radius), opacity: 0.55)
        dot(0, y)
        for index in 0...2 {
            let ring = Double(index)
            let width = 46 + 25 * ring + 10 * lift
            line(oval(0, 52, width, width * 0.29), opacity: 0.4 - 0.13 * ring)
        }
    }
}
