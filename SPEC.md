# roadmap — specification

Status: accepted. `SKILL.md` is the wrapper; `scripts/roadmap.sh` is the implementation.

## Problem

A repo accumulates specs and tickets, but nothing says which milestone is live, what comes next,
or which declared milestone has no work behind it. Reading `.scratch/` by hand costs a
conversation every time and gives a different answer each time.

The roadmap answers that from artefacts that already exist, and adds the two things a ticket
tracker cannot: the product direction in order, and a brief per milestone saying what it is for.

## Sources of truth

| Artefact | Shape | Owner |
| --- | --- | --- |
| `ROADMAP.md` direction region | destination prose, milestone table, out of scope | human/agent |
| `ROADMAP.md` status region | two tables, generated | `sync` |
| `roadmap/<feature>.md` | brief: H1 + four sections | human/agent |
| `roadmap/drafts/*.md` | proposal, never read by the script | agent |
| `.scratch/<feature>/issues/NN-<slug>.md` | `Status:`, `Blocked by:` | ticket workflow |

## Invariants

1. Every row in the milestone table has a brief at `roadmap/<feature>.md` whose four sections are
   all non-empty. Anything else is `DRIFT`.
2. Every brief in `roadmap/` is named by a row. An orphan is `DRIFT`.
3. The script writes the status region and nothing else; the direction region is never machine
   written.
4. The output names exactly one next action.
5. Without mattpocock/skills installed, the skill is not used.

## Commands

| Command | Does | Exit |
| --- | --- | --- |
| `preflight` | requires `grilling`, `grill-with-docs`, `to-tickets` | 0 present, 2 missing |
| `init` | copies `templates/ROADMAP.md` to the repo root, then syncs | 2 if `ROADMAP.md` exists |
| `sync` (default) | recompute, write and print the status region | 0, or 1 with `--strict` |
| `features` | list `.scratch/` features in adoption order with ticket counts | 0 |

`--strict` exits 1 when any `DRIFT`, `GAP` or `EMPTY` is present. Drafts never fail it.

There is no `check`; `sync` writes and validates in the same pass. There is no `add`, `brief` or
`grill`: a milestone is added by writing its row and its brief together, and grilling happens at
implementation time through `grill-with-docs`.

## Adopting an existing repo

`init` on a repo that already has `.scratch/` does not interview. `features` decides the order and
`sync` validates the result:

- **shipped** — tickets exist, none open, at least one resolved;
- **in progress** — at least one open ticket;
- **declared** — a spec, no tickets;
- **untouched** — neither.

Within a group, the feature whose directory first appears earliest in the repository comes first.
A feature that another spec names as a prerequisite moves ahead of the feature that names it.

Briefs are derived, not invented: Problem Statement → `## Outcome`, Solution → `## Scope`, Out of
Scope → `## Not included`, "what exists when this is done" or the ticket checklist →
`## Acceptance criteria`.

## State machine

Per milestone, in order:

| State | Condition |
| --- | --- |
| `EMPTY` | tickets exist, none open, none resolved |
| `GAP` | no tickets, previous milestone is `DONE` |
| `DONE` | no open tickets, at least one resolved |
| `ACTIVE` | at least one open ticket |
| `NEXT` | no tickets, previous milestone is not `DONE` |

`BLOCKED` is a ticket property: a milestone holding open blocked tickets stays `ACTIVE`, and its
progress cell reports the count.

`UNPLANNED` is not a milestone state. It is a set of tickets whose feature is named by no row.

## Parsing contract

### Direction table

Inside `<!-- roadmap:direction:start -->` … `<!-- roadmap:direction:end -->`, every markdown
table row whose first cell is an integer is a milestone:

```markdown
| # | Milestone | Feature | Outcome |
| --- | --- | --- | --- |
| 3 | Session history | sessions | Browse and reopen past sessions |
```

Cells split on `|`; a title may not contain a pipe. The header and separator rows are skipped
because `#` is not an integer. The `Feature` cell is the brief's filename stem. The `Outcome` cell
is one line of user value; it is not repeated in the status region.

### Brief

- First line: `# <N> — <title>` (`M<N>` accepted). `N` must equal the row's number.
- Then `## Outcome`, `## Scope`, `## Not included`, `## Acceptance criteria`, each with at least
  one non-blank line before the next `##`.
- Checkboxes are not part of the format and carry no meaning to the script.

### Tickets

`.scratch/<feature>/issues/NN-<slug>.md`, two-digit filename prefix.

- `Status:` — canonical values are `ready-for-agent`, `ready-for-human`, `needs-triage`,
  `needs-info`, `in-progress`, `resolved`, `wontfix`. `done`, `complete` and `completed` are read
  as `resolved`; `wont-fix` and `won't fix` as `wontfix`. A missing line means open — a file that
  does not claim to be finished is not finished. Any other value is `DRIFT`.
- `Blocked by:` — comma-separated ticket numbers, `feature/NN`, or `none`.
- The key may be plain, bolded (`**Status:**`) or a list item (`- Status:`). Repos written before
  this skill existed use all three, and none of them is worth a migration.

The feature is the `.scratch/` directory name. A ticket joins a milestone by the `Feature` column:
when exactly one row names that feature, the ticket belongs to it; when several do, that is
`DRIFT`; when none do, the ticket is `UNPLANNED`.

A spec may also map issue numbers explicitly, with a `Phase N` or `Milestone N` heading followed
by links to `issues/NN-…`. That mapping wins. Both words are accepted so specs written before the
rename keep working.

## Output shape

The status region is exactly this, with `—` in any field that has no value and the ticket path
line only when a ticket is open:

```markdown
## Execution Status

### Current Work

| Field | Value |
| --- | --- |
| **Milestone** | M3 — Session history |
| **Status** | ACTIVE |
| **Ticket** | #11 — sessions-list |
| **Next action** | Grab ticket #11 |

**Ticket:** `.scratch/sessions/issues/11-sessions-list.md`

### Milestone Progress

| Milestone | Status | Progress |
| --- | --- | --- |
| M1 — Live process monitoring | DONE | 8/8 |
| M2 — Multi-process monitoring | DONE | 2/2 |
| M3 — Session history | ACTIVE | 0/4 |
| M4 — Trace profiling | NEXT | 0/0 |
```

Progress is `resolved/total`, with `· N wontfix` and `· N blocked` appended when non-zero.

After the progress table, in this order and only when non-empty: `### Drafts`,
`### Unplanned`, `### Drift`.

## Drift

Every one of these is a `DRIFT` line:

- a row whose `roadmap/<feature>.md` does not exist;
- a brief with no `# <N> — <title>` heading, or numbered differently from its row;
- a brief with a missing or empty required section;
- a brief in `roadmap/` that no row names;
- a ticket with an unknown `Status:`;
- a `Blocked by:` entry naming a ticket that does not exist;
- a spec referencing an issue file missing from disk;
- a `resolved` ticket whose file was never committed;
- a ticket pointing at a milestone number not in the roadmap;
- a ticket whose feature is named by more than one row.

## Dependencies

`preflight` requires `grilling`, `grill-with-docs` and `to-tickets`, looked up in
`<repo>/.claude/skills/`, `<repo>/.agents/skills/`, `~/.agents/skills/`, and the plugin cache at
`~/.claude/plugins/cache/*/*/*/skills/*/<name>/SKILL.md`. When one is missing it prints the names
and one generic install line, then exits 2.

`references/brainstorming.md` is a vendored copy of `product-brainstorming`
(`anthropics/knowledge-work-plugins`). It is read by the agent during `init` and `brainstorm`; the
script never reads it.

## Non-goals

- Writing specs or tickets, or calling `grill-with-docs` on the user's behalf.
- Ordering tickets within a milestone, or drawing a dependency graph.
- Tracking anything outside `.scratch/`, `roadmap/` and `ROADMAP.md`.
- Install machinery: no `build.sh`, `install.sh`, version stamp or update check. The skill is
  edited in place.
