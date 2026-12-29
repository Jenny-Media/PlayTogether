import CryptoKit
import Foundation

/// Immutable, shared weights for Medium through Ultimate. Only scratch space belongs to a decision.
/// The file format and provenance are documented in Weights.md.
final class XiangqiNetwork: Sendable {
    static let digest = "c07e94a5c7cbeae443ed79a8fa412875d833a7f8e04333815e39729c59d52e11"
    static let shared: XiangqiNetwork? = {
        // Bundle.module traps when the entire resource bundle is missing.
        // Check the app, test host and standalone SwiftPM tool locations safely.
        let locations = [Bundle.main.resourceURL, Bundle(for: XiangqiNetwork.self).resourceURL,
                         Bundle.main.bundleURL]
        for case let root? in locations {
            let url = root.appendingPathComponent("XiangqiCore_XiangqiCore.bundle")
            guard let bundle = Bundle(url: url),
                  let file = bundle.url(forResource: "xiangqi-c07e94a5c7cb", withExtension: "nnue"),
                  let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { continue }
            return try? XiangqiNetwork(data: data)
        }
        return nil
    }()

    enum LoadError: Error { case invalidWeights }

    private typealias Block = SIMD32<Int16>
    private typealias Material = SIMD8<Int32>
    private typealias Hidden = SIMD16<Int32>
    private typealias Output = SIMD32<Int32>
    private let features: [Block]
    private let material: [Material]
    private let heads: [Head]

    private struct Head: Sendable {
        let bias: Hidden
        let columns: [Hidden]
        let secondBias: Output
        let secondColumns: [Output]
        let outputBias: Int32
        let output: Output
    }

    init(data: Data) throws {
        guard data.count == 11_261_932,
              SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == Self.digest
        else { throw LoadError.invalidWeights }

        // LE file, 108-byte header including transformer tag. The first 512
        // values are the bias, followed by one 512-vector per feature.
        let rows = 9 * 13 * 90
        features = data.withUnsafeBytes { bytes in
            (0..<(rows + 1) * 16).map { bytes.loadUnaligned(fromByteOffset: 108 + $0 * 64, as: Block.self) }
        }
        let table = 108 + features.count * 64
        material = data.withUnsafeBytes { bytes in
            (0..<rows).map { bytes.loadUnaligned(fromByteOffset: table + $0 * 32, as: Material.self) }
        }
        let start = table + rows * 32
        heads = data.withUnsafeBytes { bytes in
            // Each material bucket has a 1024→16→32→1 head. Transpose and
            // widen signed bytes once so inference can skip zero activations.
            func column<V: SIMD>(_ offset: Int, stride: Int) -> V where V.Scalar == Int32 {
                var result = V.zero
                for i in 0..<V.scalarCount {
                    result[i] = Int32(Int8(bitPattern: bytes[offset + i * stride]))
                }
                return result
            }
            return (0..<8).map { bucket in
                let offset = start + bucket * 17_640 + 4
                let second = offset + 64 + 16 * 1024
                let last = second + 128 + 32 * 32 // rows padded to 32 inputs
                return Head(
                    bias: bytes.loadUnaligned(fromByteOffset: offset, as: Hidden.self),
                    columns: (0..<1024).map { column(offset + 64 + $0, stride: 1024) },
                    secondBias: bytes.loadUnaligned(fromByteOffset: second, as: Output.self),
                    secondColumns: (0..<16).map { column(second + 128 + $0, stride: 32) },
                    outputBias: bytes.loadUnaligned(fromByteOffset: last, as: Int32.self),
                    output: column(last + 4, stride: 1))
            }
        }
    }

    // Both perspectives use files a...i. Black reverses only the ranks.
    // The nine possible friendly general squares select the feature block.
    private func palaceOffset(_ index: Int, red: Bool) -> Int {
        let rank = red ? 9 - index / 9 : index / 9
        return (3 * rank + index % 9 - 3) * 13 * 90
    }

    func evaluate(_ cells: [XiangqiPiece?], _ turn: XiangqiSide) -> Int {
        var red = 0, black = 0, count = 0
        for (i, piece) in cells.enumerated() {
            guard let piece else { continue }
            count += 1
            if piece.kind == .general {
                if piece.side == .red { red = palaceOffset(i, red: true) }
                else { black = palaceOffset(i, red: false) }
            }
        }
        let bucket = (count - 1) / 4
        let head = heads[bucket]
        return withUnsafeTemporaryAllocation(of: Block.self, capacity: 32) { sums in
            for i in 0..<16 {
                sums[i] = features[i]
                sums[i + 16] = features[i]
            }
            var balance: Int32 = 0
            for (index, piece) in cells.enumerated() {
                guard let piece else { continue }
                // Paired friendly/enemy planes except for the shared general plane.
                let plane = switch piece.kind {
                case .chariot: 0
                case .advisor: 2
                case .cannon: 4
                case .soldier: 6
                case .horse: 8
                case .elephant: 10
                case .general: 12
                }
                let r = red + 90 * (plane + (plane != 12 && piece.side == .black ? 1 : 0))
                    + (9 - index / 9) * 9 + index % 9
                let b = black + 90 * (plane + (plane != 12 && piece.side == .red ? 1 : 0)) + index
                balance += material[r][bucket] - material[b][bucket]
                for j in 0..<16 {
                    sums[j] &+= features[(r + 1) * 16 + j]
                    sums[j + 16] &+= features[(b + 1) * 16 + j]
                }
            }
            var first = head.bias
            for i in 0..<32 {
                let v = sums[turn == .red ? i : i ^ 16]
                for j in 0..<32 where v[j] > 0 {
                    first &+= head.columns[i * 32 + j] &* Int32(min(v[j], 127))
                }
            }
            var second = head.secondBias
            for j in 0..<16 where first[j] >= 64 {
                second &+= head.secondColumns[j] &* min(first[j] >> 6, 127)
            }
            var score = head.outputBias + (turn == .red ? balance : -balance) / 2
            for i in 0..<32 {
                score += head.output[i] * min(127, max(0, second[i] >> 6))
            }
            return Int(score / 16)
        }
    }
}
