import SwiftUI

struct TheatrePlaybill: View {
    let scene: TheatreScene

    private var accent: Color {
        switch scene.artworkID {
        case "scandal", "cherry", "asyoulike": return .rec
        case "stoops", "caesar", "merchant": return .warn
        default: return .pitch
        }
    }

    var body: some View {
        GeometryReader { space in
            let size = space.size
            let wide = size.width > max(510, size.height * 2.7)
            let typeSize = min(22, max(11, min(size.width / 18, size.height / 8)))
            let names = scene.roles.map { Text(verbatim: $0) }
            Group {
                if scene.recording == nil {
                    illustration
                } else if wide, let first = names.first, let last = names.last {
                    HStack(spacing: 0) {
                        first.frame(maxWidth: .infinity)
                        illustration.frame(width: min(size.width * 0.4, size.height * 1.8))
                        last.frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: size.height * 5)
                } else {
                    VStack(spacing: typeSize * 0.35) {
                        illustration
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: typeSize * 0.6) {
                                ForEach(names.indices, id: \.self) { i in
                                    if i > 0 {
                                        Rectangle().fill(accent)
                                            .frame(width: typeSize * 0.36, height: typeSize * 0.36)
                                            .rotationEffect(.degrees(45))
                                    }
                                    names[i]
                                }
                            }.fixedSize()
                            VStack(spacing: 1) {
                                ForEach(names.indices, id: \.self) { names[$0] }
                            }
                        }
                        .layoutPriority(1)
                    }
                }
            }
            .font(.system(size: typeSize, weight: .semibold))
            .foregroundStyle(Color.ink)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, 6)
            .padding(.vertical, typeSize * 0.5)
            .frame(width: size.width, height: size.height)
        }
        .background(Color.surface)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(scene.recording == nil ? scene.play : scene.roles.joined(separator: " and "))
    }

    private var illustration: some View {
        Canvas { context, size in
            let scale = min(size.width / 160, size.height / 90)
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -80, y: -45)
            let plate = PlaybillPrint(context: context, accent: accent)
            switch scene.artworkID {
            case "scandal": plate.winterFlowers()
            case "stoops": plate.innKey()
            case "cherry": plate.cherries()
            case "seagull": plate.gull()
            case "cyrano": plate.plume()
            case "dream": plate.ears()
            case "tempest": plate.storm()
            case "asyoulike": plate.letter()
            case "caesar": plate.laurel()
            case "merchant": plate.caskets()
            default: plate.curtain()
            }
        }
    }
}

// Each plate uses a 160 × 90 drawing area. Surface cuts leave the paper showing.
private struct PlaybillPrint {
    var context: GraphicsContext
    let accent: Color

    func placed(_ x: CGFloat, _ y: CGFloat, angle: Double = 0, scale: CGFloat = 1, flip: Bool = false) -> Self {
        var copy = self
        copy.context.translateBy(x: x, y: y)
        copy.context.rotate(by: .degrees(angle))
        copy.context.scaleBy(x: flip ? -scale : scale, y: scale)
        return copy
    }

    func fill(_ shape: Path, _ color: Color = .ink) {
        context.fill(shape, with: .color(color))
    }

    func stroke(_ path: Path, _ width: CGFloat = 2, _ color: Color = .ink) {
        context.stroke(path, with: .color(color),
                       style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry))
    }

    func leaf(_ x: CGFloat, _ y: CGFloat, _ angle: Double, _ scale: CGFloat = 1) {
        let stem = placed(x, y, angle: angle, scale: scale)
        stem.fill(Path(0, 0) {
            $0.curve(1, -12, 14, -10, 25, -5)
            $0.curve(19, -4, 12, 9, 0, 0)
        })
        stem.stroke(Path(2, -1) { $0.curve(6, -4, 10, -5, 16, -5) }, 1.2, .surface)
    }

    func flower(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) {
        let head = placed(x, y, scale: radius / 12)
        for i in 0..<5 {
            let petal = head.placed(0, 0, angle: Double(i) * 72)
            petal.fill(Path(0, 1) {
                $0.curve(-11, -7, -4, -15, 0, -11)
                $0.curve(5, -15, 10, -5, 0, 1)
            }, accent)
        }
        head.fill(oval(0, 0, 3.8, 3.8), .surface)
        head.fill(oval(0, 0, 2.3, 2.3))
    }

    func winterFlowers() {
        stroke(Path(88, 82) { $0.curve(64, 56, 76, 35, 91, 23) }, 3)
        stroke(Path(76, 61) { $0.curve(65, 38, 45, 50, 42, 33) })
        stroke(Path(77, 65) { $0.curve(88, 48, 105, 63, 117, 41) })
        leaf(74, 47, -135, 1.2)
        leaf(86, 56, -46)
        leaf(80, 71, -154, 1.3)
        leaf(85, 75, -7, 1.2)
        flower(42, 33, 13)
        flower(91, 23, 18)
        flower(117, 41, 12)
        for flake in [placed(55, 13), placed(130, 65, scale: 0.8), placed(28, 60, scale: 0.65)] {
            for i in 0..<3 {
                flake.placed(0, 0, angle: Double(i) * 60).stroke(Path(-7, 0) { $0.line(7, 0) }, 1.8)
            }
        }
    }

    func innKey() {
        let key = placed(80, 43, angle: -26)
        key.stroke(Path(-20, 0) { $0.line(58, 0) }, 8)
        key.fill(Path(34, 2) {
            $0.line(34, 20); $0.line(41, 20); $0.line(41, 13); $0.line(46, 13)
            $0.line(46, 20); $0.line(55, 20); $0.line(55, 2)
        })
        key.stroke(Path(-23, -8) { $0.line(-23, 8) }, 5, accent)
        key.stroke(Path(29, -6) { $0.line(29, 6) }, 3)
        key.stroke(Path(-17, -1) { $0.line(22, -1) }, 1.4, .surface)
        key.stroke(Path(-27, 0) {
            $0.curve(-25, -22, -44, -25, -48, -12)
            $0.curve(-67, -15, -67, 15, -48, 12)
            $0.curve(-44, 25, -25, 22, -27, 0)
        }, 6)
        key.fill(oval(-43, 0, 6, 6), accent)
        key.stroke(Path(-52, -11) { $0.curve(-56, -32, -44, -33, -34, -35) })
        let tag = key.placed(-34, -35, angle: 12)
        tag.fill(Path(-4, 0) {
            $0.line(3, -9); $0.line(30, -9); $0.line(30, 9); $0.line(3, 9)
        }, accent)
        tag.fill(oval(3, 0, 2.4, 2.4), .surface)
        tag.stroke(Path(13, -4) { $0.line(23, -4); $0.line(16, 5) }, 2.3)
    }

    func cherries() {
        fill(Path(15, 53) {
            $0.curve(39, 38, 62, 16, 105, 20)
            $0.line(145, 7); $0.line(109, 23)
            $0.curve(75, 24, 55, 30, 22, 56)
        })
        leaf(75, 23, -157, 1.4)
        leaf(96, 22, 33, 1.6)
        leaf(57, 32, 132, 0.95)
        stroke(Path(68, 64) { $0.curve(85, 50, 77, 35, 89, 22) }, 2.5)
        stroke(Path(89, 22) { $0.curve(87, 30, 105, 45, 102, 59) }, 2.5)
        for fruit in [placed(67, 68, angle: 12), placed(103, 63, angle: -8)] {
            fruit.fill(Path(0, -12) {
                $0.curve(-23, -22, -23, 15, -1, 16)
                $0.curve(21, 17, 24, -23, 0, -12)
            }, accent)
            fruit.stroke(Path(-10, -2) { $0.curve(-10, -6, -8, -8, -5, -8) }, 2.5, .surface)
        }
        flower(42, 33, 10)
        flower(127, 17, 9)
    }

    func gull() {
        fill(oval(93, 35, 30, 30), accent)
        fill(Path(11, 16) {
            $0.curve(44, 15, 59, 26, 74, 44)
            $0.curve(88, 33, 114, 22, 151, 28)
            $0.curve(126, 32, 108, 40, 94, 51)
            $0.curve(105, 46, 108, 47, 113, 51)
            $0.line(124, 54); $0.line(111, 55)
            $0.curve(86, 67, 77, 56, 55, 65)
            $0.line(61, 58); $0.line(45, 56); $0.line(67, 51)
            $0.curve(50, 35, 33, 27, 11, 16)
        })
        stroke(Path(79, 49) { $0.curve(86, 47, 92, 40, 103, 38) }, 1.8, .surface)
        fill(oval(108, 52, 1.2, 1.2), .surface)
        stroke(Path(23, 73) { $0.curve(50, 70, 91, 76, 134, 72) }, 2.5)
        stroke(Path(71, 79) { $0.line(110, 80) }, 2.5, accent)
        stroke(Path(86, 85) { $0.line(97, 85) }, 1.6, accent)
    }

    func plume() {
        fill(Path(49, 68) {
            $0.line(54, 35); $0.curve(63, 26, 89, 29, 95, 34); $0.line(110, 66)
        })
        stroke(Path(52, 54) { $0.curve(68, 60, 84, 58, 102, 49) }, 5, accent)
        fill(Path(13, 61) {
            $0.curve(52, 72, 113, 63, 145, 45)
            $0.curve(136, 80, 44, 98, 13, 61)
        })
        fill(Path(89, 57) {
            $0.curve(89, 31, 98, 5, 126, 6)
            $0.line(120, 10); $0.curve(136, 4, 149, 16, 148, 29)
            $0.curve(138, 19, 130, 25, 121, 24)
            $0.line(126, 27); $0.line(110, 31); $0.line(117, 32)
            $0.curve(104, 35, 97, 41, 89, 57)
        }, accent)
        stroke(Path(88, 58) { $0.curve(98, 30, 111, 13, 135, 16) }, 2, .surface)
        stroke(Path(64, 38) { $0.line(74, 37) }, 2, .surface)
    }

    func ears() {
        for ear in [placed(72, 65, angle: -12), placed(88, 65, angle: 6, flip: true)] {
            ear.fill(Path(0, 0) {
                $0.curve(-20, -8, -31, -42, -25, -63)
                $0.curve(-5, -56, 6, -33, 3, 0)
            })
            ear.fill(Path(-1, -6) {
                $0.curve(-11, -21, -22, -29, -21, -53)
                $0.curve(-10, -44, -4, -30, -1, -6)
            }, accent)
            ear.stroke(Path(-10, -27) { $0.line(-15, -39) }, 1.6, .surface)
        }
        stroke(Path(31, 74) { $0.curve(58, 60, 111, 63, 130, 75) }, 3)
        leaf(49, 68, -137)
        leaf(54, 68, 173)
        leaf(108, 69, -23, 1.35)
        leaf(105, 69, 35)
        flower(57, 69, 11)
        flower(104, 67, 10)
        flower(81, 67, 16)
    }

    func storm() {
        fill(Path(17, 40) {
            $0.curve(17, 29, 24, 25, 34, 26)
            $0.curve(37, 12, 49, 12, 56, 17)
            $0.curve(66, -1, 92, 0, 98, 16)
            $0.curve(112, 11, 124, 19, 125, 29)
            $0.curve(133, 27, 140, 32, 142, 38)
        })
        let bolt = Path(83, 12) {
            $0.line(58, 39); $0.line(73, 39); $0.line(62, 60)
            $0.line(99, 29); $0.line(82, 29); $0.line(96, 12); $0.closeSubpath()
        }
        stroke(bolt, 4, .surface)
        fill(bolt, accent)
        for x in [CGFloat(32), 43, 116, 127] {
            stroke(Path(x, 46) { $0.line(x - 6, 54) }, 2.3, accent)
        }
        for log in [placed(52, 73, angle: -13), placed(45, 63, angle: 8)] {
            let wood = Path(0, -9) {
                $0.line(62, -9); $0.curve(72, -8, 72, 9, 62, 9); $0.line(0, 9)
                $0.curve(-11, 9, -11, -9, 0, -9); $0.closeSubpath()
            }
            log.stroke(wood, 3, .surface)
            log.fill(wood)
            log.fill(oval(0, 0, 5, 6.5), .surface)
            log.stroke(oval(0, 0, 2.3, 3.2), 1.5)
            log.stroke(Path(13, -3) { $0.line(37, -4) }, 1.4, .surface)
            log.stroke(Path(46, 3) { $0.line(59, 2) }, 1.4, .surface)
        }
    }

    func letter() {
        for branch in [placed(55, 76), placed(105, 76, flip: true)] {
            branch.stroke(Path(0, 0) { $0.curve(-18, -14, -25, -34, -22, -48) })
            branch.leaf(-22, -42, -85)
            branch.leaf(-20, -30, -130, 1.1)
            branch.leaf(-18, -24, -45)
            branch.leaf(-11, -12, -153, 1.2)
            branch.leaf(-5, -4, 178, 0.85)
        }
        let note = placed(80, 46, angle: -10)
        let paper = Path(CGRect(x: -38, y: -24, width: 76, height: 48))
        note.fill(paper, .surface)
        note.stroke(paper, 3.5)
        note.stroke(Path(-37, 23) { $0.line(-10, 0) })
        note.stroke(Path(37, 23) { $0.line(10, 0) })
        note.stroke(Path(-37, -23) { $0.line(0, 8); $0.line(37, -23) }, 3)
        note.fill(Path(0, 16) {
            $0.curve(-26, -1, -9, -13, 0, -4)
            $0.curve(10, -14, 24, 1, 0, 16)
        }, accent)
    }

    func laurel() {
        for sprig in [placed(90, 83), placed(70, 83, flip: true)] {
            sprig.stroke(Path(0, 0) { $0.curve(-32, -6, -59, -29, -44, -62) }, 2.5)
            sprig.leaf(-46, -56, -43)
            sprig.leaf(-48, -44, -104)
            sprig.leaf(-46, -35, -51, 0.8)
            sprig.leaf(-43, -28, -136)
            sprig.leaf(-36, -19, -86, 0.74)
            sprig.leaf(-29, -13, -166)
            sprig.leaf(-21, -8, -112, 0.65)
            sprig.leaf(-12, -4, 183)
        }
        for coin in [placed(88, 30, angle: 16, scale: 0.8), placed(75, 43, angle: -12)] {
            coin.fill(oval(0, 0, 20, 20), .surface)
            coin.fill(oval(0, 0, 18, 18), accent)
            coin.stroke(oval(0, 0, 14.5, 14.5), 1.2, .surface)
            coin.fill(Path(-8, 9) {
                $0.curve(1, 4, -12, -4, -4, -9)
                $0.curve(1, -12, 6, -8, 6, -5)
                $0.line(9, -1); $0.line(6, 0); $0.line(5, 4); $0.line(2, 4); $0.line(5, 9)
            })
        }
    }

    func caskets() {
        for box in [placed(30, 47, angle: -8, scale: 0.83), placed(130, 47, angle: 8, scale: 0.83),
                    placed(80, 50, scale: 1.1)] {
            let body = Path(-25, 20) {
                $0.line(-25, -8); $0.curve(-24, -27, 21, -29, 25, -8)
                $0.line(25, 20); $0.closeSubpath()
            }
            box.stroke(body, 5, .surface)
            box.fill(body)
            box.stroke(Path(-25, -6) { $0.line(25, -6) }, 2.5, .surface)
            for x in [CGFloat(-18), 18] {
                box.stroke(Path(x, -15) { $0.line(x, 17) }, 3, accent)
                box.fill(oval(x, 12, 1.3, 1.3))
            }
            box.fill(Path(0, -11) {
                $0.line(8, -6); $0.line(6, 5); $0.line(0, 9); $0.line(-6, 5); $0.line(-8, -6)
            }, accent)
            box.fill(oval(0, -3, 2.5, 2.5))
            box.stroke(Path(0, -3) { $0.line(0, 3) }, 2.5)
        }
        for angle in [-40.0, 0, 40] {
            placed(80, 26, angle: angle).stroke(Path(0, -7) { $0.line(0, -17) }, 2.5, accent)
        }
    }

    func curtain() {
        for side in [placed(80, 8), placed(80, 8, flip: true)] {
            side.fill(Path(1, 0) {
                $0.line(-54, 0); $0.line(-54, 70)
                $0.curve(-44, 75, -32, 70, -26, 73)
                $0.line(-38, 45); $0.curve(-15, 41, -2, 22, 1, 0)
            })
            side.stroke(Path(-19, 5) { $0.curve(-22, 21, -31, 32, -42, 38) }, 2, .surface)
            side.stroke(Path(-53, 43) { $0.line(-37, 46) }, 5, accent)
        }
        fill(Path(80, 32) {
            $0.curve(81, 44, 85, 49, 96, 50); $0.curve(84, 52, 82, 55, 80, 69)
            $0.curve(78, 56, 76, 52, 64, 50); $0.curve(76, 48, 78, 44, 80, 32)
        }, accent)
    }
}

private extension Path {
    init(_ x: CGFloat, _ y: CGFloat, draw: (inout Path) -> Void) {
        self.init()
        move(to: CGPoint(x: x, y: y))
        draw(&self)
    }

    mutating func line(_ x: CGFloat, _ y: CGFloat) {
        addLine(to: CGPoint(x: x, y: y))
    }

    mutating func curve(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat, _ y: CGFloat) {
        addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
    }
}
