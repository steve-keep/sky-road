# Use Architecture Decision Records (ADRs)

## Context and Problem Statement

SolRide Mallorca is starting as a blank-slate monorepo spanning a Rust core, a Godot 4.3+ client, native mobile BLE shims, an offline map pipeline, and CI/CD workflows. Without a lightweight record of key choices, future contributors and coding agents will lose the rationale behind boundaries, fallbacks, and tradeoffs.

## Decision

Record significant architecture decisions as concise, self-contained Markdown files under `docs/ADR/` using `YYYY-MM-DD-verb-phrase.md` filenames and a maintained `README.md` index.

- **Scope:** Architecture patterns, cross-layer dependencies, infrastructure, CI/CD gates, and API/plugin contracts.
- **Non-goals:** Routine bug fixes, style preferences, step-by-step implementation plans, or verification checklists (those belong in issues and PRs).
- **Lifecycle:** Merging the ADR pull request accepts the decision. No YAML frontmatter or explicit status field is used inside individual records; deprecations, superseding links, and dated learnings go in **More Information**.

**Accepted tradeoff:** Slightly more upfront writing during Sprint 1 and major design changes in exchange for durable context across humans and AI agents.

## Alternatives Considered

- **Rely on PR descriptions and chat history:** Zero extra files, but decisions are fragmented, hard to search, and invisible to coding agents working in the repo.
- **Maintain a separate wiki or living HLD only:** Good for high-level orientation, but editing a single doc obscures *why* past choices changed or which alternatives were rejected.
- **Heavyweight ADR templates (MADR with YAML frontmatter, status blocks, and consequence matrices):** Adds boilerplate that gets stale or inflated for a fast-moving indie project.

## More Information

- Index: `docs/ADR/README.md`
- Revisit if the repository splits into multiple independent repos requiring cross-repo decision tracking.
