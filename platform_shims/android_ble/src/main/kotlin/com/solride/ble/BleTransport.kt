package com.solride.ble

/**
 * Mockable BLE transport interface per ADR `2026-12-29-use-mockable-ble-transport-interface.md`.
 *
 * Isolates Android Bluetooth radio calls so menu pairing flows, permission-denied recovery,
 * and timeout handling remain 100% testable without physical trainer hardware.
 */
interface BleTransport {
    val state: BleLinkState
    val discoveredDevices: List<BleDeviceDescriptor>

    fun permissionState(): BlePermissionState
    fun startScan(): BleLinkState
    fun stopScan()
    fun connect(deviceId: String): BleLinkState
    fun disconnect(): BleLinkState
}

/**
 * Deterministic in-memory [BleTransport] for unit tests, desktop dev, and CI verification.
 */
class MockBleTransport(
    var simulatedPermission: BlePermissionState = BlePermissionState.GRANTED,
    private val catalog: List<BleDeviceDescriptor> = defaultMockTrainers(),
    private val gattQueue: GattOperationQueue = GattOperationQueue(),
) : BleTransport {

    private var _state: BleLinkState = BleLinkState.Disconnected
    override val state: BleLinkState
        get() = _state

    private val _discovered = mutableListOf<BleDeviceDescriptor>()
    override val discoveredDevices: List<BleDeviceDescriptor>
        get() = _discovered.toList()

    override fun permissionState(): BlePermissionState = simulatedPermission

    override fun startScan(): BleLinkState {
        _discovered.clear()
        if (simulatedPermission != BlePermissionState.GRANTED) {
            _state = BleLinkState.PermissionDenied(
                permanentlyDenied = simulatedPermission == BlePermissionState.PERMANENTLY_DENIED,
            )
            return _state
        }
        _state = BleLinkState.Scanning
        return _state
    }

    /** Delivers mock discovery results while scanning (call with empty list to simulate timeout). */
    fun deliverScanResults(devices: List<BleDeviceDescriptor> = catalog): BleLinkState {
        if (_state !is BleLinkState.Scanning) return _state
        if (devices.isEmpty()) {
            _state = BleLinkState.ScanTimedOut(
                "No trainers found. Wake your trainer by pedaling and close competing apps.",
            )
            return _state
        }
        devices.forEach { device ->
            if (_discovered.none { it.id == device.id }) {
                _discovered.add(device)
            }
        }
        return _state
    }

    /** Triggers the 10-second empty scan timeout state explicitly. */
    fun triggerScanTimeout(): BleLinkState {
        if (_state is BleLinkState.Scanning) {
            _state = BleLinkState.ScanTimedOut(
                "No trainers found. Wake your trainer by pedaling and close competing apps.",
            )
        }
        return _state
    }

    override fun stopScan() {
        if (_state is BleLinkState.Scanning) {
            _state = BleLinkState.Disconnected
        }
    }

    override fun connect(deviceId: String): BleLinkState {
        if (simulatedPermission != BlePermissionState.GRANTED) {
            _state = BleLinkState.PermissionDenied(
                permanentlyDenied = simulatedPermission == BlePermissionState.PERMANENTLY_DENIED,
            )
            return _state
        }
        val device = _discovered.find { it.id == deviceId } ?: catalog.find { it.id == deviceId }
        if (device == null) {
            _state = BleLinkState.Error("Trainer device not found: $deviceId")
            return _state
        }
        _state = BleLinkState.Connecting(device.id)
        gattQueue.enqueue("cccd_enable_${device.id}") { /* Simulated descriptor enable */ }
        gattQueue.enqueue("ftms_request_control_${device.id}") { /* Simulated 0x2AD9 control */ }
        gattQueue.drainAll()
        _state = BleLinkState.Connected(device)
        return _state
    }

    override fun disconnect(): BleLinkState {
        gattQueue.clear()
        _state = BleLinkState.Disconnected
        return _state
    }

    companion object {
        fun defaultMockTrainers(): List<BleDeviceDescriptor> = listOf(
            BleDeviceDescriptor(
                id = "ftms-kickr-01",
                name = "Wahoo KICKR CORE",
                rssiDbm = -56,
            ),
            BleDeviceDescriptor(
                id = "ftms-tacx-02",
                name = "Tacx Flux S Smart",
                rssiDbm = -71,
            ),
        )
    }
}
