package com.solride.ble

/**
 * Thin native Android BLE FTMS transport boundary for SolRide Mallorca.
 *
 * Sprint 1 scaffold per US-F06; Sprint 2 will add runtime `BLUETOOTH_SCAN`/`CONNECT`
 * permission handling and a serialized per-link GATT operation queue feeding `solride_core`.
 */
class SolRideBleShim {
    fun hello(): String = "BLE Shim Ready"
}
