package com.solride.ble

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class GattOperationQueueTest {
    @Test
    fun executesOperationsInStrictFifoOrder() {
        val queue = GattOperationQueue()
        val order = mutableListOf<String>()

        queue.enqueue("enable_cccd") { order.add("enable_cccd") }
        queue.enqueue("request_control") { order.add("request_control") }
        queue.enqueue("set_sim_grade") { order.add("set_sim_grade") }

        assertEquals(3, queue.pendingCount)
        assertEquals(3, queue.drainAll())
        assertEquals(0, queue.pendingCount)
        assertEquals(listOf("enable_cccd", "request_control", "set_sim_grade"), order)
        assertEquals(order, queue.executedLabels)
        assertFalse(queue.runNext())
    }

    @Test
    fun clearDropsPendingOperations() {
        val queue = GattOperationQueue()
        queue.enqueue("op1") {}
        assertEquals(1, queue.pendingCount)
        queue.clear()
        assertEquals(0, queue.pendingCount)
        assertTrue(queue.executedLabels.isEmpty())
    }
}
