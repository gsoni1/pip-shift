import CoreGraphics

public enum Placement {
    /// All inputs use global, top-left-origin display coordinates in points.
    public static func bestFrame(
        current: CGRect, visible: CGRect, text: [CGRect], obstacles: [CGRect],
        pointer: CGPoint?, preferred: CGPoint? = nil
    ) -> CGRect {
        guard !current.isEmpty, !visible.isEmpty, !current.isInfinite, !visible.isInfinite else {
            return current
        }

        let w = current.width, h = current.height
        let xRange = visible.minX...max(visible.minX, visible.maxX - w)
        let yRange = visible.minY...max(visible.minY, visible.maxY - h)
        let start = CGRect(x: clamp(current.minX, to: xRange), y: clamp(current.minY, to: yRange),
                           width: w, height: h)
        let anchor = preferred ?? start.origin
        let area = w * h

        // Project each row of candidates into horizontal spans. Only boxes that
        // overlap that row need to participate in the inner loop.
        func spans(_ boxes: [CGRect], y: CGFloat) -> [Span] {
            boxes.compactMap { box in
                let height = min(y + h, box.maxY) - max(y, box.minY)
                guard height > 0 else { return nil }
                return Span(left: box.minX, right: box.maxX, height: height)
            }
        }
        func loss(x: CGFloat, lines: [Span], busy: [Span]) -> CGFloat {
            func covered(_ spans: [Span]) -> CGFloat {
                var sum: CGFloat = 0
                for span in spans where span.right > x && span.left < x + w {
                    sum += span.height * (min(span.right, x + w) - max(span.left, x))
                }
                return min(1, sum / area)
            }
            let ink = covered(lines)
            // Prefer a text-free area even over a plain area with some text.
            // Ignore sub-character slivers from OCR rounding at the boundary.
            let coversText = ink * area > min(24, 0.001 * area)
            return (coversText ? 1.2 : 0) + 12 * ink + covered(busy)
        }

        let initial = loss(x: start.minX, lines: spans(text, y: start.minY),
                           busy: spans(obstacles, y: start.minY))
        // The pointer, margin and preferred position can only steer an already
        // necessary move. Don't chase the pointer or react to tiny improvements.
        guard initial > 0.12 else { return start }
        var bestLoss = initial - max(0.12, initial * 0.10)
        var best = start

        let boxes = text + obstacles
        let xs = positions(xRange, start.minX, anchor.x, boxes.map { ($0.minX - w, $0.maxX) })
        let ys = positions(yRange, start.minY, anchor.y, boxes.map { ($0.minY - h, $0.maxY) })
        for y in ys {
            let lines = spans(text, y: y), busy = spans(obstacles, y: y)
            for x in xs {
                var score = loss(x: x, lines: lines, busy: busy)
                guard score < bestLoss else { continue }
                let frame = CGRect(x: x, y: y, width: w, height: h)
                if let pointer, frame.insetBy(dx: -12, dy: -12).contains(pointer) {
                    score += 1.5
                }
                score += bias(x, xRange, anchor.x) + bias(y, yRange, anchor.y)
                if score < bestLoss {
                    best = frame
                    bestLoss = score
                }
            }
        }
        return best
    }

    private struct Span {
        let left, right, height: CGFloat
    }

    private static func clamp(_ value: CGFloat, to range: ClosedRange<CGFloat>) -> CGFloat {
        min(max(value, range.lowerBound), range.upperBound)
    }

    /// Include exact fits against content boundaries. On very detailed screens,
    /// bound the total number of candidates by falling back to regular sampling.
    private static func positions(
        _ range: ClosedRange<CGFloat>, _ current: CGFloat, _ anchor: CGFloat,
        _ edges: [(CGFloat, CGFloat)]
    ) -> [CGFloat] {
        let a = range.lowerBound, b = range.upperBound
        var result: Set<CGFloat> = [a, b, min(b, a + 14), max(a, b - 14), (a + b) / 2,
                                    current, clamp(anchor, to: range)]
        let boundaries = Set(edges.flatMap { [$0.0, $0.1] }.filter(range.contains))
        if boundaries.count <= 80 {
            result.formUnion(boundaries)
        } else {
            for i in 1..<80 { result.insert(a + (b - a) * CGFloat(i) / 80) }
        }
        return result.sorted()
    }

    /// Break close ties in favor of a 14-point inset and the user's chosen side.
    private static func bias(_ value: CGFloat, _ range: ClosedRange<CGFloat>, _ anchor: CGFloat) -> CGFloat {
        let distance = min(value - range.lowerBound, range.upperBound - value)
        let travel = abs(value - clamp(anchor, to: range)) / max(1, range.upperBound - range.lowerBound)
        return 0.03 * min(1, abs(distance - 14) / 80) + 0.02 * travel
    }
}
