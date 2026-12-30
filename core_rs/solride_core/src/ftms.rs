//! Logical FTMS trainer FSM and mockable BLE transport contract for Sprint 2.
//!
//! Covers `Disconnected`, `Scanning`, `Connecting`, `Ready`, `Reconnecting`, `Demo`, and
//! `PermissionDenied` states without requiring physical Bluetooth hardware. Full `0x2AD2`
//! notification parsing and `0x2AD9` control-point streaming land in Sprint 3.

pub const DEFAULT_SCAN_TIMEOUT_S: u32 = 10;
pub const MAX_BACKOFF_DELAY_S: u32 = 30;
pub const MAX_DISPLAY_NAME_CHARS: usize = 18;
pub const MAX_SIM_GRADE_PCT: f32 = 20.0;
pub const DEFAULT_CRR: f32 = 0.004;
pub const DEFAULT_CW_KG_M: f32 = 0.51;

/// Encodes an FTMS Control Point (`0x2AD9`) Set Indoor Bike Simulation Parameters packet (`0x11`).
///
/// Format: `[opcode=0x11, wind_le(0.001 m/s), grade_le(0.01%), crr(0.0001), cw(0.01 kg/m)]`.
pub fn encode_sim_grade_command(
    grade_pct: f32,
    wind_speed_mps: f32,
    crr: f32,
    cw_kg_m: f32,
) -> [u8; 7] {
    let clamped_grade = if grade_pct.is_finite() {
        grade_pct.clamp(-MAX_SIM_GRADE_PCT, MAX_SIM_GRADE_PCT)
    } else {
        0.0
    };
    let clamped_wind = if wind_speed_mps.is_finite() {
        wind_speed_mps.clamp(-30.0, 30.0)
    } else {
        0.0
    };
    let wind_raw = (clamped_wind * 1000.0).round() as i16;
    let grade_raw = (clamped_grade * 100.0).round() as i16;
    let crr_raw = (crr.clamp(0.0, 0.0255) * 10_000.0).round() as u8;
    let cw_raw = (cw_kg_m.clamp(0.0, 2.55) * 100.0).round() as u8;
    let wind_bytes = wind_raw.to_le_bytes();
    let grade_bytes = grade_raw.to_le_bytes();
    [
        0x11,
        wind_bytes[0],
        wind_bytes[1],
        grade_bytes[0],
        grade_bytes[1],
        crr_raw,
        cw_raw,
    ]
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TrainerDevice {
    pub id: String,
    pub name: String,
    pub rssi_dbm: i16,
    pub supports_ftms: bool,
    pub supports_sim_grade: bool,
    pub last_connected_iso: Option<String>,
}

impl TrainerDevice {
    /// Maps RSSI (dBm) to 0..=3 signal strength bars for the 10-foot status pill.
    pub fn signal_bars(&self) -> u8 {
        if self.rssi_dbm >= -60 {
            3
        } else if self.rssi_dbm >= -75 {
            2
        } else if self.rssi_dbm >= -90 {
            1
        } else {
            0
        }
    }

    /// Returns a pill-safe truncated device name per `docs/design-system.md`.
    pub fn display_name(&self, max_chars: usize) -> String {
        if self.name.chars().count() <= max_chars {
            return self.name.clone();
        }
        let truncated: String = self
            .name
            .chars()
            .take(max_chars.saturating_sub(1))
            .collect();
        format!("{truncated}…")
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum TrainerLinkState {
    Disconnected,
    Scanning,
    Connecting { device_id: String },
    Ready { device: TrainerDevice },
    Reconnecting { device_id: String, attempt: u32 },
    Demo,
    PermissionDenied,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum TrainerEvent {
    StartScan,
    PermissionDenied,
    DeviceDiscovered(TrainerDevice),
    ScanTimedOut,
    SelectDevice(String),
    ConnectionEstablished(TrainerDevice),
    ConnectionDropped,
    RetryTick,
    EnableDemoMode,
    Disconnect,
}

/// Abstract BLE transport seam so unit tests and BDD scenarios run without radio hardware.
pub trait BleTransport {
    fn is_permission_granted(&self) -> bool;
    fn start_scan(&mut self) -> Result<Vec<TrainerDevice>, &'static str>;
    fn connect(&mut self, device_id: &str) -> Result<TrainerDevice, &'static str>;
    fn disconnect(&mut self);
}

/// Deterministic fake transport for desktop iteration, unit tests, and CI BDD suites.
#[derive(Debug, Clone)]
pub struct MockBleTransport {
    pub permission_granted: bool,
    pub devices: Vec<TrainerDevice>,
    pub connected_device_id: Option<String>,
}

impl Default for MockBleTransport {
    fn default() -> Self {
        Self {
            permission_granted: true,
            devices: vec![
                TrainerDevice {
                    id: "ftms-kickr-01".to_string(),
                    name: "Wahoo KICKR CORE".to_string(),
                    rssi_dbm: -56,
                    supports_ftms: true,
                    supports_sim_grade: true,
                    last_connected_iso: None,
                },
                TrainerDevice {
                    id: "ftms-tacx-02".to_string(),
                    name: "Tacx Flux S Smart".to_string(),
                    rssi_dbm: -71,
                    supports_ftms: true,
                    supports_sim_grade: true,
                    last_connected_iso: None,
                },
            ],
            connected_device_id: None,
        }
    }
}

impl BleTransport for MockBleTransport {
    fn is_permission_granted(&self) -> bool {
        self.permission_granted
    }

    fn start_scan(&mut self) -> Result<Vec<TrainerDevice>, &'static str> {
        if !self.permission_granted {
            return Err("Bluetooth scan/connect permission denied");
        }
        Ok(self.devices.clone())
    }

    fn connect(&mut self, device_id: &str) -> Result<TrainerDevice, &'static str> {
        if !self.permission_granted {
            return Err("Bluetooth scan/connect permission denied");
        }
        let device = self
            .devices
            .iter()
            .find(|d| d.id == device_id)
            .cloned()
            .ok_or("Trainer device not found")?;
        self.connected_device_id = Some(device.id.clone());
        Ok(device)
    }

    fn disconnect(&mut self) {
        self.connected_device_id = None;
    }
}

/// Pure-Rust logical trainer state machine governing pairing, recovery, and Demo Mode.
#[derive(Debug, Clone)]
pub struct TrainerFsm {
    state: TrainerLinkState,
    discovered: Vec<TrainerDevice>,
    last_error: Option<String>,
    scan_timeout_s: u32,
    target_sim_grade_pct: f32,
}

impl Default for TrainerFsm {
    fn default() -> Self {
        Self::new()
    }
}

impl TrainerFsm {
    pub fn new() -> Self {
        Self {
            state: TrainerLinkState::Disconnected,
            discovered: Vec::new(),
            last_error: None,
            scan_timeout_s: DEFAULT_SCAN_TIMEOUT_S,
            target_sim_grade_pct: 0.0,
        }
    }

    pub fn target_sim_grade_pct(&self) -> f32 {
        self.target_sim_grade_pct
    }

    /// Updates the current road gradient exposed to the trainer layer and returns an encoded
    /// FTMS `0x2AD9` simulation command when a SIM-capable trainer is `Ready`.
    pub fn apply_road_grade(&mut self, grade_pct: f32) -> Option<[u8; 7]> {
        let clamped = if grade_pct.is_finite() {
            grade_pct.clamp(-MAX_SIM_GRADE_PCT, MAX_SIM_GRADE_PCT)
        } else {
            0.0
        };
        self.target_sim_grade_pct = clamped;
        match &self.state {
            TrainerLinkState::Ready { device } if device.supports_sim_grade => Some(
                encode_sim_grade_command(clamped, 0.0, DEFAULT_CRR, DEFAULT_CW_KG_M),
            ),
            _ => None,
        }
    }

    pub fn state(&self) -> &TrainerLinkState {
        &self.state
    }

    pub fn discovered_devices(&self) -> &[TrainerDevice] {
        &self.discovered
    }

    pub fn last_error(&self) -> Option<&str> {
        self.last_error.as_deref()
    }

    pub fn scan_timeout_s(&self) -> u32 {
        self.scan_timeout_s
    }

    pub fn is_demo_mode(&self) -> bool {
        matches!(self.state, TrainerLinkState::Demo)
    }

    /// Riders can always start via a paired trainer or fall back to Demo Mode.
    pub fn can_start_ride(&self) -> bool {
        matches!(
            self.state,
            TrainerLinkState::Ready { .. }
                | TrainerLinkState::Demo
                | TrainerLinkState::Disconnected
        )
    }

    pub fn status_kind(&self) -> &'static str {
        match self.state {
            TrainerLinkState::Disconnected => "disconnected",
            TrainerLinkState::Scanning => "scanning",
            TrainerLinkState::Connecting { .. } => "connecting",
            TrainerLinkState::Ready { .. } => "connected",
            TrainerLinkState::Reconnecting { .. } => "reconnecting",
            TrainerLinkState::Demo => "demo",
            TrainerLinkState::PermissionDenied => "permission_denied",
        }
    }

    pub fn status_label(&self) -> String {
        match &self.state {
            TrainerLinkState::Disconnected => "Connect Trainer".to_string(),
            TrainerLinkState::Scanning => "Searching...".to_string(),
            TrainerLinkState::Connecting { .. } => "Connecting...".to_string(),
            TrainerLinkState::Ready { device } => device.display_name(MAX_DISPLAY_NAME_CHARS),
            TrainerLinkState::Reconnecting { attempt, .. } => {
                format!("Reconnecting ({attempt})...")
            }
            TrainerLinkState::Demo => "DEMO Mode".to_string(),
            TrainerLinkState::PermissionDenied => "Bluetooth Off".to_string(),
        }
    }

    pub fn signal_bars(&self) -> u8 {
        match &self.state {
            TrainerLinkState::Ready { device } => device.signal_bars(),
            _ => 0,
        }
    }

    pub fn reconnect_attempt(&self) -> u32 {
        match self.state {
            TrainerLinkState::Reconnecting { attempt, .. } => attempt,
            _ => 0,
        }
    }

    /// Exponential reconnect backoff capped at `MAX_BACKOFF_DELAY_S`.
    pub fn backoff_delay_s(attempt: u32) -> u32 {
        let exp = attempt.saturating_sub(1).min(5);
        (1u32 << exp).min(MAX_BACKOFF_DELAY_S)
    }

    pub fn apply(&mut self, event: TrainerEvent) -> &TrainerLinkState {
        match event {
            TrainerEvent::StartScan => {
                self.discovered.clear();
                self.last_error = None;
                self.state = TrainerLinkState::Scanning;
            }
            TrainerEvent::PermissionDenied => {
                self.discovered.clear();
                self.last_error = Some(
                    "Allow Bluetooth permissions in System Settings to scan for trainers."
                        .to_string(),
                );
                self.state = TrainerLinkState::PermissionDenied;
            }
            TrainerEvent::DeviceDiscovered(device) => {
                if !self.discovered.iter().any(|d| d.id == device.id) {
                    self.discovered.push(device);
                }
            }
            TrainerEvent::ScanTimedOut => {
                if matches!(self.state, TrainerLinkState::Scanning) && self.discovered.is_empty() {
                    self.last_error = Some(
                        "No trainers found. Wake your trainer by pedaling and close competing apps."
                            .to_string(),
                    );
                    self.state = TrainerLinkState::Disconnected;
                }
            }
            TrainerEvent::SelectDevice(device_id) => {
                self.last_error = None;
                self.state = TrainerLinkState::Connecting { device_id };
            }
            TrainerEvent::ConnectionEstablished(device) => {
                self.last_error = None;
                if !self.discovered.iter().any(|d| d.id == device.id) {
                    self.discovered.push(device.clone());
                }
                self.state = TrainerLinkState::Ready { device };
            }
            TrainerEvent::ConnectionDropped => match &self.state {
                TrainerLinkState::Ready { device } => {
                    self.state = TrainerLinkState::Reconnecting {
                        device_id: device.id.clone(),
                        attempt: 1,
                    };
                }
                TrainerLinkState::Connecting { device_id } => {
                    self.state = TrainerLinkState::Reconnecting {
                        device_id: device_id.clone(),
                        attempt: 1,
                    };
                }
                _ => {}
            },
            TrainerEvent::RetryTick => {
                if let TrainerLinkState::Reconnecting { device_id, attempt } = &self.state {
                    self.state = TrainerLinkState::Reconnecting {
                        device_id: device_id.clone(),
                        attempt: attempt.saturating_add(1),
                    };
                }
            }
            TrainerEvent::EnableDemoMode => {
                self.last_error = None;
                self.state = TrainerLinkState::Demo;
            }
            TrainerEvent::Disconnect => {
                self.last_error = None;
                self.state = TrainerLinkState::Disconnected;
            }
        }
        &self.state
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn signal_bars_and_display_name_truncation() {
        let strong = TrainerDevice {
            id: "1".to_string(),
            name: "ShortName".to_string(),
            rssi_dbm: -55,
            supports_ftms: true,
            supports_sim_grade: true,
            last_connected_iso: None,
        };
        assert_eq!(strong.signal_bars(), 3);
        assert_eq!(strong.display_name(18), "ShortName");

        let medium = TrainerDevice {
            rssi_dbm: -70,
            ..strong.clone()
        };
        assert_eq!(medium.signal_bars(), 2);

        let weak = TrainerDevice {
            rssi_dbm: -85,
            ..strong.clone()
        };
        assert_eq!(weak.signal_bars(), 1);

        let very_weak = TrainerDevice {
            rssi_dbm: -98,
            name: "Very Long Smart Trainer Name Pro".to_string(),
            ..strong
        };
        assert_eq!(very_weak.signal_bars(), 0);
        assert_eq!(
            very_weak
                .display_name(MAX_DISPLAY_NAME_CHARS)
                .chars()
                .count(),
            MAX_DISPLAY_NAME_CHARS
        );
    }

    #[test]
    fn permission_denied_and_demo_recovery() {
        let mut fsm = TrainerFsm::new();
        assert_eq!(fsm.status_kind(), "disconnected");
        assert_eq!(fsm.status_label(), "Connect Trainer");
        assert!(fsm.can_start_ride());

        fsm.apply(TrainerEvent::StartScan);
        assert_eq!(fsm.status_kind(), "scanning");
        assert_eq!(fsm.scan_timeout_s(), 10);

        fsm.apply(TrainerEvent::PermissionDenied);
        assert_eq!(fsm.state(), &TrainerLinkState::PermissionDenied);
        assert_eq!(fsm.status_label(), "Bluetooth Off");
        assert!(fsm.last_error().unwrap_or("").contains("System Settings"));

        fsm.apply(TrainerEvent::EnableDemoMode);
        assert!(fsm.is_demo_mode());
        assert_eq!(fsm.status_label(), "DEMO Mode");
        assert!(fsm.can_start_ride());
    }

    #[test]
    fn empty_scan_timeout_sets_troubleshooting_hint() {
        let mut fsm = TrainerFsm::new();
        fsm.apply(TrainerEvent::StartScan);
        fsm.apply(TrainerEvent::ScanTimedOut);
        assert_eq!(fsm.state(), &TrainerLinkState::Disconnected);
        assert!(fsm.last_error().unwrap_or("").contains("No trainers found"));
    }

    #[test]
    fn discover_select_connect_drop_retry_and_backoff() {
        let mut transport = MockBleTransport::default();
        assert!(transport.is_permission_granted());
        let devices = transport.start_scan().expect("mock scan succeeds");
        assert_eq!(devices.len(), 2);

        let mut fsm = TrainerFsm::new();
        fsm.apply(TrainerEvent::StartScan);
        for d in &devices {
            fsm.apply(TrainerEvent::DeviceDiscovered(d.clone()));
        }
        // Duplicate discovery should not create duplicate rows.
        fsm.apply(TrainerEvent::DeviceDiscovered(devices[0].clone()));
        assert_eq!(fsm.discovered_devices().len(), 2);

        fsm.apply(TrainerEvent::SelectDevice(devices[0].id.clone()));
        assert_eq!(fsm.status_kind(), "connecting");
        assert_eq!(fsm.status_label(), "Connecting...");

        let connected = transport
            .connect(&devices[0].id)
            .expect("mock connect succeeds");
        fsm.apply(TrainerEvent::ConnectionEstablished(connected));
        assert_eq!(fsm.status_kind(), "connected");
        assert_eq!(fsm.signal_bars(), 3);

        fsm.apply(TrainerEvent::ConnectionDropped);
        assert_eq!(fsm.status_kind(), "reconnecting");
        assert_eq!(fsm.reconnect_attempt(), 1);
        assert_eq!(TrainerFsm::backoff_delay_s(1), 1);
        assert_eq!(TrainerFsm::backoff_delay_s(2), 2);
        assert_eq!(TrainerFsm::backoff_delay_s(3), 4);
        assert_eq!(TrainerFsm::backoff_delay_s(10), MAX_BACKOFF_DELAY_S);

        fsm.apply(TrainerEvent::RetryTick);
        assert_eq!(fsm.reconnect_attempt(), 2);
        assert_eq!(fsm.status_label(), "Reconnecting (2)...");

        transport.disconnect();
        assert!(transport.connected_device_id.is_none());
        fsm.apply(TrainerEvent::Disconnect);
        assert_eq!(fsm.state(), &TrainerLinkState::Disconnected);
    }

    #[test]
    fn mock_transport_respects_denied_permission_and_missing_id() {
        let mut transport = MockBleTransport {
            permission_granted: false,
            ..Default::default()
        };
        assert!(!transport.is_permission_granted());
        assert!(transport.start_scan().is_err());
        assert!(transport.connect("ftms-kickr-01").is_err());

        transport.permission_granted = true;
        assert!(transport.connect("missing").is_err());
    }

    #[test]
    fn encodes_sim_grade_command_only_when_ready_trainer_supports_sim() {
        let mut fsm = TrainerFsm::new();
        assert!(fsm.apply_road_grade(5.5).is_none());
        assert!((fsm.target_sim_grade_pct() - 5.5).abs() < 1e-4);

        let dev = TrainerDevice {
            id: "ftms-sim-1".to_string(),
            name: "Smart Trainer".to_string(),
            rssi_dbm: -60,
            supports_ftms: true,
            supports_sim_grade: true,
            last_connected_iso: None,
        };
        fsm.apply(TrainerEvent::ConnectionEstablished(dev));
        let pkt = fsm.apply_road_grade(6.25).expect("SIM command emitted");
        assert_eq!(pkt[0], 0x11);
        let grade_raw = i16::from_le_bytes([pkt[3], pkt[4]]);
        assert_eq!(grade_raw, 625);

        let clamped_pkt = encode_sim_grade_command(35.0, f32::NAN, DEFAULT_CRR, DEFAULT_CW_KG_M);
        assert_eq!(i16::from_le_bytes([clamped_pkt[3], clamped_pkt[4]]), 2000);
        assert_eq!(i16::from_le_bytes([clamped_pkt[1], clamped_pkt[2]]), 0);
    }
}
