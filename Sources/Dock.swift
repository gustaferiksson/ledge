import AppKit

struct Dock: Equatable {
    enum Edge {
        case bottom, left, right
    }

    private typealias MainConnectionID = @convention(c) () -> Int32
    private typealias GetDockRect = @convention(c) (Int32, UnsafeMutablePointer<CGRect>, UnsafeMutablePointer<Int32>) -> CGError

    static let screenGap: CGFloat = 6

    let frame: CGRect
    let edge: Edge
    let screen: NSScreen
    let isVisible: Bool
    let metrics: DockMetrics

    // Public API only tells how much of the screen the Dock takes, not where it starts and ends.
    private static let skyLight: (mainConnectionID: MainConnectionID, getDockRect: GetDockRect)? = {
        let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
        guard let mainConnectionID = dlsym(handle, "SLSMainConnectionID"),
              let getDockRect = dlsym(handle, "SLSGetDockRectWithReason")
        else { return nil }
        return (unsafeBitCast(mainConnectionID, to: MainConnectionID.self), unsafeBitCast(getDockRect, to: GetDockRect.self))
    }()

    @MainActor static func current() -> Dock? {
        var flipped = CGRect.zero, reason: Int32 = 0
        guard let skyLight, skyLight.getDockRect(skyLight.mainConnectionID(), &flipped, &reason) == .success,
              let primary = NSScreen.screens.first
        else { return nil }
        let reported = CGRect(x: flipped.minX, y: primary.frame.maxY - flipped.maxY, width: flipped.width, height: flipped.height)
        guard let screen = NSScreen.screens.first(where: { $0.frame.insetBy(dx: -1, dy: -1).contains(CGPoint(x: reported.midX, y: reported.midY)) }) else { return nil }

        let edge = reported.width > reported.height ? Edge.bottom : reported.midX < screen.frame.midX ? .left : .right
        let metrics = DockGap.metrics(length: max(reported.width, reported.height))
        if !reported.isEmpty { return Dock(frame: reported, edge: edge, screen: screen, isVisible: true, metrics: metrics) }

        // With auto-hide on, the reported thickness stays 0 even while the Dock is out.
        let thickness = metrics.depth + screenGap
        let frame = switch edge {
        case .bottom: CGRect(x: reported.minX, y: screen.frame.minY, width: reported.width, height: thickness)
        case .left: CGRect(x: screen.frame.minX, y: reported.minY, width: thickness, height: reported.height)
        case .right: CGRect(x: screen.frame.maxX - thickness, y: reported.minY, width: thickness, height: reported.height)
        }
        // The Dock's window stays on screen until it has slid away, but it leaves as soon as the mouse does.
        let reach = edge == .bottom ? frame.insetBy(dx: -screen.frame.width, dy: -10) : frame.insetBy(dx: -10, dy: -screen.frame.height)
        return Dock(frame: frame, edge: edge, screen: screen, isVisible: reach.contains(NSEvent.mouseLocation) && isWindowOnScreen, metrics: metrics)
    }

    func rect(from start: CGFloat, length: CGFloat) -> CGRect {
        let depth = metrics.depth + Self.screenGap
        return switch edge {
        case .bottom: CGRect(x: frame.minX + start, y: screen.frame.minY, width: length, height: depth)
        case .left: CGRect(x: screen.frame.minX, y: frame.maxY - start - length, width: depth, height: length)
        case .right: CGRect(x: screen.frame.maxX - depth, y: frame.maxY - start - length, width: depth, height: length)
        }
    }

    func start(of rect: CGRect) -> CGFloat {
        edge == .bottom ? rect.minX - frame.minX : frame.maxY - rect.maxY
    }

    private static var isWindowOnScreen: Bool {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains {
            $0[kCGWindowOwnerName as String] as? String == "Dock" && $0[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.dockWindow))
        }
    }
}
