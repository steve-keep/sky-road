package com.solride.ble

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class BleTransportTest {
    @Test
    fun permissionDeniedReturnsActionableState() {
        val transport = MockBleTransport(simulatedPermission = BlePermissionState.DENIED)
        val shim = SolRideBleShim(transport)

        assertEquals(BlePermissionState.DENIED, shim.permissionState())
        val state = shim.startScan()
        assertTrue(state is BleLinkState.PermissionDenied)
        assertEquals(false, (state as BleLinkState.PermissionDenied).permanentlyDenied)
    }

    @Test
    fun scanTimeoutReturnsEmptyGuidanceState() {
        val transport = MockBleTransport()
        transport.startScan()
        val state = transport.triggerScanTimeout()

        assertTrue(state is BleLinkState.ScanTimedOut)
        assertTrue((state as BleLinkState.ScanTimedOut).message.contains("No trainers found"))
    }

    @Test
    fun discoverAndConnectUsesSerializedGattQueue() {
        val queue = GattOperationQueue()
        val transport = MockBleTransport(gattQueue = queue)
        val shim = SolRideBleShim(transport)

        assertEquals(BleLinkState.Scanning, shim.startScan())
        transport.deliverScanResults()
        assertEquals(2, shim.discoveredDevices().size)

        val connected = shim.connect("ftms-kickr-01")
        assertTrue(connected is BleLinkState.Connected)
        assertEquals(3, (connected as BleLinkState.Connected).device.signalBars())
        assertEquals(
            listOf("cccd_enable_ftms-kickr-01", "ftms_request_control_ftms-kickr-01"),
            queue.executedLabels,
        )

        assertEquals(BleLinkState.Disconnected, shim.disconnect())
    }

    @Test
    fun connectToUnknownDeviceReportsError() {
        val transport = MockBleTransport()
        val state = transport.connect("missing-device")
        assertTrue(state is BleLinkState.Error)
    }
}
