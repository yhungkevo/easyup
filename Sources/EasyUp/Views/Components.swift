import SwiftUI

struct SourceTile: View {
    let info: SourceInfo
    var size: CGFloat = 42

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(LinearGradient(colors: [info.color, info.color2], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color.white.opacity(0.18), .clear],
                    startPoint: .top,
                    endPoint: .center
                ))
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
            Image(systemName: info.symbol)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}

struct StatusPill: View {
    let status: DownloadStatus

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 8, weight: .semibold))
            Text(label).font(.system(size: 10.5, weight: .medium))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(color.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(color.opacity(0.22), lineWidth: 0.8))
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
        case .queued, .preparing: return Color(hex: 0xD5D5D8)
        case .downloading: return Color(hex: 0xE7C98A)
        case .processing: return Color(hex: 0xD8B66C)
        case .optimizing: return Color(hex: 0xF2E3BB)
        case .completed: return Color(hex: 0x73C993)
        case .failed: return Color(hex: 0xE0737E)
        case .cancelled: return Color(hex: 0x9A9CA3)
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
                        .frame(width: geo.size.width * 0.32)
                        .offset(x: sweep ? geo.size.width * 0.68 : -geo.size.width * 0.32)
                        .onAppear {
                            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: false)) {
                                sweep = true
                            }
                        }
                } else {
                    Capsule()
                        .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(6, geo.size.width * CGFloat(min(max(progress, 0), 1))))
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 4)
        .animation(.easeOut(duration: 0.18), value: progress)
    }
}
