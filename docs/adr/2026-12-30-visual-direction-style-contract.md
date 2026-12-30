# ADR-001: Visual Direction & Style Contract (Fortnite-Adjacent Mediterranean)

**Status:** Proposed
**Date:** 2026-12-30
**Context:** Describing the desired look only as "stylized" or "friendly" causes AI coding agents and asset pipelines to drift toward either generic flat blocks or noisy photorealistic PBR materials.
**Decision:** Standardize on a **Fortnite-adjacent, approachable Mediterranean look-dev contract** inside `godot-app` presentation resources:
- **Color & Value:** High-chroma coastal cyan/cerulean, warm sandstone/limestone, and coral HUD accents paired with cool sky-tinted shadows (never crushed blacks or flat neutral grey).
- **Silhouette & Proportions:** Rounded bevels, chunky masonry, oversized organic foliage clusters, and clean hero landmarks.
- **Surface Detail:** Broad palette-clamped gradients and subtle breakup noise; forbid raw photorealistic scans or high-frequency asphalt grit.
- **Lighting & Atmosphere:** `AgX` or `ACES` tone mapping, soft directional shadows, subtle bloom on highlights, and horizon-matched distance fog.
- **HUD Harmony:** Translucent glass cards, rounded corners, coral primary action cues, and tabular numerals.

**Consequences:**
- **Positive:** Cohesive visual identity across sectors and faster iteration with AI agents.
- **Negative:** Requires rejecting mismatched third-party assets even if free or high-poly.

---
