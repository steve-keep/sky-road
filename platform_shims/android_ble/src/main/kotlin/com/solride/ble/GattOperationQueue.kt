package com.solride.ble

/**
 * Per-link serialized FIFO GATT operation queue.
 *
 * Ensures CCCD descriptor writes finish strictly before `0x2AD9` control-point writes so
 * smart-trainer firmware never sees overlapping GATT transactions.
 */
class GattOperationQueue {
    data class Operation(
        val label: String,
        val action: () -> Unit,
    )

    private val queue = ArrayDeque<Operation>()
    private val _executedLabels = mutableListOf<String>()
    private var inFlight = false

    val pendingCount: Int
        get() = queue.size

    val executedLabels: List<String>
        get() = _executedLabels.toList()

    fun enqueue(label: String, action: () -> Unit) {
        queue.addLast(Operation(label, action))
    }

    /** Executes the next queued operation synchronously if no operation is already in flight. */
    fun runNext(): Boolean {
        if (inFlight || queue.isEmpty()) return false
        val op = queue.removeFirst()
        inFlight = true
        return try {
            op.action()
            _executedLabels.add(op.label)
            true
        } finally {
            inFlight = false
        }
    }

    /** Drains all queued operations in strict FIFO order. */
    fun drainAll(): Int {
        var count = 0
        while (runNext()) {
            count++
        }
        return count
    }

    fun clear() {
        queue.clear()
    }
}
