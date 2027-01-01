import SwiftUI

struct LedgeView: View {
    let ledge: Ledge
    let shelf: Shelf

    var body: some View {
        let size = ledge.size(in: ledge.phase), openSize = ledge.size(in: .open)
        ZStack(alignment: .top) {
            openContent
                .frame(width: openSize.width, height: openSize.height)
                .scaleEffect(size.width / openSize.width, anchor: .top)
                .modifier(Fade(isShown: ledge.phase == .open))
                .allowsHitTesting(ledge.phase == .open)
            Label("Drop here", systemImage: "arrow.down")
                .font(.system(size: 13, weight: .medium))
                .frame(height: ledge.notch == nil ? size.height : 40)
                .scaleEffect(ledge.phase == .idle ? 0.6 : 1)
                .frame(width: size.width, height: size.height, alignment: .bottom)
                .modifier(Fade(isShown: ledge.phase == .waiting))
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .modifier(LedgeSurface(ledge: ledge))
        .padding(.top, ledge.notch == nil ? Ledge.margin : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var openContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                status
                Spacer(minLength: ledge.notch?.width ?? 0)
                Button("Clear", systemImage: "trash") { shelf.trash(shelf.files) }
                    .disabled(shelf.files.isEmpty)
                    .help("Move everything to the Trash")
                Button("Settings", systemImage: "gearshape", action: showSettingsWindow)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, ledge.notch == nil ? 20 : 14)
            .frame(height: max(Ledge.headerHeight, ledge.notch?.height ?? 0))

            FileGridView(grid: ledge.grid)
                .overlay {
                    if shelf.files.isEmpty {
                        Label("Drop files here", systemImage: "arrow.down")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .background(.primary.opacity(ledge.isTargeted ? 0.12 : 0), in: .rect(cornerRadius: 16))
                .padding([.horizontal, .bottom], 8)
        }
    }

    @ViewBuilder private var status: some View {
        if shelf.incomingCount > 0 {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text(ledge.notch == nil ? "Adding \(shelf.incomingCount)…" : "\(shelf.incomingCount)")
            }
        } else if let problem = shelf.problem {
            Group {
                if ledge.notch == nil { Text(problem) } else { Image(systemName: "exclamationmark.triangle.fill") }
            }
                .foregroundStyle(.orange)
                .lineLimit(1)
                .help(problem)
        } else {
            Text(ledge.notch != nil ? "\(shelf.files.count)" : shelf.files.count == 1 ? "1 item" : "\(shelf.files.count) items")
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}

private struct Fade: ViewModifier {
    let isShown: Bool

    func body(content: Content) -> some View {
        content.animation(isShown ? .easeOut(duration: 0.25).delay(0.1) : .easeOut(duration: 0.15)) {
            $0.opacity(isShown ? 1 : 0).blur(radius: isShown ? 0 : 6)
        }
    }
}

private struct LedgeSurface: ViewModifier {
    let ledge: Ledge

    func body(content: Content) -> some View {
        let isOpen = ledge.phase == .open, isHidden = ledge.phase == .idle
        if ledge.notch != nil {
            let shape = NotchShape(shoulder: isHidden ? 0 : 8, corner: isOpen ? 28 : isHidden ? 10 : 20)
            content
                .clipShape(shape)
                // Anything visible here at rest slides along when switching desktops. Fully clear, it would get no mouse events.
                .background(.black.opacity(ledge.isResting ? 0.02 : 1), in: shape)
        } else {
            let shape = RoundedRectangle(cornerRadius: isOpen ? 24 : 22)
            content
                .clipShape(shape)
                .glassEffect(.regular, in: shape)
                .scaleEffect(isHidden ? 0.85 : 1)
                .opacity(isHidden ? 0 : 1)
        }
    }
}

private struct NotchShape: Shape {
    var shoulder: CGFloat
    var corner: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(shoulder, corner) }
        set { (shoulder, corner) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX - shoulder, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + shoulder), control: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - corner))
            path.addQuadCurve(to: CGPoint(x: rect.minX + corner, y: rect.maxY), control: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX - corner, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - corner), control: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + shoulder))
            path.addQuadCurve(to: CGPoint(x: rect.maxX + shoulder, y: rect.minY), control: CGPoint(x: rect.maxX, y: rect.minY))
            path.closeSubpath()
        }
    }
}
