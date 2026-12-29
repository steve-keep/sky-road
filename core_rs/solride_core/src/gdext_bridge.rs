//! GDExtension registration and class bindings bridging `solride_core` to Godot 4.3+.
// Generated closures inside `godot::godot_api` return `godot::meta::error::CallError` (>= 176 bytes).
#![allow(clippy::result_large_err)]

use crate::ftms::{
    BleTransport, MockBleTransport, TrainerDevice, TrainerEvent, TrainerFsm, TrainerLinkState,
};
use crate::route_loader::{self, RouteMeta};
use godot::prelude::*;

fn device_to_dict(device: &TrainerDevice) -> Dictionary {
    dict! {
        "id" => device.id.as_str(),
        "name" => device.name.as_str(),
        "display_name" => device.display_name(crate::ftms::MAX_DISPLAY_NAME_CHARS),
        "rssi_dbm" => device.rssi_dbm,
        "signal_bars" => device.signal_bars(),
        "supports_ftms" => device.supports_ftms,
        "supports_sim_grade" => device.supports_sim_grade,
    }
}

fn trainer_state_to_dict(fsm: &TrainerFsm) -> Dictionary {
    let device_name = match fsm.state() {
        TrainerLinkState::Ready { device } => device.name.as_str(),
        _ => "",
    };
    let device_id = match fsm.state() {
        TrainerLinkState::Ready { device } => device.id.as_str(),
        TrainerLinkState::Connecting { device_id }
        | TrainerLinkState::Reconnecting { device_id, .. } => device_id.as_str(),
        _ => "",
    };
    let mut devices = Array::<Dictionary>::new();
    for dev in fsm.discovered_devices() {
        devices.push(&device_to_dict(dev));
    }
    dict! {
        "kind" => fsm.status_kind(),
        "label" => fsm.status_label(),
        "device_id" => device_id,
        "device_name" => device_name,
        "signal_bars" => fsm.signal_bars(),
        "is_demo" => fsm.is_demo_mode(),
        "can_start_ride" => fsm.can_start_ride(),
        "scan_timeout_s" => fsm.scan_timeout_s(),
        "reconnect_attempt" => fsm.reconnect_attempt(),
        "error" => fsm.last_error().unwrap_or(""),
        "devices" => devices,
    }
}

fn route_to_dict(route: &RouteMeta) -> Dictionary {
    let mut segments = Array::<Dictionary>::new();
    for seg in &route.segments {
        let seg_dict = dict! {
            "id" => seg.id.as_str(),
            "route_id" => seg.route_id.as_str(),
            "name" => seg.name.as_str(),
            "start_dist_m" => seg.start_dist_m,
            "end_dist_m" => seg.end_dist_m,
            "elevation_gain_m" => seg.elevation_gain_m,
            "avg_grade_pct" => seg.avg_grade_pct,
        };
        segments.push(&seg_dict);
    }

    let mut profile = Array::<Dictionary>::new();
    for pt in &route.elevation_profile {
        let pt_dict = dict! {
            "dist_m" => pt.dist_m,
            "elevation_m" => pt.elevation_m,
            "grade_pct" => pt.grade_pct,
        };
        profile.push(&pt_dict);
    }

    dict! {
        "id" => route.id.as_str(),
        "name" => route.name.as_str(),
        "distance_m" => route.distance_m,
        "elevation_gain_m" => route.elevation_gain_m,
        "avg_grade_pct" => route.avg_grade_pct,
        "max_grade_pct" => route.max_grade_pct,
        "difficulty" => route.difficulty.as_str(),
        "asset_bundle_path" => route.asset_bundle_path.as_str(),
        "osm_attribution" => route.osm_attribution.as_str(),
        "segments" => segments,
        "elevation_profile" => profile,
    }
}

#[derive(GodotClass)]
#[class(init, base = Node)]
struct SolRideCore {
    trainer_fsm: TrainerFsm,
    transport: MockBleTransport,
}

#[godot_api]
impl INode for SolRideCore {}

#[godot_api]
impl SolRideCore {
    #[func]
    fn hello_solride(&self) -> GString {
        crate::hello_solride().into()
    }

    #[func]
    fn list_routes(&self) -> Array<Dictionary> {
        let mut out = Array::<Dictionary>::new();
        for route in route_loader::list_routes() {
            out.push(&route_to_dict(&route));
        }
        out
    }

    #[func]
    fn start_scan(&mut self) -> Dictionary {
        self.transport.permission_granted = true;
        self.trainer_fsm.apply(TrainerEvent::StartScan);
        trainer_state_to_dict(&self.trainer_fsm)
    }

    #[func]
    fn simulate_permission_denied(&mut self) -> Dictionary {
        self.transport.permission_granted = false;
        self.trainer_fsm.apply(TrainerEvent::PermissionDenied);
        trainer_state_to_dict(&self.trainer_fsm)
    }

    #[func]
    fn simulate_scan_timeout(&mut self) -> Dictionary {
        self.trainer_fsm.apply(TrainerEvent::StartScan);
        self.trainer_fsm.apply(TrainerEvent::ScanTimedOut);
        trainer_state_to_dict(&self.trainer_fsm)
    }

    #[func]
    fn simulate_discover_devices(&mut self) -> Array<Dictionary> {
        self.transport.permission_granted = true;
        self.trainer_fsm.apply(TrainerEvent::StartScan);
        let mut out = Array::<Dictionary>::new();
        if let Ok(devices) = self.transport.start_scan() {
            for dev in devices {
                out.push(&device_to_dict(&dev));
                self.trainer_fsm.apply(TrainerEvent::DeviceDiscovered(dev));
            }
        }
        out
    }

    #[func]
    fn select_trainer(&mut self, device_id: GString) -> Dictionary {
        let id = device_id.to_string();
        self.trainer_fsm
            .apply(TrainerEvent::SelectDevice(id.clone()));
        if let Ok(dev) = self.transport.connect(&id) {
            self.trainer_fsm
                .apply(TrainerEvent::ConnectionEstablished(dev));
        } else {
            self.trainer_fsm.apply(TrainerEvent::ConnectionDropped);
        }
        trainer_state_to_dict(&self.trainer_fsm)
    }

    #[func]
    fn enable_demo_mode(&mut self) -> Dictionary {
        self.transport.disconnect();
        self.trainer_fsm.apply(TrainerEvent::EnableDemoMode);
        trainer_state_to_dict(&self.trainer_fsm)
    }

    #[func]
    fn disconnect_trainer(&mut self) -> Dictionary {
        self.transport.disconnect();
        self.trainer_fsm.apply(TrainerEvent::Disconnect);
        trainer_state_to_dict(&self.trainer_fsm)
    }

    #[func]
    fn get_trainer_state(&self) -> Dictionary {
        trainer_state_to_dict(&self.trainer_fsm)
    }
}

#[derive(GodotClass)]
#[class(init)]
struct SolRideCoreInitializer {}

#[gdextension]
unsafe impl ExtensionLibrary for SolRideCoreInitializer {}
