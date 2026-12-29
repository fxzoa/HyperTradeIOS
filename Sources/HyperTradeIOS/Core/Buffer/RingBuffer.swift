import Foundation

/// Fixed-capacity ring buffer for high-frequency tick / candle / orderbook updates.
/// Keeps allocations bounded so rendering loops (Canvas / Swift Charts / future Metal)
/// can safely read snapshots without unbounded memory growth.
public struct RingBuffer<Element: Sendable>: Sendable {
    private var storage: [Element?]
    private var writeIndex: Int = 0
    private var countInternal: Int = 0
    public let capacity: Int

    public init(capacity: Int) {
        precondition(capacity > 0, "RingBuffer capacity must be > 0")
        self.capacity = capacity
        self.storage = Array(repeating: nil, count: capacity)
    }

    public var count: Int { countInternal }
    public var isEmpty: Bool { countInternal == 0 }

    public mutating func append(_ element: Element) {
        storage[writeIndex] = element
        writeIndex = (writeIndex + 1) % capacity
        if countInternal < capacity {
            countInternal += 1
        }
    }

    /// Replaces the most recently appended element in place, or appends when empty.
    public mutating func replaceLast(_ element: Element) {
        guard countInternal > 0 else {
            append(element)
            return
        }
        let lastIndex = (writeIndex - 1 + capacity) % capacity
        storage[lastIndex] = element
    }

    /// Returns elements in chronological order (oldest -> newest).
    public func snapshot() -> [Element] {
        guard countInternal > 0 else { return [] }
        var result: [Element] = []
        result.reserveCapacity(countInternal)
        let start = countInternal == capacity ? writeIndex : 0
        for i in 0..<countInternal {
            let idx = (start + i) % capacity
            if let value = storage[idx] {
                result.append(value)
            }
        }
        return result
    }

    public mutating func clear() {
        storage = Array(repeating: nil, count: capacity)
        writeIndex = 0
        countInternal = 0
    }
}
