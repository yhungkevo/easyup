import SwiftUI

struct SourceTile: View {
    let info: SourceInfo
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .fill(LinearGradient(colors: [info.color, info.color2], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color.white.opacity(0.32), .clear],
                    startPoint: .top,
                    endPoint: .center
                ))
                .blendMode(.plusLighter)
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .strokeBorder(LinearGradient(
                    colors: [Color.white.opacity(0.55), Color.white.opacity(0.05)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ), lineWidth: 1)
            Image(systemName: info.symbol)
                .font(.system(size: size * 0.40, weight: .bold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 1)
        }
        .frame(width: size, height: size)
        .shadow(color: info.color.opacity(0.4), radius: 9, x: 0, y: 4)
    }
}

struct StatusPill: View {
    let status: DownloadStatus

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 8.5, weight: .bold))
            Text(label).font(.system(size: 10.5, weight: .bold, design: .rounded))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(color.opacity(0.14)))
        .overlay(Capsule().strokeBorder(color.opacity(0.28), lineWidth: 1))
        .fixedSize()
    }

    private var label: String {
        switch status {
        case .queued: return "Queued"
        case .preparing: return "Starting"
        case .downloading: return "Downloading"
        case .processing: return "Finishing"
        case .optimizing: return "Optimizing"
        case .completed: return "Done"
        case .failed: return "Failed"
        case .cancelled: return "Canceled"
        }
    }

    private var symbol: String {
        switch status {
        case .queued: return "clock"
        case .preparing: return "sparkles"
        case .downloading: return "arrow.down"
        case .processing: return "gearshape.2"
        case .optimizing: return "wand.and.stars"
        case .completed: return "checkmark"
        case .failed: return "exclamationmark"
        case .cancelled: return "minus"
        }
    }

    private var color: Color {
        switch status {
        case .queued, .preparing: return Color(hex: 0xC9D4EA)
        case .downloading: return Color(hex: 0x7CC4FF)
        case .processing: return Color(hex: 0xC9A8FF)
        case .optimizing: return Color(hex: 0xFFC857)
        case .completed: return Color(hex: 0x4CE39A)
        case .failed: return Color(hex: 0xFF8CA0)
        case .cancelled: return Color(hex: 0x9AA6BD)
        }
    }
}

struct ProgressBar: View {
    let progress: Double
    let indefinite: Bool
    let colors: [Color]

    @State private var sweep = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                if indefinite {
                    Capsule()
                        .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * 0.34)
                        .offset(x: sweep ? geo.size.width * 0.66 : -geo.size.width * 0.34)
                        .onAppear {
                            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: false)) {
                                sweep = true
                            }
                        }
                } else {
                    Capsule()
                        .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .overlay(
                            Capsule().fill(LinearGradient(
                                colors: [Color.white.opacity(0.4), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            ))
                        )
                        .frame(width: max(8, geo.size.width * CGFloat(min(max(progress, 0), 1))))
                        .shadow(color: (colors.last ?? .clear).opacity(0.65), radius: 7, x: 0, y: 0)
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 6)
        .animation(.easeInOut(duration: 0.25), value: progress)
    }
}
