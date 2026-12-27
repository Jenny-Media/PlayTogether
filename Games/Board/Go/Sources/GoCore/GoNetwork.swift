import Accelerate
import Foundation

/// Native inference for the fixed g170-b6c96 network, format 8. See
/// Games/Board/Go/Weights.md for the unmodified weights and provenance.
/// The shared layers are immutable. Activations belong to one decision.
struct GoNetwork: Sendable {
    static let shared: GoNetwork? = {
        guard let url = Bundle.module.url(forResource: "g170", withExtension: "bin"),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        return try? GoNetwork(data)
    }()

    private struct Reader {
        let data: Data
        var offset = 0
        enum Failure: Error { case format }

        mutating func read(_ count: Int) throws -> [Float] {
            let marker = Data("@BIN@".utf8)
            guard let header = data.range(of: marker, in: offset..<min(data.count, offset + 256)),
                  header.upperBound + count * 4 <= data.count else { throw Failure.format }
            let range = header.upperBound..<(header.upperBound + count * 4)
            var result = [Float](repeating: 0, count: count)
            _ = result.withUnsafeMutableBytes { data.copyBytes(to: $0, from: range) }
            offset = range.upperBound
            return result
        }
    }

    /// Convolution kernels are stored as [row, column, input, output].
    /// A 1x1 convolution and a dense layer are both direct matrix products.
    private struct Layer: Sendable {
        let weights: [Float]
        let input, output, kernel: Int

        init(_ file: inout Reader, _ input: Int, _ output: Int, _ kernel: Int = 1) throws {
            self.input = input
            self.output = output
            self.kernel = kernel
            weights = try file.read(input * output * kernel * kernel)
        }

        func apply(_ features: [Float], _ n: Int = 1) -> [Float] {
            let width = input * kernel * kernel
            let rows = n * n
            var result = [Float](repeating: 0, count: rows * output)
            if kernel == 1 {
                vDSP_mmul(features, 1, weights, 1, &result, 1,
                          vDSP_Length(rows), vDSP_Length(output), vDSP_Length(width))
                return result
            }
            // Lower contiguous runs of each neighborhood into rows, padding
            // off-board cells with zero. Keep the scratch space local.
            var windows = [Float](repeating: 0, count: rows * width)
            let radius = kernel / 2
            features.withUnsafeBufferPointer { source in
                windows.withUnsafeMutableBufferPointer { target in
                    for p in 0..<rows {
                        let x = p % n, y = p / n
                        let left = max(0, x - radius), right = min(n, x + radius + 1)
                        for r in max(0, y - radius)...min(n - 1, y + radius) {
                            let start = (r * n + left) * input
                            let offset = (r + radius - y) * kernel + left + radius - x
                            target.baseAddress!.advanced(by: p * width + offset * input)
                                .update(from: source.baseAddress!.advanced(by: start), count: (right - left) * input)
                        }
                    }
                }
            }
            vDSP_mmul(windows, 1, weights, 1, &result, 1,
                      vDSP_Length(rows), vDSP_Length(output), vDSP_Length(width))
            return result
        }
    }

    private struct Activation: Sendable {
        let scale, bias: [Float]

        init(_ file: inout Reader, _ count: Int, scaled: Bool = false) throws {
            let mean = try file.read(count), variance = try file.read(count)
            let multiplier = scaled ? try file.read(count) : [Float](repeating: 1, count: count)
            let shift = try file.read(count)
            let factor = (0..<count).map { multiplier[$0] / sqrt(variance[$0] + 1e-20) }
            scale = factor
            bias = (0..<count).map { shift[$0] - factor[$0] * mean[$0] }
        }

        func apply(_ x: [Float], adding context: [Float]? = nil) -> [Float] {
            let c = scale.count
            var out = x
            for start in stride(from: 0, to: x.count, by: c) {
                for j in 0..<c {
                    let v = x[start + j] + (context?[j] ?? 0)
                    out[start + j] = max(0, v * scale[j] + bias[j])
                }
            }
            return out
        }
    }

    private static func pool(_ x: [Float], _ n: Int, value: Bool = false) -> [Float] {
        var result = [Float](repeating: 0, count: 96)
        for start in stride(from: 0, to: x.count, by: 32) {
            for j in 0..<32 {
                result[j] += x[start + j]
                result[64 + j] = max(result[64 + j], x[start + j])
            }
        }
        let size = Float(n - 14) * 0.1
        for j in 0..<32 {
            result[j] /= Float(n * n)
            result[j + 32] = size * result[j]
            if value { result[j + 64] = (size * size - 0.1) * result[j] }
        }
        return result
    }

    private struct Context: Sendable {
        let convolution: Layer
        let activation: Activation
        let projection: Layer

        init(_ file: inout Reader, _ channels: Int, kernel: Int) throws {
            convolution = try Layer(&file, 96, 32, kernel)
            activation = try Activation(&file, 32)
            projection = try Layer(&file, 96, channels)
        }

        func pooled(_ x: [Float], _ n: Int) -> [Float] {
            pool(activation.apply(convolution.apply(x, n)), n)
        }
    }

    private struct Residual: Sendable {
        let first, second: Activation
        let inner, outer: Layer
        let context: Context?

        init(_ file: inout Reader, global: Bool) throws {
            let channels = global ? 64 : 96
            first = try Activation(&file, 96)
            inner = try Layer(&file, 96, channels, 3)
            context = global ? try Context(&file, channels, kernel: 3) : nil
            second = try Activation(&file, channels, scaled: true)
            outer = try Layer(&file, channels, 96, 3)
        }

        func apply(_ input: inout [Float], _ n: Int) {
            let x = first.apply(input)
            let bias = context.map { $0.projection.apply($0.pooled(x, n)) }
            let y = second.apply(inner.apply(x, n), adding: bias)
            let change = outer.apply(y, n)
            for i in input.indices { input[i] += change[i] }
        }
    }

    private let spatial, global: Layer
    private let blocks: [Residual]
    private let trunk, policyActivation, valueActivation: Activation
    private let policy, point, pass, value, hidden, outcome: Layer
    private let context: Context
    private let hiddenBias, outcomeBias: [Float]

    init(_ data: Data) throws {
        guard data.count == 4_124_446,
              data.starts(with: "g170-b6c96-s175395328-d26788732\n8\n22\n19\n".utf8) else {
            throw Reader.Failure.format
        }
        var file = Reader(data: data)
        spatial = try Layer(&file, 22, 96, 5)
        global = try Layer(&file, 19, 96)
        blocks = try (1...6).map { try Residual(&file, global: $0 == 3 || $0 == 5) }
        trunk = try Activation(&file, 96)
        policy = try Layer(&file, 96, 32)
        context = try Context(&file, 32, kernel: 1)
        policyActivation = try Activation(&file, 32)
        point = try Layer(&file, 32, 1)
        pass = try Layer(&file, 96, 1)
        value = try Layer(&file, 96, 32)
        valueActivation = try Activation(&file, 32)
        hidden = try Layer(&file, 96, 64)
        hiddenBias = try file.read(64)
        outcome = try Layer(&file, 64, 3)
        outcomeBias = try file.read(3)
        // The remaining score and ownership heads are unused.
    }

    /// Raw move logits (pass last) and win minus loss for the player to move.
    func predict(_ game: GoGame, side: GoSide) -> (policy: [Float], value: Float) {
        let n = game.size.rawValue
        let (board, rules) = game.networkInputs(for: side)
        var x = spatial.apply(board, n)
        let bias = global.apply(rules)
        for i in x.indices { x[i] += bias[i % 96] }
        for block in blocks { block.apply(&x, n) }
        x = trunk.apply(x)
        let pooled = context.pooled(x, n)
        let y = policyActivation.apply(policy.apply(x, n), adding: context.projection.apply(pooled))
        let logits = point.apply(y, n) + pass.apply(pooled)
        let features = Self.pool(valueActivation.apply(value.apply(x, n)), n, value: true)
        var dense = hidden.apply(features)
        for i in dense.indices { dense[i] = max(0, dense[i] + hiddenBias[i]) }
        let v = outcome.apply(dense)
        return (logits, tanh((v[0] + outcomeBias[0] - v[1] - outcomeBias[1]) * 0.5))
    }
}
