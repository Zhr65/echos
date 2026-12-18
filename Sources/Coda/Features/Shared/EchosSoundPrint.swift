import SwiftUI

// MARK: - Echos 声纹（原创功能）
//
// 每首歌在 Echos 里有一条自己的「声纹」：由这首歌的标题、歌手、专辑和时长
// 确定性生成，同一首歌在任何设备上都一样。声纹不是频谱分析，是身份图案；
// 它让曲库、播放页和分享有了 Echos 自己的视觉签名。

/// 一条声纹：由 4 组波形条组成，条高由哈希决定，颜色取封面或强调色。
struct EchosSoundPrint: Equatable, Codable {
    let bars: [Double]      // 0...1，条高
    let accentIndex: Int    // 强调条位置
    let seed: UInt64

    static func of(track: Track) -> EchosSoundPrint {
        let text = "\(track.name)|\(track.artistNames)|\(track.album.name)|\(track.durationMS)"
        var hash = FNV1a.hash(text)
        let seed = hash
        var bars: [Double] = []
        for _ in 0..<24 {
            hash = hash &* 1099511628211 &+ 0x9E3779B97F4A7C15
            let value = Double((hash >> 33) & 0x7FFF) / Double(0x7FFF)
            // 让条高有起伏，不做纯随机噪声
            bars.append(0.18 + value * 0.82)
        }
        let accent = Int(seed % 24)
        return EchosSoundPrint(bars: bars, accentIndex: accent, seed: seed)
    }

    /// 与另一首歌的相似度（0...1），用于「和这首歌声纹相近」的发现。
    func similarity(to other: EchosSoundPrint) -> Double {
        guard bars.count == other.bars.count, !bars.isEmpty else { return 0 }
        var total = 0.0
        for index in bars.indices {
            total += 1 - abs(bars[index] - other.bars[index])
        }
        return total / Double(bars.count)
    }
}

enum FNV1a {
    static func hash(_ text: String) -> UInt64 {
        var value: UInt64 = 1469598103934665603
        for byte in text.utf8 {
            value ^= UInt64(byte)
            value = value &* 1099511628211
        }
        return value
    }
}

/// 声纹渲染：24 条圆角竖条，中间 4 条加亮，整体随播放进度轻微呼吸。
struct EchosSoundPrintView: View {
    let printValue: EchosSoundPrint
    var height: CGFloat = 56
    var color: Color = Theme.accent
    var progress: Double? = nil   // 0...1，传入时已播放的条点亮
    var animated: Bool = false

    @State private var pulse = false

    var body: some View {
        Canvas { context, size in
            let count = max(1, printValue.bars.count)
            let gap = max(1.5, size.width / CGFloat(count) * 0.34)
            let barWidth = max(1.5, (size.width - gap * CGFloat(count - 1)) / CGFloat(count))
            for (index, value) in printValue.bars.enumerated() {
                let barHeight = max(3, size.height * CGFloat(value))
                let x = CGFloat(index) * (barWidth + gap)
                let rect = CGRect(x: x, y: (size.height - barHeight) / 2,
                                  width: barWidth, height: barHeight)
                let isAccent = index == printValue.accentIndex
                let played = progress.map { Double(index) / Double(count) <= $0 } ?? false
                let opacity: Double = isAccent ? 1.0 : (played ? 0.85 : 0.38)
                let scale = animated && pulse && isAccent ? 1.12 : 1.0
                let scaled = rect.insetBy(dx: 0, dy: rect.height * (1 - scale) / 2)
                context.fill(Path(roundedRect: scaled, cornerRadius: barWidth / 2),
                             with: .color(color.opacity(opacity)))
            }
        }
        .frame(height: height)
        .onAppear {
            guard animated else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
        .accessibilityHidden(true)
    }
}

/// 声纹卡：歌名 + 声纹 + 一句话说明，用在曲库/播放页入口。
struct EchosSoundPrintCard: View {
    let track: Track
    var onOpen: (() -> Void)?

    var body: some View {
        Button {
            onOpen?()
        } label: {
            HStack(spacing: 12) {
                EchosSoundPrintView(printValue: .of(track: track), height: 44, color: Theme.accent)
                    .frame(width: 64)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.name)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    Text("Echos 声纹 · \(track.artistNames)")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if onOpen != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(onOpen == nil)
    }
}
