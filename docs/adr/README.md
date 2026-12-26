# Architecture Decision Records (ADRs)

This folder holds short, immutable records of significant architectural decisions:
what was decided, why, and what follows from it. Read this index before proposing a
change that affects structure, dependencies, or data flow.

## Index

| ID | Title | Status | Date |
|----|-------|--------|------|
| — | — | — | — |

No ADRs yet. Add the next number when you create one.

## Conventions

- File name: `NNNN-kebab-case-title.md` (for example `0001-use-sqlite.md`).
- One decision per file.
- Statuses: `Proposed`, `Accepted`, `Superseded by NNNN`, `Deprecated`, `Rejected`.
- Do not rewrite an `Accepted` ADR to change the decision. Add a new ADR that
  supersedes it and update this index.
- Keep each ADR short: context, decision, consequences.

## Template

```markdown
# ADR-0001: Title

Date: YYYY-MM-DD
Status: Proposed

## Context

What situation or constraint led to this decision.

## Decision

What we decided to do.

## Consequences

What becomes easier, harder, or riskier as a result.
```
