import SwiftUI

struct LedgeView: View {
    let ledge: Ledge
    let shelf: Shelf

    var body: some View {
        let size = ledge.size(in: ledge.phase), openSize = ledge.size(in: .open)
        let isAtEdge = ledge.phase == .tab || ledge.phase == .hidden
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: isAtEdge ? 18 : 24, bottomLeadingRadius: isAtEdge ? 18 : 24,
            bottomTrailingRadius: isAtEdge ? 0 : 24, topTrailingRadius: isAtEdge ? 0 : 24
        )
        ZStack(alignment: .bottomTrailing) {
            openContent
                .frame(width: openSize.width, height: openSize.height)
                .scaleEffect(size.width / openSize.width, anchor: .bottomTrailing)
                .modifier(Fade(isShown: ledge.phase == .open))
                .allowsHitTesting(ledge.phase == .open)
            dropContent
                .frame(width: size.width, height: size.height)
                .modifier(Fade(isShown: ledge.phase == .drop))
            tabContent
                .frame(width: size.width, height: size.height)
                .modifier(Fade(isShown: ledge.phase == .tab))
        }
        .frame(width: size.width, height: size.height, alignment: .bottomTrailing)
        .clipShape(shape)
        .glassEffect(.regular, in: shape)
        .offset(x: ledge.phase == .hidden ? size.width + Ledge.margin : 0)
        .padding(.trailing, ledge.trailingGap)
        .padding(.bottom, Ledge.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }

    private var openContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                status
                Spacer(minLength: 0)
                Button("Clear", systemImage: "trash") { shelf.trash(shelf.files) }
                    .disabled(shelf.files.isEmpty)
                    .help("Move everything to the Trash")
                Button("Settings", systemImage: "gearshape", action: showSettingsWindow)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 18)
            .frame(height: Ledge.headerHeight)

            FileGridView(grid: ledge.grid)
                .overlay {
                    if shelf.files.isEmpty {
                        Label("Drop files here", systemImage: "arrow.down")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .background(.primary.opacity(ledge.isTargeted ? 0.12 : 0), in: .rect(cornerRadius: 16))
                .padding([.horizontal, .bottom], Ledge.gridPadding)
        }
    }

    private var dropContent: some View {
        VStack(spacing: 8) {
            if shelf.files.isEmpty {
                Image(systemName: "arrow.down").font(.system(size: 24, weight: .medium))
            } else {
                FileStack(files: shelf.files, size: 46)
            }
            Text("Drop here").font(.system(size: 12, weight: .medium))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 16)
                .fill(.primary.opacity(ledge.isTargeted ? 0.16 : 0))
                .strokeBorder(.primary.opacity(ledge.isTargeted ? 0.8 : 0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
        }
        .padding(8)
    }

    private var tabContent: some View {
        VStack(spacing: 4) {
            FileStack(files: shelf.files, size: 30)
            if shelf.incomingCount > 0 {
                ProgressView().controlSize(.mini)
            } else if shelf.problem != nil {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            } else {
                Text("\(shelf.files.count)").monospacedDigit()
            }
        }
        .font(.system(size: 12, weight: .semibold))
    }

    @ViewBuilder private var status: some View {
        if shelf.incomingCount > 0 {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Adding \(shelf.incomingCount)…")
            }
        } else if let problem = shelf.problem {
            Text(problem)
                .foregroundStyle(.orange)
                .lineLimit(1)
                .help(problem)
        } else {
            Text(shelf.files.count == 1 ? "1 item" : "\(shelf.files.count) items")
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}

private struct FileStack: View {
    let files: [URL]
    let size: CGFloat

    var body: some View {
        ZStack {
            ForEach(Array(files.prefix(3).enumerated().reversed()), id: \.element) { index, url in
                let side: CGFloat = index == 0 ? 0 : index == 1 ? -1 : 1
                FileThumbnail(url: url, size: CGSize(width: size, height: size))
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                    .rotationEffect(.degrees(side * 11))
                    .offset(x: side * size * 0.12)
            }
        }
        .frame(width: size, height: size)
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
