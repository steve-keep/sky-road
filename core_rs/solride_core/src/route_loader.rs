//! Stubbed Mallorca route catalog behind the `solride_core::route_loader` contract.
//!
//! Sprint 2 serves deterministic route metadata, embedded Climb Segments, and downsampled
//! elevation profiles (~20–40 points) per route. Sprint 3 will swap in real 1 km `.bin`
//! route chunks emitted by `solride_map_cli` behind this same module boundary.

pub const OSM_ATTRIBUTION: &str = "© OpenStreetMap contributors (ODbL) · Copernicus DEM GLO-30";
pub const DATA_SOURCE_STUB: &str = "stub";
pub const DATA_SOURCE_REAL: &str = "real";

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Difficulty {
    Easy,
    Moderate,
    Hard,
    Epic,
}

impl Difficulty {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::Easy => "Easy",
            Self::Moderate => "Moderate",
            Self::Hard => "Hard",
            Self::Epic => "Epic",
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct RouteSegment {
    pub id: String,
    pub route_id: String,
    pub name: String,
    pub start_dist_m: f32,
    pub end_dist_m: f32,
    pub elevation_gain_m: f32,
    pub avg_grade_pct: f32,
}

#[derive(Debug, Clone, PartialEq)]
pub struct ElevationPoint {
    pub dist_m: f32,
    pub elevation_m: f32,
    pub grade_pct: f32,
}

#[derive(Debug, Clone, PartialEq)]
pub struct RouteMeta {
    pub id: String,
    pub name: String,
    pub distance_m: f32,
    pub elevation_gain_m: f32,
    pub avg_grade_pct: f32,
    pub max_grade_pct: f32,
    pub difficulty: Difficulty,
    pub asset_bundle_path: String,
    pub osm_attribution: String,
    pub data_source: String,
    pub segments: Vec<RouteSegment>,
    pub elevation_profile: Vec<ElevationPoint>,
}

fn build_profile(distance_m: f32, elevations: &[f32]) -> Vec<ElevationPoint> {
    if elevations.is_empty() {
        return Vec::new();
    }
    let last_idx = elevations.len().saturating_sub(1);
    let step_m = if last_idx > 0 {
        distance_m / last_idx as f32
    } else {
        0.0
    };

    elevations
        .iter()
        .enumerate()
        .map(|(i, &elev_m)| {
            let grade_pct = if i == 0 || step_m <= 0.0 {
                0.0
            } else {
                let delta_m = elev_m - elevations[i - 1];
                ((delta_m / step_m) * 1000.0).round() / 10.0
            };
            ElevationPoint {
                dist_m: (i as f32 * step_m).round(),
                elevation_m: elev_m,
                grade_pct,
            }
        })
        .collect()
}

fn coastal_intro() -> RouteMeta {
    let distance_m = 14_200.0;
    let elevations: [f32; 25] = [
        12.0, 15.0, 21.0, 28.0, 32.0, 27.0, 22.0, 24.0, 30.0, 41.0, 52.0, 48.0, 39.0, 34.0, 29.0,
        33.0, 42.0, 55.0, 61.0, 54.0, 40.0, 28.0, 20.0, 16.0, 12.0,
    ];
    RouteMeta {
        id: "coastal_intro".to_string(),
        name: "Coastal Intro Loop".to_string(),
        distance_m,
        elevation_gain_m: 145.0,
        avg_grade_pct: 1.8,
        max_grade_pct: 4.5,
        difficulty: Difficulty::Easy,
        asset_bundle_path: "res://routes/coastal_intro.bin".to_string(),
        osm_attribution: OSM_ATTRIBUTION.to_string(),
        data_source: DATA_SOURCE_STUB.to_string(),
        segments: vec![RouteSegment {
            id: "coastal_intro_headland".to_string(),
            route_id: "coastal_intro".to_string(),
            name: "Cala Blava Rise".to_string(),
            start_dist_m: 4_800.0,
            end_dist_m: 6_200.0,
            elevation_gain_m: 42.0,
            avg_grade_pct: 3.0,
        }],
        elevation_profile: build_profile(distance_m, &elevations),
    }
}

fn coll_de_soller() -> RouteMeta {
    let distance_m = 21_400.0;
    let elevations: [f32; 26] = [
        120.0, 134.0, 155.0, 182.0, 214.0, 250.0, 292.0, 336.0, 381.0, 428.0, 472.0, 496.0, 488.0,
        452.0, 408.0, 360.0, 315.0, 272.0, 232.0, 198.0, 170.0, 152.0, 140.0, 131.0, 125.0, 120.0,
    ];
    RouteMeta {
        id: "coll_de_soller".to_string(),
        name: "Coll de Sóller".to_string(),
        distance_m,
        elevation_gain_m: 510.0,
        avg_grade_pct: 5.1,
        max_grade_pct: 7.4,
        difficulty: Difficulty::Moderate,
        asset_bundle_path: "res://routes/coll_de_soller.bin".to_string(),
        osm_attribution: OSM_ATTRIBUTION.to_string(),
        data_source: DATA_SOURCE_STUB.to_string(),
        segments: vec![RouteSegment {
            id: "coll_de_soller_south".to_string(),
            route_id: "coll_de_soller".to_string(),
            name: "Sóller South Hairpins".to_string(),
            start_dist_m: 2_500.0,
            end_dist_m: 8_800.0,
            elevation_gain_m: 318.0,
            avg_grade_pct: 5.0,
        }],
        elevation_profile: build_profile(distance_m, &elevations),
    }
}

fn cap_de_formentor() -> RouteMeta {
    let distance_m = 36_800.0;
    let elevations: [f32; 28] = [
        10.0, 28.0, 72.0, 130.0, 196.0, 215.0, 178.0, 122.0, 88.0, 118.0, 165.0, 210.0, 174.0,
        118.0, 96.0, 140.0, 198.0, 245.0, 212.0, 160.0, 110.0, 78.0, 124.0, 182.0, 224.0, 218.0,
        214.0, 210.0,
    ];
    RouteMeta {
        id: "cap_de_formentor".to_string(),
        name: "Cap de Formentor".to_string(),
        distance_m,
        elevation_gain_m: 960.0,
        avg_grade_pct: 4.8,
        max_grade_pct: 9.2,
        difficulty: Difficulty::Hard,
        asset_bundle_path: "res://routes/cap_de_formentor.bin".to_string(),
        osm_attribution: OSM_ATTRIBUTION.to_string(),
        data_source: DATA_SOURCE_STUB.to_string(),
        segments: vec![
            RouteSegment {
                id: "formentor_mirador_climb".to_string(),
                route_id: "cap_de_formentor".to_string(),
                name: "Mirador d'Es Colomer".to_string(),
                start_dist_m: 1_200.0,
                end_dist_m: 6_500.0,
                elevation_gain_m: 205.0,
                avg_grade_pct: 5.4,
            },
            RouteSegment {
                id: "formentor_lighthouse_kick".to_string(),
                route_id: "cap_de_formentor".to_string(),
                name: "Lighthouse Pitch".to_string(),
                start_dist_m: 31_000.0,
                end_dist_m: 35_400.0,
                elevation_gain_m: 186.0,
                avg_grade_pct: 5.9,
            },
        ],
        elevation_profile: build_profile(distance_m, &elevations),
    }
}

fn sa_calobra() -> RouteMeta {
    let distance_m = 28_400.0;
    let elevations: [f32; 30] = [
        8.0, 16.0, 40.0, 78.0, 122.0, 168.0, 218.0, 266.0, 315.0, 362.0, 412.0, 458.0, 505.0,
        552.0, 600.0, 646.0, 682.0, 678.0, 634.0, 578.0, 524.0, 470.0, 428.0, 396.0, 372.0, 354.0,
        340.0, 332.0, 326.0, 322.0,
    ];
    RouteMeta {
        id: "sa_calobra".to_string(),
        name: "Sa Calobra".to_string(),
        distance_m,
        elevation_gain_m: 980.0,
        avg_grade_pct: 7.1,
        max_grade_pct: 11.8,
        difficulty: Difficulty::Epic,
        asset_bundle_path: "res://routes/sa_calobra.bin".to_string(),
        osm_attribution: OSM_ATTRIBUTION.to_string(),
        data_source: DATA_SOURCE_STUB.to_string(),
        segments: vec![
            RouteSegment {
                id: "sa_calobra_main_climb".to_string(),
                route_id: "sa_calobra".to_string(),
                name: "Coll dels Reis".to_string(),
                start_dist_m: 1_500.0,
                end_dist_m: 11_000.0,
                elevation_gain_m: 672.0,
                avg_grade_pct: 7.1,
            },
            RouteSegment {
                id: "sa_calobra_knot_climb".to_string(),
                route_id: "sa_calobra".to_string(),
                name: "Nus de sa Corbata".to_string(),
                start_dist_m: 8_200.0,
                end_dist_m: 11_000.0,
                elevation_gain_m: 230.0,
                avg_grade_pct: 8.2,
            },
        ],
        elevation_profile: build_profile(distance_m, &elevations),
    }
}

/// Returns all 4 bundled Mallorca MVP routes with stubbed metadata and elevation previews.
pub fn list_routes() -> Vec<RouteMeta> {
    vec![
        coastal_intro(),
        coll_de_soller(),
        cap_de_formentor(),
        sa_calobra(),
    ]
}

/// Finds a route by its stable catalog identifier (e.g., `"sa_calobra"`).
pub fn find_route(id: &str) -> Option<RouteMeta> {
    list_routes().into_iter().find(|route| route.id == id)
}

/// Applies a generated `route_meta.json` payload to a catalog route entry,
/// replacing stub metrics and elevation profile while clamping/pruning out-of-range segments.
pub fn apply_route_meta_json(route: &mut RouteMeta, json: &str) -> Result<(), String> {
    let parsed = parse_route_meta_json(json)?;
    if let Some(meta_id) = parsed
        .id
        .as_deref()
        .filter(|id| !id.is_empty() && *id != route.id)
    {
        return Err(format!(
            "route_meta.json id '{meta_id}' does not match route '{}'",
            route.id
        ));
    }
    if !parsed.distance_m.is_finite() || parsed.distance_m <= 0.0 {
        return Err("route_meta.json distance_m must be finite and > 0".to_string());
    }
    if !parsed.elevation_gain_m.is_finite() || parsed.elevation_gain_m < 0.0 {
        return Err("route_meta.json elevation_gain_m must be finite and >= 0".to_string());
    }
    if !parsed.avg_grade_pct.is_finite() || !parsed.max_grade_pct.is_finite() {
        return Err("route_meta.json grade fields must be finite".to_string());
    }
    if parsed.elevation_profile.len() < 2 {
        return Err("route_meta.json elevation_profile must contain at least 2 points".to_string());
    }

    route.distance_m = parsed.distance_m;
    route.elevation_gain_m = parsed.elevation_gain_m;
    route.avg_grade_pct = parsed.avg_grade_pct;
    route.max_grade_pct = parsed.max_grade_pct.max(parsed.avg_grade_pct);
    route.elevation_profile = parsed.elevation_profile;
    route.data_source = DATA_SOURCE_REAL.to_string();

    let max_dist = route.distance_m;
    route.segments.retain_mut(|seg| {
        if seg.start_dist_m >= max_dist {
            return false;
        }
        if seg.end_dist_m > max_dist {
            seg.end_dist_m = max_dist;
        }
        seg.end_dist_m > seg.start_dist_m
    });
    Ok(())
}

struct ParsedRouteMeta {
    id: Option<String>,
    distance_m: f32,
    elevation_gain_m: f32,
    avg_grade_pct: f32,
    max_grade_pct: f32,
    elevation_profile: Vec<ElevationPoint>,
}

struct JsonScanner<'a> {
    bytes: &'a [u8],
    pos: usize,
}

impl<'a> JsonScanner<'a> {
    fn new(input: &'a str) -> Self {
        Self {
            bytes: input.as_bytes(),
            pos: 0,
        }
    }

    fn skip_ws(&mut self) {
        while let Some(&b) = self.bytes.get(self.pos) {
            if matches!(b, b' ' | b'\t' | b'\r' | b'\n') {
                self.pos += 1;
            } else {
                break;
            }
        }
    }

    fn peek(&mut self) -> Option<u8> {
        self.skip_ws();
        self.bytes.get(self.pos).copied()
    }

    fn expect_byte(&mut self, expected: u8) -> Result<(), String> {
        self.skip_ws();
        match self.bytes.get(self.pos) {
            Some(&b) if b == expected => {
                self.pos += 1;
                Ok(())
            }
            Some(&b) => Err(format!(
                "Expected '{}' at byte {}, got '{}'",
                expected as char, self.pos, b as char
            )),
            None => Err(format!("Unexpected EOF expecting '{}'", expected as char)),
        }
    }

    fn parse_string(&mut self) -> Result<String, String> {
        self.expect_byte(b'"')?;
        let mut out = String::new();
        while let Some(&b) = self.bytes.get(self.pos) {
            self.pos += 1;
            match b {
                b'"' => return Ok(out),
                b'\\' => {
                    let esc = *self
                        .bytes
                        .get(self.pos)
                        .ok_or_else(|| "Truncated JSON string escape".to_string())?;
                    self.pos += 1;
                    match esc {
                        b'"' => out.push('"'),
                        b'\\' => out.push('\\'),
                        b'/' => out.push('/'),
                        b'n' => out.push('\n'),
                        b'r' => out.push('\r'),
                        b't' => out.push('\t'),
                        _ => return Err("Unsupported JSON string escape".to_string()),
                    }
                }
                _ => out.push(b as char),
            }
        }
        Err("Unterminated JSON string".to_string())
    }

    fn parse_f32(&mut self) -> Result<f32, String> {
        self.skip_ws();
        let start = self.pos;
        while let Some(&b) = self.bytes.get(self.pos) {
            if b.is_ascii_digit() || matches!(b, b'-' | b'+' | b'.' | b'e' | b'E') {
                self.pos += 1;
            } else {
                break;
            }
        }
        if self.pos == start {
            return Err(format!("Expected JSON number at byte {}", self.pos));
        }
        let s = std::str::from_utf8(&self.bytes[start..self.pos])
            .map_err(|_| "Invalid UTF-8 in JSON number".to_string())?;
        s.parse::<f32>()
            .map_err(|_| format!("Invalid float '{s}' in route_meta.json"))
    }

    fn skip_value(&mut self) -> Result<(), String> {
        match self.peek() {
            Some(b'"') => {
                let _ = self.parse_string()?;
                Ok(())
            }
            Some(b'{') => {
                self.expect_byte(b'{')?;
                if self.peek() == Some(b'}') {
                    self.pos += 1;
                    return Ok(());
                }
                loop {
                    let _ = self.parse_string()?;
                    self.expect_byte(b':')?;
                    self.skip_value()?;
                    match self.peek() {
                        Some(b',') => self.pos += 1,
                        Some(b'}') => {
                            self.pos += 1;
                            return Ok(());
                        }
                        _ => return Err("Expected ',' or '}' in JSON object".to_string()),
                    }
                }
            }
            Some(b'[') => {
                self.expect_byte(b'[')?;
                if self.peek() == Some(b']') {
                    self.pos += 1;
                    return Ok(());
                }
                loop {
                    self.skip_value()?;
                    match self.peek() {
                        Some(b',') => self.pos += 1,
                        Some(b']') => {
                            self.pos += 1;
                            return Ok(());
                        }
                        _ => return Err("Expected ',' or ']' in JSON array".to_string()),
                    }
                }
            }
            Some(b't') => self.expect_literal(b"true"),
            Some(b'f') => self.expect_literal(b"false"),
            Some(b'n') => self.expect_literal(b"null"),
            Some(b) if b.is_ascii_digit() || b == b'-' => {
                let _ = self.parse_f32()?;
                Ok(())
            }
            _ => Err(format!("Unexpected token at byte {}", self.pos)),
        }
    }

    fn expect_literal(&mut self, lit: &[u8]) -> Result<(), String> {
        self.skip_ws();
        let end = self.pos + lit.len();
        if self.bytes.get(self.pos..end) == Some(lit) {
            self.pos = end;
            Ok(())
        } else {
            Err("Invalid JSON literal".to_string())
        }
    }
}

fn parse_elevation_profile_array(sc: &mut JsonScanner<'_>) -> Result<Vec<ElevationPoint>, String> {
    sc.expect_byte(b'[')?;
    let mut points = Vec::new();
    if sc.peek() == Some(b']') {
        sc.pos += 1;
        return Ok(points);
    }
    loop {
        sc.expect_byte(b'{')?;
        let mut dist_m: Option<f32> = None;
        let mut elevation_m: Option<f32> = None;
        let mut grade_pct: Option<f32> = None;
        if sc.peek() != Some(b'}') {
            loop {
                let key = sc.parse_string()?;
                sc.expect_byte(b':')?;
                match key.as_str() {
                    "dist_m" => dist_m = Some(sc.parse_f32()?),
                    "elevation_m" => elevation_m = Some(sc.parse_f32()?),
                    "grade_pct" => grade_pct = Some(sc.parse_f32()?),
                    _ => sc.skip_value()?,
                }
                match sc.peek() {
                    Some(b',') => sc.pos += 1,
                    Some(b'}') => break,
                    _ => return Err("Expected ',' or '}' in elevation_profile point".to_string()),
                }
            }
        }
        sc.expect_byte(b'}')?;
        let d = dist_m.ok_or_else(|| "Missing dist_m in elevation_profile point".to_string())?;
        let e = elevation_m
            .ok_or_else(|| "Missing elevation_m in elevation_profile point".to_string())?;
        let g = grade_pct.unwrap_or(0.0);
        if !d.is_finite() || !e.is_finite() || !g.is_finite() {
            return Err("Non-finite value in elevation_profile point".to_string());
        }
        points.push(ElevationPoint {
            dist_m: d,
            elevation_m: e,
            grade_pct: g,
        });
        match sc.peek() {
            Some(b',') => sc.pos += 1,
            Some(b']') => {
                sc.pos += 1;
                return Ok(points);
            }
            _ => return Err("Expected ',' or ']' in elevation_profile array".to_string()),
        }
    }
}

fn parse_route_meta_json(json: &str) -> Result<ParsedRouteMeta, String> {
    let mut sc = JsonScanner::new(json);
    sc.expect_byte(b'{')?;
    let mut id: Option<String> = None;
    let mut distance_m: Option<f32> = None;
    let mut elevation_gain_m: Option<f32> = None;
    let mut avg_grade_pct: Option<f32> = None;
    let mut max_grade_pct: Option<f32> = None;
    let mut elevation_profile: Option<Vec<ElevationPoint>> = None;

    if sc.peek() != Some(b'}') {
        loop {
            let key = sc.parse_string()?;
            sc.expect_byte(b':')?;
            match key.as_str() {
                "id" => id = Some(sc.parse_string()?),
                "distance_m" => distance_m = Some(sc.parse_f32()?),
                "elevation_gain_m" => elevation_gain_m = Some(sc.parse_f32()?),
                "avg_grade_pct" => avg_grade_pct = Some(sc.parse_f32()?),
                "max_grade_pct" => max_grade_pct = Some(sc.parse_f32()?),
                "elevation_profile" => {
                    elevation_profile = Some(parse_elevation_profile_array(&mut sc)?)
                }
                _ => sc.skip_value()?,
            }
            match sc.peek() {
                Some(b',') => sc.pos += 1,
                Some(b'}') => break,
                _ => return Err("Expected ',' or '}' in route_meta.json".to_string()),
            }
        }
    }
    sc.expect_byte(b'}')?;
    Ok(ParsedRouteMeta {
        id,
        distance_m: distance_m
            .ok_or_else(|| "Missing distance_m in route_meta.json".to_string())?,
        elevation_gain_m: elevation_gain_m
            .ok_or_else(|| "Missing elevation_gain_m in route_meta.json".to_string())?,
        avg_grade_pct: avg_grade_pct
            .ok_or_else(|| "Missing avg_grade_pct in route_meta.json".to_string())?,
        max_grade_pct: max_grade_pct
            .ok_or_else(|| "Missing max_grade_pct in route_meta.json".to_string())?,
        elevation_profile: elevation_profile
            .ok_or_else(|| "Missing elevation_profile in route_meta.json".to_string())?,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn list_routes_returns_all_four_mvp_routes() {
        let routes = list_routes();
        let ids: Vec<&str> = routes.iter().map(|r| r.id.as_str()).collect();
        assert_eq!(
            ids,
            vec![
                "coastal_intro",
                "coll_de_soller",
                "cap_de_formentor",
                "sa_calobra",
            ]
        );
    }

    #[test]
    fn every_route_has_valid_metadata_segments_and_profile() {
        for route in list_routes() {
            assert!(route.distance_m > 0.0, "distance for {}", route.id);
            assert!(
                route.elevation_gain_m > 0.0,
                "elevation gain for {}",
                route.id
            );
            assert!(
                route.max_grade_pct >= route.avg_grade_pct,
                "max >= avg grade for {}",
                route.id
            );
            assert!(
                route.osm_attribution.contains("OpenStreetMap"),
                "attribution for {}",
                route.id
            );
            assert!(!route.segments.is_empty(), "segments for {}", route.id);
            for seg in &route.segments {
                assert_eq!(seg.route_id, route.id);
                assert!(seg.start_dist_m >= 0.0);
                assert!(seg.end_dist_m > seg.start_dist_m);
                assert!(seg.end_dist_m <= route.distance_m);
            }
            let len = route.elevation_profile.len();
            assert!(
                (20..=40).contains(&len),
                "expected 20–40 profile points for {}, got {len}",
                route.id
            );
            assert_eq!(route.elevation_profile[0].dist_m, 0.0);
            assert_eq!(route.elevation_profile[len - 1].dist_m, route.distance_m);
        }
    }

    #[test]
    fn find_route_and_difficulty_labels() {
        let sa = find_route("sa_calobra").expect("sa_calobra should exist");
        assert_eq!(sa.difficulty.as_str(), "Epic");
        assert!(find_route("unknown_route").is_none());

        assert_eq!(Difficulty::Easy.as_str(), "Easy");
        assert_eq!(Difficulty::Moderate.as_str(), "Moderate");
        assert_eq!(Difficulty::Hard.as_str(), "Hard");
        assert_eq!(Difficulty::Epic.as_str(), "Epic");
    }

    #[test]
    fn build_profile_handles_empty_and_single_point() {
        assert!(build_profile(1000.0, &[]).is_empty());
        let single = build_profile(1000.0, &[42.0]);
        assert_eq!(single.len(), 1);
        assert_eq!(single[0].elevation_m, 42.0);
        assert_eq!(single[0].grade_pct, 0.0);
    }

    #[test]
    fn default_routes_report_stub_data_source() {
        for route in list_routes() {
            assert_eq!(route.data_source, DATA_SOURCE_STUB);
        }
    }

    #[test]
    fn apply_route_meta_json_overrides_metrics_profile_and_prunes_segments() {
        let mut route = find_route("coastal_intro").expect("coastal_intro exists");
        let meta_json = r#"{
  "schema_version": 1,
  "id": "coastal_intro",
  "data_source": "real",
  "waypoint_count": 890,
  "distance_m": 4443.5,
  "elevation_gain_m": 62.4,
  "elevation_loss_m": 48.1,
  "min_elevation_m": 11.2,
  "max_elevation_m": 38.7,
  "avg_grade_pct": 1.40,
  "max_grade_pct": 5.80,
  "elevation_profile": [
    {"dist_m": 0.0, "elevation_m": 12.0, "grade_pct": 0.0},
    {"dist_m": 2220.0, "elevation_m": 38.7, "grade_pct": 3.1},
    {"dist_m": 4443.5, "elevation_m": 18.5, "grade_pct": -1.8}
  ]
}"#;
        apply_route_meta_json(&mut route, meta_json).expect("valid override");
        assert_eq!(route.data_source, DATA_SOURCE_REAL);
        assert!((route.distance_m - 4443.5).abs() < 0.1);
        assert!((route.elevation_gain_m - 62.4).abs() < 0.1);
        assert!((route.avg_grade_pct - 1.4).abs() < 0.01);
        assert!((route.max_grade_pct - 5.8).abs() < 0.01);
        assert_eq!(route.elevation_profile.len(), 3);
        // Original stubbed segment starts at 4800m, beyond 4443.5m -> pruned cleanly.
        assert!(route.segments.is_empty());
    }

    #[test]
    fn apply_route_meta_json_clamps_overlapping_segment_and_rejects_bad_inputs() {
        let mut route = find_route("coll_de_soller").expect("coll_de_soller exists");
        let meta_json = r#"{
  "id": "coll_de_soller",
  "distance_m": 6000.0,
  "elevation_gain_m": 280.0,
  "avg_grade_pct": 4.7,
  "max_grade_pct": 9.1,
  "elevation_profile": [
    {"dist_m": 0.0, "elevation_m": 120.0, "grade_pct": 0.0},
    {"dist_m": 6000.0, "elevation_m": 400.0, "grade_pct": 4.7}
  ]
}"#;
        apply_route_meta_json(&mut route, meta_json).expect("valid override");
        assert_eq!(route.segments.len(), 1);
        assert!((route.segments[0].end_dist_m - 6000.0).abs() < 0.1);

        let wrong_id = meta_json.replace("coll_de_soller", "sa_calobra");
        assert!(apply_route_meta_json(&mut route, &wrong_id).is_err());
        assert!(apply_route_meta_json(&mut route, "not json").is_err());
        assert!(apply_route_meta_json(&mut route, r#"{"distance_m": 0.0}"#).is_err());
    }
}
