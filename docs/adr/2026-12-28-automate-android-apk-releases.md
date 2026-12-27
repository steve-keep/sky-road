# Automate Headless Android APK Releases via GitHub Actions

## Context and Problem Statement

Validating mobile packaging and device installs only at the end of MVP risks late NDK, `gdext`, or Godot export failures. Stakeholders and testers also need a repeatable way to pull a buildable Android artifact from a known commit or tag.

## Decision

Add a tag- and `workflow_dispatch`-triggered GitHub Actions workflow (`.github/workflows/release-android.yml`) that cross-compiles `solride_core` for `aarch64-linux-android`, exports the Godot 4.3+ project via headless Android export, and publishes `solride-mallorca-scaffold.apk` to GitHub Releases.

- **Scope:** Automated cross-compilation, APK export, and GitHub Release asset publishing starting with `v0.0.1-scaffold`.
- **Non-goals:** Play Store/Android TV store submission pipelines or signed production billing/release orchestration in Sprint 1.

**Accepted tradeoff:** CI runner image and SDK/NDK caching complexity up front, in exchange for early end-to-end verification of the Android release path.

## Alternatives Considered

- **Manual local APK builds uploaded by hand:** Zero workflow maintenance initially, but non-reproducible and dependent on a single developer's machine setup.
- **Deferring release automation until feature-complete MVP:** Saves early CI minutes, but concentrates integration risk right before beta testing.

## More Information

- Related: Sprint 1 story `US-F08` and Definition of Done.
- Revisit ABI matrix (e.g., adding `armv7` or x86_64 emulator targets) once hardware test coverage expands.
