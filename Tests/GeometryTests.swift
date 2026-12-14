import Foundation
import CoreGraphics

@main
enum GeometryTests {
    static func main() {
        var failures = 0
        func check(_ test: Bool, _ label: String) {
            print(test ? "PASS" : "FAIL", label)
            if !test { failures += 1 }
        }
        let desk = CGRect(x: -100, y: 30, width: 1200, height: 900)
        check(Layout.halves.frames(in: desk) == [
            CGRect(x: -100, y: 30, width: 600, height: 900),
            CGRect(x: 500, y: 30, width: 600, height: 900)
        ], "left then right")
        check(Layout.rows.frames(in: desk) == [
            CGRect(x: -100, y: 30, width: 1200, height: 450),
            CGRect(x: -100, y: 480, width: 1200, height: 450)
        ], "top then bottom in Accessibility coordinates")
        check(Layout.thirds.frames(in: desk) == [ -100, 300, 700 ].map {
            CGRect(x: $0, y: 30, width: 400, height: 900)
        }, "three vertical columns")
        check(Layout.quarters.frames(in: desk).map(\.origin) == [
            CGPoint(x: -100,y: 30), CGPoint(x: 500,y: 30),
            CGPoint(x: -100,y: 480), CGPoint(x: 500,y: 480)
        ], "four quadrants in reading order")
        let odd = CGRect(x: -1365, y: -45, width: 1365, height: 737)
        for layout in Layout.allCases {
            let frames = layout.frames(in: odd)
            let covered = frames.reduce(0) { $0 + $1.width * $1.height }
            let disjoint = frames.enumerated().allSatisfy { i, rect in
                rect == rect.integral && odd.contains(rect) && frames.dropFirst(i+1).allSatisfy {
                    ($0.intersection(rect).width * $0.intersection(rect).height) == 0
                }
            }
            check(disjoint && covered == odd.width * odd.height, "\(layout) covers odd dimensions without overlaps")
        }
        check(desktopRect(CGRect(x:0,y:90,width:3440,height:1320),primaryTop:1440)
              == CGRect(x:0,y:30,width:3440,height:1320), "Dock and menu bar excluded")
        check(desktopRect(CGRect(x:-1200,y:1440,width:1200,height:860),primaryTop:1440)
              == CGRect(x:-1200,y:-860,width:1200,height:860), "display above primary")
        let screens = [CGRect(x: 0,y: 0,width: 1440,height: 900), CGRect(x:-1200,y:0,width:1200,height:900)]
        check(displayIndex(for: CGRect(x:-400,y:20,width:600,height:500), in:screens) == 1, "largest intersection wins")
        check(displayIndex(for: CGRect(x:1600,y:20,width:120,height:100), in:screens) == nil, "ignore off-screen windows")
        if failures > 0 { print("\(failures) failed"); exit(1) }
    }
}
