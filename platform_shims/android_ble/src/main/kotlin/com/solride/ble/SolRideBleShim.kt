package com.solride.ble

/**
 * Thin native Android BLE FTMS transport boundary for SolRide Mallorca.
 *
 * Delegates permission checks, scanning, and connection lifecycle to an injectable [BleTransport]
 * so real Android GATT implementations and deterministic CI mocks share the exact same contract.
 */
class SolRideBleShim(
    private val transport: BleTransport = MockBleTransport(),
) {
    fun hello(): String = "BLE Shim Ready"

    fun currentState(): BleLinkState = transport.state

    fun permissionState(): BlePermissionState = transport.permissionState()

    fun startScan(): BleLinkState = transport.startScan()

    fun stopScan() = transport.stopScan()

    fun discoveredDevices(): List<BleDeviceDescriptor> = transport.discoveredDevices

    fun connect(deviceId: String): BleLinkState = transport.connect(deviceId)

    fun disconnect(): BleLinkState = transport.disconnect()
}
