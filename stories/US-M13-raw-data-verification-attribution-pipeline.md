# US-M13: Raw Data Verification, Attribution & Pipeline Path Hygiene

**Status:** In Review  
**Epic:** Mallorca Vertical Slice  
**Area:** Map Pipeline / Licensing  
**Size:** M  

**As a** developer,  
**I want** verified raw Mallorca map files wired into a single source of truth with proper license attribution,  
**So that** `map-pipeline` runs reliably against `assets/maps/` and the project stays compliant with OpenStreetMap and Copernicus licensing.

### Acceptance Criteria
* `assets/maps/ATTRIBUTION.md` documents ODbL 1.0 attribution for OpenStreetMap (`islas-baleares-261225.osm.pbf`) and Copernicus DEM GLO-30 attribution (`output_hh.tif`).
* `assets/maps/output_hh.tif` is verified as a valid GeoTIFF (`EPSG:4326`, Mallorca bounding box, plausible min/max elevations up to ~1,400 m).
* A `moon` task (`map-pipeline:check-raw`) validates that both files exist and are non-empty before extraction runs.
* *(Optional Follow-Up Task)* Run `git lfs migrate` on a synced machine when convenient to convert the existing regular Git blobs in `assets/maps/` to proper Git LFS pointers.

### Notes
Raw data locations: `assets/maps/islas-baleares-261225.osm.pbf` (~47.2 MB) and `assets/maps/output_hh.tif` (~21.6 MB). Both are tracked via `.gitattributes` LFS declarations.
