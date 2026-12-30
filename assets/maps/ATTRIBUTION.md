# Raw Map Data Attribution & Provenance

All raw geospatial source files live under `assets/maps/` and are tracked via Git LFS rules in `.gitattributes`. Run `moon run map-pipeline:check-raw` to verify both files before extracting route sectors.

## 1. OpenStreetMap — Road Centerlines (`islas-baleares-261225.osm.pbf`)

- **Source:** OpenStreetMap contributors (Balearic Islands extract, Geofabrik snapshot `261225`)
- **Approximate Size:** ~47.2 MB
- **License:** Open Database License (ODbL) 1.0 — <https://opendatacommons.org/licenses/odbl/1-0/>
- **Required Notice (display in app / credits):**
  > © OpenStreetMap contributors. Road geometry derived from OpenStreetMap data, available under the Open Database License (ODbL) 1.0.
- **Share-Alike Note:** If modified OSM databases or extracted road networks are publicly redistributed, derivative database rights must remain under ODbL 1.0.

## 2. Copernicus DEM GLO-30 — Elevation (`output_hh.tif`)

- **Source:** European Space Agency (ESA) Copernicus DEM Global 30m (GLO-30), exported as GeoTIFF (`EPSG:4326`, Mallorca bounding box)
- **Approximate Size:** ~21.6 MB
- **License:** Copernicus DEM Free, Full and Open Data Policy
- **Required Notice (display in app / credits):**
  > Contains modified Copernicus Sentinel / Copernicus DEM data [2026]. Produced using Copernicus WorldDEM-30 © DLR e.V. 2010–2014 and © Airbus Defence and Space GmbH 2014–2018 provided under COPERNICUS by the European Union and ESA; all rights reserved.

## Expected Verification Bounds (Mallorca)

| Check | Expected Value |
| --- | --- |
| CRS | `EPSG:4326` (WGS84 geographic) |
| Longitude bounds overlap | `2.2°E` to `3.6°E` |
| Latitude bounds overlap | `39.1°N` to `40.1°N` |
| Elevation range | `-50 m` to `1,600 m` (Puig Major peak ≈ `1,445 m`) |

## Optional Git LFS Migration Note

If an existing clone stored `assets/maps/*.osm.pbf` or `assets/maps/*.tif` as regular Git blobs before `.gitattributes` was added, you can migrate history on a synced workstation with:

```bash
git lfs install
git lfs migrate import --include="assets/maps/*.osm.pbf,assets/maps/*.tif"
git push --force-with-lease
```
