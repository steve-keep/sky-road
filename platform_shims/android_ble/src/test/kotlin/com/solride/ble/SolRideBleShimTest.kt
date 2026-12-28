package com.solride.ble

import org.junit.Assert.assertEquals
import org.junit.Test

class SolRideBleShimTest {
    @Test
    fun helloReturnsBleShimReady() {
        assertEquals("BLE Shim Ready", SolRideBleShim().hello())
    }
}
