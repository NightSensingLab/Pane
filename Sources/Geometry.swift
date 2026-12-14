import CoreGraphics

enum Layout: String, CaseIterable {
    case halves = "左右分屏"
    case rows = "上下分屏"
    case thirds = "三栏分屏"
    case quarters = "四宫格"

    var columns: Int {
        switch self {
        case .halves, .quarters: return 2
        case .rows: return 1
        case .thirds: return 3
        }
    }

    var rowCount: Int { self == .rows || self == .quarters ? 2 : 1 }
    var count: Int { columns * rowCount }

    // Both the thumbnails and Accessibility use a top-left origin.
    // Round boundaries rather than widths so that adjacent edges always coincide.
    func frames(in rect: CGRect) -> [CGRect] {
        func x(_ i: Int) -> CGFloat { rect.minX + (rect.width * CGFloat(i) / CGFloat(columns)).rounded() }
        func y(_ i: Int) -> CGFloat { rect.minY + (rect.height * CGFloat(i) / CGFloat(rowCount)).rounded() }
        return (0..<count).map { index in
            let column = index % columns
            let row = index / columns
            return CGRect(x: x(column), y: y(row), width: x(column+1) - x(column), height: y(row+1) - y(row))
        }
    }
}

// Cocoa measures y from the bottom of the primary screen. Quartz measures it from the top.
func desktopRect(_ rect: CGRect, primaryTop: CGFloat) -> CGRect {
    CGRect(x: rect.minX, y: primaryTop - rect.maxY, width: rect.width, height: rect.height)
}

func displayIndex(for rect: CGRect, in screens: [CGRect]) -> Int? {
    var largest: CGFloat = 0
    var best: Int?
    for (i, screen) in screens.enumerated() {
        let intersection = screen.intersection(rect)
        let area = intersection.width * intersection.height
        if area > largest { largest = area; best = i }
    }
    return best
}
