# roadmap

A Claude Code skill that answers **"where is this project, and what do I do next?"** from the
artefacts a repo already has — and keeps those artefacts honest while doing it.

It maintains the product direction in order, a one-page brief per milestone, and a generated
status region that names exactly one next action.

```markdown
| Field | Value |
| --- | --- |
| **Milestone** | M7 — Release pipeline and in-app updates |
| **Status** | ACTIVE |
| **Ticket** | #1 — ci-workflow |
| **Next action** | Grab ticket #1 |
```

## What it owns

| Path | Who writes it | What it holds |
| --- | --- | --- |
| `ROADMAP.md` — `roadmap:direction` region | you and the agent | destination, milestone table, out of scope |
| `ROADMAP.md` — `roadmap:status` region | `roadmap.sh sync` only | current work, per-milestone progress |
| `roadmap/<feature>.md` | you and the agent | the brief for one milestone |
| `roadmap/drafts/` | the agent | proposals nobody has approved yet |
| `.scratch/<feature>/issues/NN-*.md` | **read only** | `Status:` and `Blocked by:` decide the progress |

Nothing else in the repo is touched.

## Install

Requires Node 22.20+ for the CLI (the skill itself is bash and awk).

```bash
npx skills add taitranhuu2302/roadmap-skills -g -a claude-code
```

`-g` makes the skill available in every project. The installer offers two methods: **symlink**
(a canonical copy at `~/.agents/skills/roadmap`, linked into each agent) or **copy**
(`~/.claude/skills/roadmap`). Drop `-g` to install into the current repo instead —
`./.claude/skills/roadmap`, with a `skills-lock.json` beside it. Add `--list` to see what a repo
offers without installing.

### Dependencies

This skill drives three of [Matt Pocock's skills](https://github.com/mattpocock/skills); it does
not reimplement them. `grilling` orders the milestones, `grill-with-docs` turns a brief into a
spec, and `to-tickets` cuts that spec into tickets.

```bash
npx skills add mattpocock/skills --skill grilling --skill grill-with-docs --skill to-tickets -g -a claude-code
```

Without them the skill refuses to run: `roadmap.sh preflight` exits `2` and names what is missing.

## Use

| Command | Does |
| --- | --- |
| `/roadmap` | report where the project stands and the one next action |
| `/roadmap init` | create `ROADMAP.md`; adopt an existing `.scratch/` automatically, or interview you |
| `/roadmap sync` | recompute and rewrite the status region |
| `/roadmap brainstorm [milestone]` | explore a new milestone, staged in `roadmap/drafts/` |

`init` on a repo that already has `.scratch/` features does not interview. It ranks them — shipped,
then in progress, then declared, then untouched — writes one milestone per feature and derives the
brief's four sections from that feature's `spec.md`. Only a repo with no `.scratch/` is settled by
conversation.

## The brief

A milestone may not appear in the table without `roadmap/<feature>.md`, and a brief may not sit in
`roadmap/` without a row naming it. Both are reported as `DRIFT`.

```markdown
# 8 — Windows build and installer

## Outcome
- Every release carries a Windows installer built from the same tag.

## Scope
- ...

## Not included
- Making the app work on Windows; that is milestone 9.

## Acceptance criteria
- A tag attaches the installer to the release beside the macOS build.
```

Checkboxes carry no meaning: a milestone closes when its tickets close.

## States

| State | Means | Do |
| --- | --- | --- |
| `DONE` | no open tickets, at least one resolved | nothing |
| `ACTIVE` | open tickets exist | grab the first unblocked one |
| `GAP` | previous milestone is done, this one has no tickets | `/grill-with-docs` with this brief |
| `NEXT` | declared, nothing cut yet | same, once it is nearest |
| `EMPTY` | every ticket is `wontfix` | review the milestone |
| `UNPLANNED` | tickets under no milestone | add a milestone |
| `DRIFT` | the artefacts disagree | fix the file named |

`BLOCKED` is a property of a ticket, not a state of a milestone.

## Ticket format

`.scratch/<feature>/issues/NN-<slug>.md`, two-digit prefix, with a `Status:` and optional
`Blocked by:` line. Plain, bolded (`**Status:**`) and list (`- Status:`) keys all read. Canonical
statuses are `ready-for-agent`, `ready-for-human`, `needs-triage`, `needs-info`, `in-progress`,
`resolved`, `wontfix`; `done`, `complete` and `completed` are read as `resolved`, `wont-fix` and
`won't fix` as `wontfix`. **A missing `Status:` means open** — a file that does not claim to be
finished is not finished.

## Running the script directly

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/roadmap.sh" sync          # Claude Code
bash ~/.agents/skills/roadmap/scripts/roadmap.sh sync       # anywhere else
```

| Command | Exit |
| --- | --- |
| `preflight` | `0` present, `2` missing dependencies |
| `init` | `2` when `ROADMAP.md` already exists |
| `sync` (default) | `0`, or `1` with `--strict` |
| `features` | `0` |

`--strict` exits `1` when any `DRIFT`, `GAP` or `EMPTY` is present — useful in CI. Drafts never
fail it.

The script writes the status region and never the direction region. `SPEC.md` is the full contract.

## Layout

```
SKILL.md                 the agent-facing instructions
SPEC.md                  the accepted contract: invariants, parsing, output shape
scripts/roadmap.sh       the only implementation (bash + awk)
templates/ROADMAP.md     the skeleton `init` copies
references/brainstorming.md  vendored product-brainstorming prompt, read during `init`
```

No build step, no install script, no version stamp: the skill is edited in place.

## Licence

MIT for this skill. `references/brainstorming.md` is a vendored copy of
[`product-brainstorming`](https://github.com/anthropics/knowledge-work-plugins) from
`anthropics/knowledge-work-plugins`, © Anthropic, Apache-2.0 — see
[`LICENSES/Apache-2.0.txt`](LICENSES/Apache-2.0.txt).
