package com.solride.ble

/**
 * Runtime Bluetooth permission state for Android 12+ (`BLUETOOTH_SCAN` / `BLUETOOTH_CONNECT`).
 */
enum class BlePermissionState {
    GRANTED,
    DENIED,
    PERMANENTLY_DENIED,
}

/**
 * Transport-neutral descriptor for a discovered FTMS smart trainer.
 */
data class BleDeviceDescriptor(
    val id: String,
    val name: String,
    val rssiDbm: Int,
    val supportsFtms: Boolean = true,
    val supportsSimGrade: Boolean = true,
) {
    /** Maps RSSI (dBm) into 0..=3 signal strength bars for the 10-foot status pill. */
    fun signalBars(): Int = when {
        rssiDbm >= -60 -> 3
        rssiDbm >= -75 -> 2
        rssiDbm >= -90 -> 1
        else -> 0
    }
}

/**
 * Logical state emitted by the native BLE transport boundary to `solride_core`.
 */
sealed interface BleLinkState {
    data object Disconnected : BleLinkState
    data object Scanning : BleLinkState
    data class Connecting(val deviceId: String) : BleLinkState
    data class Connected(val device: BleDeviceDescriptor) : BleLinkState
    data class PermissionDenied(val permanentlyDenied: Boolean) : BleLinkState
    data class ScanTimedOut(val message: String) : BleLinkState
    data class Error(val reason: String) : BleLinkState
}
