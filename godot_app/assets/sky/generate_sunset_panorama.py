#!/usr/bin/env python3
"""Generate a seamless 2:1 equirectangular Mallorca sunset sky panorama PNG.

Uses only the Python standard library (math, struct, zlib) so it runs cleanly
in CI and headless containers with zero external dependencies.

Output defaults to `godot_app/assets/sky/mallorca_sunset_panorama.png` at
2048x1024 RGB (8-bit, dithered to avoid OLED sky banding).

Recommended Godot 4.3 import settings (auto-generated into *.import):
  compress/mode = 2          # VRAM Compressed (ETC2/ASTC)
  mipmaps/generate = false   # Avoids horizon seam bleeding on equirectangular skies
  process/hdr_clamp_exposure = false
"""

from __future__ import annotations

import argparse
import math
import pathlib
import struct
import zlib

# Must match DirectionalLight3D rotation_degrees = Vector3(-12.5, 64.0, 0.0) in ride_sector.gd
# (basis.z pointing toward the sun in Godot Y-up right-handed YXZ Euler coordinates).
SUN_DIR = (0.87749, 0.21644, 0.42798)

# Core palette synchronized with lookdev/mediterranean_coast_env.tres & ride_sector.gd fog.
ZENITH_RGB = (0.165, 0.231, 0.431)          # #2A3B6E
UPPER_SKY_RGB = (0.295, 0.392, 0.612)       # #4B649C
DUSK_ROSE_RGB = (0.715, 0.500, 0.520)       # #B68085
HORIZON_BASE_RGB = (0.922, 0.616, 0.408)    # #EB9D68 (exact fog_light_color match)
HORIZON_ANTI_RGB = (0.765, 0.548, 0.478)    # #C38C7A (cooler anti-solar dusk haze)
HORIZON_SUN_RGB = (1.000, 0.728, 0.478)     # #FFBA7A
GROUND_SEA_RGB = (0.082, 0.169, 0.298)      # #152B4C

SUN_CORE_RGB = (1.000, 0.960, 0.855)        # #FFF5DA
SUN_HALO_RGB = (1.000, 0.750, 0.495)        # #FFBF7E
CLOUD_SHADOW_RGB = (0.375, 0.348, 0.500)    # #605980
CLOUD_MID_RGB = (0.870, 0.715, 0.665)       # #DEB6AA
CLOUD_TOP_RGB = (1.000, 0.905, 0.820)       # #FFE7D1
CLOUD_RIM_RGB = (1.000, 0.820, 0.600)       # #FFD199


def clamp01(x: float) -> float:
    return 0.0 if x <= 0.0 else (1.0 if x >= 1.0 else x)


def smoothstep(e0: float, e1: float, x: float) -> float:
    t = clamp01((x - e0) / (e1 - e0))
    return t * t * (3.0 - 2.0 * t)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def lerp3(a: tuple[float, float, float], b: tuple[float, float, float], t: float) -> tuple[float, float, float]:
    return (
        a[0] + (b[0] - a[0]) * t,
        a[1] + (b[1] - a[1]) * t,
        a[2] + (b[2] - a[2]) * t,
    )


def normalize3(v: tuple[float, float, float]) -> tuple[float, float, float]:
    mag = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
    if mag < 1e-9:
        return (0.0, 1.0, 0.0)
    return (v[0] / mag, v[1] / mag, v[2] / mag)


def hash3(ix: int, iy: int, iz: int) -> float:
    n = (ix * 374761393 + iy * 668265263 + iz * 2147483647) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n ^= n >> 16
    return (n & 0xFFFFFF) / 16777215.0


def value_noise3(x: float, y: float, z: float) -> float:
    ix = math.floor(x)
    iy = math.floor(y)
    iz = math.floor(z)
    fx = x - ix
    fy = y - iy
    fz = z - iz
    ux = fx * fx * (3.0 - 2.0 * fx)
    uy = fy * fy * (3.0 - 2.0 * fy)
    uz = fz * fz * (3.0 - 2.0 * fz)

    n000 = hash3(ix, iy, iz)
    n100 = hash3(ix + 1, iy, iz)
    n010 = hash3(ix, iy + 1, iz)
    n110 = hash3(ix + 1, iy + 1, iz)
    n001 = hash3(ix, iy, iz + 1)
    n101 = hash3(ix + 1, iy, iz + 1)
    n011 = hash3(ix, iy + 1, iz + 1)
    n111 = hash3(ix + 1, iy + 1, iz + 1)

    nx00 = n000 + (n100 - n000) * ux
    nx10 = n010 + (n110 - n010) * ux
    nx01 = n001 + (n101 - n001) * ux
    nx11 = n011 + (n111 - n011) * ux
    nxy0 = nx00 + (nx10 - nx00) * uy
    nxy1 = nx01 + (nx11 - nx01) * uy
    return nxy0 + (nxy1 - nxy0) * uz


def fbm3(x: float, y: float, z: float, octaves: int) -> float:
    val = 0.0
    amp = 0.5
    freq = 1.0
    norm = 0.0
    for _ in range(octaves):
        val += amp * value_noise3(x * freq, y * freq, z * freq)
        norm += amp
        freq *= 2.03
        amp *= 0.5
    return val / norm


def cloud_density_at(dx: float, dy: float, dz: float) -> float:
    if dy <= 0.035:
        return 0.0
    # Project gently onto a curved atmospheric shell so puffs stay organic with no flat plane streaking.
    proj_y = dy + 0.14
    sx = dx / proj_y
    sz = dz / proj_y
    # Clamp radial stretch smoothly for low grazing angles so clouds remain rounded near the horizon.
    r_sq = sx * sx + sz * sz
    scale = 1.0 / math.sqrt(1.0 + r_sq * 0.085)
    wx = sx * scale * 0.62
    wz = sz * scale * 0.62

    # Mild domain warp for organic Mediterranean cumulus silhouettes.
    warp_x = (fbm3(wx * 0.8 + 4.1, dy * 2.2, wz * 0.8 - 2.3, 2) - 0.5) * 0.85
    warp_z = (fbm3(wx * 0.8 - 3.7, dy * 2.2 + 5.0, wz * 0.8 + 1.9, 2) - 0.5) * 0.85
    n_main = fbm3(wx + warp_x + 1.7, dy * 3.1 + 0.6, wz + warp_z - 0.9, 5)
    n_detail = fbm3((wx + warp_x) * 2.2 - 6.1, dy * 4.5, (wz + warp_z) * 2.2 + 3.2, 3)
    shape = n_main * 0.80 + n_detail * 0.20

    # Fade in smoothly above the sea line and taper overhead so zenith stays open cobalt.
    band_low = smoothstep(0.045, 0.19, dy)
    band_high = 1.0 - smoothstep(0.54, 0.92, dy) * 0.56
    density = smoothstep(0.45, 0.73, shape) * band_low * band_high
    return clamp01(density)


def cirrus_density_at(dx: float, dy: float, dz: float) -> float:
    if dy <= 0.11:
        return 0.0
    proj_y = dy + 0.22
    sx = dx / proj_y
    sz = dz / proj_y
    r_sq = sx * sx + sz * sz
    scale = 1.0 / math.sqrt(1.0 + r_sq * 0.06)
    cx = sx * scale * 0.52 + 8.3
    cz = sz * scale * 1.45 - 4.7
    wisp = fbm3(cx, dy * 1.4, cz, 4)
    wisp2 = fbm3(cx * 1.8 - 2.1, dy * 2.0 + 3.3, cz * 0.65 + 1.4, 3)
    band = smoothstep(0.11, 0.30, dy) * (1.0 - smoothstep(0.68, 0.98, dy) * 0.45)
    return clamp01(smoothstep(0.57, 0.83, wisp * 0.68 + wisp2 * 0.32) * band * 0.48)


def build_cloud_lattice(lw: int, lh: int, sun: tuple[float, float, float]) -> tuple[list[float], list[float], list[float]]:
    """Precompute cumulus density, sunlit directional derivative, and cirrus density on a 2:1 lattice."""
    cumulus = [0.0] * (lw * lh)
    sunlit = [0.0] * (lw * lh)
    cirrus = [0.0] * (lw * lh)
    eps = 0.055
    sx, sy, sz = sun

    for j in range(lh):
        v = (j + 0.5) / lh
        lat = (0.5 - v) * math.pi
        cos_lat = math.cos(lat)
        dy = math.sin(lat)
        if dy <= 0.03:
            continue
        row = j * lw
        for i in range(lw):
            u = (i + 0.5) / lw
            lon = (u - 0.5) * (2.0 * math.pi)
            dx = math.sin(lon) * cos_lat
            dz = -math.cos(lon) * cos_lat
            d0 = cloud_density_at(dx, dy, dz)
            cumulus[row + i] = d0
            if d0 > 0.002:
                # Sample slightly toward the sun for believable cloud self-shadowing & lit rims.
                tx, ty, tz = normalize3((dx + sx * eps, dy + sy * eps, dz + sz * eps))
                d_sun = cloud_density_at(tx, ty, tz)
                sunlit[row + i] = clamp01(0.56 + (d0 - d_sun) * 2.55)
            cirrus[row + i] = cirrus_density_at(dx, dy, dz)
    return cumulus, sunlit, cirrus


def sample_lattice_bilinear(buf: list[float], lw: int, lh: int, u: float, v: float) -> float:
    fx = u * lw - 0.5
    fy = v * lh - 0.5
    x0 = math.floor(fx)
    y0 = math.floor(fy)
    tx = fx - x0
    ty = fy - y0
    ix0 = x0 % lw
    ix1 = (x0 + 1) % lw
    iy0 = max(0, min(lh - 1, y0))
    iy1 = max(0, min(lh - 1, y0 + 1))

    r0 = iy0 * lw
    r1 = iy1 * lw
    top = buf[r0 + ix0] + (buf[r0 + ix1] - buf[r0 + ix0]) * tx
    bot = buf[r1 + ix0] + (buf[r1 + ix1] - buf[r1 + ix0]) * tx
    return top + (bot - top) * ty


def write_png_rgb(path: pathlib.Path, width: int, height: int, data: bytes) -> None:
    def chunk(ctype: bytes, payload: bytes) -> bytes:
        crc = zlib.crc32(ctype + payload) & 0xFFFFFFFF
        return struct.pack(">I", len(payload)) + ctype + payload + struct.pack(">I", crc)

    raw_rows = bytearray()
    stride = width * 3
    for y in range(height):
        raw_rows.append(0)  # Filter type 0 (None)
        raw_rows.extend(data[y * stride : (y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    idat = zlib.compress(bytes(raw_rows), level=9)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def dither_offset(x: int, y: int) -> float:
    # Fast deterministic interleaved gradient noise to prevent 8-bit sky banding on OLED.
    val = (52.9829189 * ((0.06711056 * x + 0.00583715 * y) % 1.0)) % 1.0
    return (val - 0.5) * 1.35


def generate_panorama(width: int, height: int, out_path: pathlib.Path) -> None:
    sun = normalize3(SUN_DIR)
    sx, sy, sz = sun
    sun_horiz = normalize3((sx, 0.0, sz))

    lw = max(128, width // 4)
    lh = max(64, height // 4)
    cumulus, sunlit, cirrus = build_cloud_lattice(lw, lh, sun)

    out = bytearray(width * height * 3)
    idx = 0

    for y in range(height):
        v = (y + 0.5) / height
        lat = (0.5 - v) * math.pi
        cos_lat = math.cos(lat)
        dy = math.sin(lat)
        abs_dy = abs(dy)

        # Vertical base gradient terms (precomputed per scanline).
        if dy >= 0.0:
            t_low = smoothstep(0.0, 0.16, dy)
            t_mid = smoothstep(0.10, 0.42, dy)
            t_top = smoothstep(0.32, 0.92, dy)
            horizon_band = pow(max(1.0 - abs_dy, 0.0), 3.1)
        else:
            t_low = 0.0
            t_mid = 0.0
            t_top = 0.0
            horizon_band = pow(max(1.0 - abs_dy, 0.0), 2.4)

        for x in range(width):
            u = (x + 0.5) / width
            lon = (u - 0.5) * (2.0 * math.pi)
            dx = math.sin(lon) * cos_lat
            dz = -math.cos(lon) * cos_lat

            sun_dot = dx * sx + dy * sy + dz * sz
            az_dot = dx * sun_horiz[0] + dz * sun_horiz[2]
            az_warm = pow(max(az_dot * 0.5 + 0.5, 0.0), 2.6)
            az_tight = pow(max(az_dot * 0.5 + 0.5, 0.0), 8.0)

            # Shared continuous horizon glow (identical limit from both dy -> 0+ and dy -> 0-).
            horizon_col = lerp3(HORIZON_ANTI_RGB, HORIZON_BASE_RGB, 0.38 + 0.62 * az_warm)
            horizon_col = lerp3(horizon_col, HORIZON_SUN_RGB, az_tight * 0.68)
            sun_horizon_dot = max(sx * dx + sz * dz, 0.0)
            h_glow = pow(sun_horizon_dot, 5.0) * 0.22 + pow(sun_horizon_dot, 22.0) * 0.24
            horizon_col = (
                clamp01(horizon_col[0] + SUN_HALO_RGB[0] * h_glow),
                clamp01(horizon_col[1] + SUN_HALO_RGB[1] * h_glow),
                clamp01(horizon_col[2] + SUN_HALO_RGB[2] * h_glow),
            )

            if dy >= 0.0:
                col = lerp3(horizon_col, DUSK_ROSE_RGB, t_low * 0.72)
                col = lerp3(col, UPPER_SKY_RGB, t_mid)
                col = lerp3(col, ZENITH_RGB, t_top)
                # Upper-sky Mie scattering fades cleanly to zero at dy=0 so there is zero seam under the sun.
                above_fade = smoothstep(0.0, 0.065, dy)
                mie = (pow(max(sun_dot, 0.0), 5.0) * 0.30 + pow(max(sun_dot, 0.0), 24.0) * 0.28) * above_fade
                col = (
                    col[0] + SUN_HALO_RGB[0] * mie * (0.55 + 0.45 * horizon_band),
                    col[1] + SUN_HALO_RGB[1] * mie * (0.55 + 0.45 * horizon_band),
                    col[2] + SUN_HALO_RGB[2] * mie * (0.55 + 0.45 * horizon_band),
                )

                # Soft high-altitude wispy cirrus.
                cir = sample_lattice_bilinear(cirrus, lw, lh, u, v)
                if cir > 0.002:
                    cir_col = lerp3(CLOUD_MID_RGB, CLOUD_RIM_RGB, clamp01(0.35 + az_warm * 0.65))
                    col = lerp3(col, cir_col, cir * 0.52)

                # Volumetric cumulus clouds with self-shadowed undersides & sunlit peach-gold rims.
                cd = sample_lattice_bilinear(cumulus, lw, lh, u, v)
                if cd > 0.002:
                    lit = sample_lattice_bilinear(sunlit, lw, lh, u, v)
                    edge_rim = clamp01((1.0 - cd) * 0.85 + pow(max(sun_dot, 0.0), 3.0) * 0.55)
                    c_col = lerp3(CLOUD_SHADOW_RGB, CLOUD_MID_RGB, smoothstep(0.18, 0.72, lit))
                    c_col = lerp3(c_col, CLOUD_TOP_RGB, smoothstep(0.55, 0.94, lit))
                    c_col = lerp3(c_col, CLOUD_RIM_RGB, smoothstep(0.30, 0.95, edge_rim) * (0.32 + 0.52 * az_warm))
                    # Gently blend distant low-elevation clouds into warm sunset atmospheric haze.
                    haze = pow(max(1.0 - dy, 0.0), 5.0) * 0.50
                    c_col = lerp3(c_col, horizon_col, haze)
                    col = lerp3(col, c_col, clamp01(pow(cd, 0.76) * 0.92))

                # Crisp sunset sun disc occluded naturally by thick clouds.
                sun_occ = clamp01(cd * 1.15)
                vis = (1.0 - sun_occ * 0.82) * smoothstep(0.0, 0.035, dy)
                disc = smoothstep(0.99915, 0.99972, sun_dot)
                corona = pow(max(sun_dot, 0.0), 160.0) * 0.60
                col = (
                    col[0] + (SUN_CORE_RGB[0] * disc * 1.16 + SUN_HALO_RGB[0] * corona) * vis,
                    col[1] + (SUN_CORE_RGB[1] * disc * 1.10 + SUN_HALO_RGB[1] * corona) * vis,
                    col[2] + (SUN_CORE_RGB[2] * disc * 1.02 + SUN_HALO_RGB[2] * corona) * vis,
                )
            else:
                # Seamless lower hemisphere starting at exact horizon_col (dir.y == 0) into twilight sea.
                g_t = smoothstep(0.0, 0.36, -dy)
                col = lerp3(horizon_col, GROUND_SEA_RGB, g_t)
                glitter = pow(sun_horizon_dot, 14.0) * g_t * (1.0 - smoothstep(0.04, 0.38, -dy)) * 0.16
                col = (
                    col[0] + SUN_HALO_RGB[0] * glitter,
                    col[1] + SUN_HALO_RGB[1] * glitter,
                    col[2] + SUN_HALO_RGB[2] * glitter,
                )

            dith = dither_offset(x, y)
            out[idx] = max(0, min(255, int(clamp01(col[0]) * 255.0 + 0.5 + dith)))
            out[idx + 1] = max(0, min(255, int(clamp01(col[1]) * 255.0 + 0.5 + dith)))
            out[idx + 2] = max(0, min(255, int(clamp01(col[2]) * 255.0 + 0.5 + dith)))
            idx += 3

    write_png_rgb(out_path, width, height, bytes(out))

    # Seam verification: compare wrapped edges at horizon row.
    hy = height // 2
    max_seam_diff = 0
    for r in range(height):
        left = (r * width) * 3
        right = (r * width + (width - 1)) * 3
        for c in range(3):
            diff = abs(out[left + c] - out[right + c])
            if diff > max_seam_diff:
                max_seam_diff = diff
    print(
        f"Generated {out_path} ({width}x{height}, {out_path.stat().st_size / 1024:.1f} KiB, "
        f"horizon_y={hy}, max_wrap_seam_diff={max_seam_diff})"
    )


def main() -> int:
    default_out = pathlib.Path(__file__).resolve().parent / "mallorca_sunset_panorama.png"
    parser = argparse.ArgumentParser(description="Generate seamless equirectangular Mallorca sunset panorama.")
    parser.add_argument("--width", type=int, default=2048)
    parser.add_argument("--height", type=int, default=1024)
    parser.add_argument("--out", type=pathlib.Path, default=default_out)
    args = parser.parse_args()
    if args.width != 2 * args.height:
        raise SystemExit(f"Equirectangular panorama requires width == 2 * height, got {args.width}x{args.height}")
    generate_panorama(args.width, args.height, args.out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
