# AGENTS.md

Instructions for AI agents working in this repository.

## Docs map

- `docs/prd.md` — Product Requirements Document: scope, goals, requirements, open questions.
- `docs/hld.md` — High-Level Design: components, data flow, interfaces, trade-offs.
- `docs/adr/README.md` — index of Architecture Decision Records; decisions live in
  `docs/adr/NNNN-kebab-case-title.md`.

## Working rules

- Read `docs/prd.md` and `docs/hld.md` before proposing changes that affect scope,
  architecture, or data flow.
- Record significant architectural decisions as new ADRs in `docs/adr/`, using the
  naming and status conventions in `docs/adr/README.md`, and update that index.
- Never rewrite an accepted ADR to change a decision; add a new ADR that supersedes it.
- Keep placeholders honest: mark unfinished sections as TODOs instead of inventing
  requirements or design details.
- When scope, architecture, or a durable decision changes, update the affected document
  in the same change.
- Do not commit or push unless the user asks for it.

## Current state

Project scaffold containing only a README; the PRD and HLD are placeholders and no
ADRs exist yet.
