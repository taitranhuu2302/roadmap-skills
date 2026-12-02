---
name: roadmap
description: Show where the project stands across every milestone and ticket — done, active, next — and name the one thing to do next. Maintains ROADMAP.md, the per-milestone briefs under roadmap/, and drafts awaiting approval.
disable-model-invocation: true
---

# Roadmap

Answer "where is this project, and what do I do next" from artefacts that already exist: the
direction you and the user agreed, the brief for each milestone, and the tickets under
`.scratch/`.

This skill never writes a spec and never creates or closes a ticket. It settles a milestone and
its brief; `grill-with-docs` and `to-tickets` do the rest, and the user calls them.

`SPEC.md` beside this file is the contract. Read it before changing behaviour.

## Where the state lives

| Path | Who writes it | What it holds |
| --- | --- | --- |
| `ROADMAP.md` — `roadmap:direction` region | you, with the user | destination, milestone table, out of scope |
| `ROADMAP.md` — `roadmap:status` region | `roadmap.sh sync` only | current work, per-milestone progress |
| `roadmap/<feature>.md` | you, with the user | the brief for one milestone |
| `roadmap/drafts/` | you | proposals nobody has approved yet |
| `.scratch/<feature>/spec.md` | `grill-with-docs` | scope and the ticket list |
| `.scratch/<feature>/issues/NN-*.md` | `to-tickets`, then implementers | `Status:`, `Blocked by:` |

Never hand-edit the status region. Never let the script write the direction region.

## The brief

A milestone is a slice of the product the user can see working, in order. **It may not appear in
the direction table without a brief, and a brief may not sit in `roadmap/` without a milestone
naming it.** Both are `DRIFT`, and `--strict` fails on them.

The brief is one page at product level — not a design doc, not a ticket list. Four sections, all
required, all non-empty, bullets rather than checkboxes:

| Section | Answers |
| --- | --- |
| `## Outcome` | what a user can do afterwards that they cannot do today |
| `## Scope` | the capabilities included |
| `## Not included` | what is deliberately out, and which milestone owns it |
| `## Acceptance criteria` | observable conditions for "done" |

The heading is `# <N> — <title>`, matching the row's number and title. Acceptance criteria stay
prose: a milestone closes when its tickets close, never because boxes were ticked in a document.

Two to five bullets per section is enough. If the four sections cannot be filled, the milestone is
not defined yet and does not enter the roadmap.

## Dependencies — check before anything else

This skill drives Matt Pocock's skills; it does not reimplement them. `grilling` is the interview
that orders the milestones, `grill-with-docs` turns a brief into a spec, `to-tickets` cuts that
spec into tickets.

Before any `/roadmap` command:

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/roadmap.sh" preflight
```

Exit status 2 means they are not installed: **stop**, give the user the script's message, and do
not use this skill. Do not work around it.

## Running it

The script is the only implementation. Never compute a table by hand.

Claude Code replaces `${CLAUDE_SKILL_DIR}` with this skill's directory wherever it is installed —
global, project, or symlinked:

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/roadmap.sh" sync
```

Any other agent, or a shell where the variable is unset, uses the install path directly — global
install first, then project install:

```bash
bash ~/.agents/skills/roadmap/scripts/roadmap.sh sync   # global, symlink install
bash ~/.claude/skills/roadmap/scripts/roadmap.sh sync   # global, copy install
bash ./.claude/skills/roadmap/scripts/roadmap.sh sync   # project install
```

The commands are `preflight`, `init`, `sync` (the default) and `features`. `features` prints
`.scratch/` features in adoption order with their ticket counts; `init` uses it to adopt an
existing repo without asking.

## `/roadmap` (or `/roadmap sync`)

Run `preflight`, then `sync`. Report its output as-is and state the single next action it names.
Do not offer a menu; the roadmap has already chosen.

If there is no `ROADMAP.md`, say so in one line and point at `/roadmap init`.

## `/roadmap init`

For a project with no `ROADMAP.md`.

1. `preflight`. Stop on failure.
2. `roadmap.sh init` — writes the empty skeleton and nothing else.
3. Fill it, by one of two routes.

**The repo already has `.scratch/` features — adopt them, do not interview.** Run
`roadmap.sh features`: it lists every feature in the order to adopt it — shipped first, then in
progress, then declared, then untouched, and a feature a spec names as a prerequisite moves ahead
of its dependent. For each line:

- one milestone, numbered in that order;
- `roadmap/<feature>.md`, derived from that feature's `spec.md` — Problem Statement →
  `## Outcome`, Solution → `## Scope`, its Out of Scope → `## Not included`, and "what exists when
  this is done" or the tickets' checklist → `## Acceptance criteria`. Two to five bullets each, in
  the spec's own words. Do not invent scope the spec does not have.
- a one-line `Outcome` cell in the table.

Then write the destination paragraph from `GLOSSARY.md` and the README, and the top-level out of
scope from what no spec claims. Do not ask the user to confirm each milestone: the artefacts have
already answered. If some tickets carry no `Status:` line, that shows up as open work — say so in
one line, do not edit them.

**The repo has no `.scratch/` — settle it by conversation.**

- Use `references/brainstorming.md` (product brainstorming) to diverge: who it serves, the
  outcome that matters, what is broken today. Aim for a handful of directions, not one.
- Then converge with the user, one question at a time. The result is an ordered list of
  milestones. A milestone is a slice of user-visible value — not a layer of the code, not
  "set up the database".
- For **every** milestone, write `roadmap/<feature>.md` with all four sections filled before the
  row goes into the table. Short is fine; empty is not. Here the brief is the only artefact, so
  the user does have to agree on the milestones.

4. Write the direction region: destination paragraph, the milestone table, out of scope.
5. `sync`, report the table, name the next action.

Do not write specs, tickets or implementation plans here. That is `/grill-with-docs` at
implementation time, one milestone at a time.

## `/roadmap brainstorm [milestone]`

Mid-project: a new idea, or a milestone that needs defining.

1. `preflight`. Stop on failure.
2. **With a number or feature slug** — explore that milestone with the user, then write or revise
   `roadmap/<feature>.md`. The row already exists, so the table does not change.
3. **With no argument** — explore the idea, then write a draft at
   `roadmap/drafts/YYYY-MM-DD-<topic>.md`: the proposed row(s), each with its full brief, and a
   closing line saying where it belongs — a new milestone, or an existing one. Tell the user it
   waits for approval and stop there.
4. Nothing reaches `ROADMAP.md` until the user approves the draft. On approval: write the rows
   into the direction table, write each new `roadmap/<feature>.md`, delete the draft, `sync`.

## Reading the output

| State | Means | Do |
| --- | --- | --- |
| `DONE` | no open tickets, at least one resolved | nothing |
| `ACTIVE` | open tickets exist | grab the first unblocked one |
| `GAP` | previous milestone is done, this one has no tickets | `/grill-with-docs` with this brief |
| `NEXT` | declared, nothing cut yet | same, once it is the nearest |
| `EMPTY` | every ticket is `wontfix` | review the milestone with the user |
| `UNPLANNED` | tickets under no milestone | add a milestone via `/roadmap brainstorm` |
| `DRIFT` | the artefacts disagree | fix the file named; never edit around it |

`BLOCKED` is a property of a ticket, not a state of a milestone: a milestone with open blocked
tickets is still `ACTIVE`, and its progress cell says how many are blocked.

## Rules that will otherwise be re-litigated

- A milestone without a brief is not a milestone. Never add a row "to be defined later".
- The roadmap records milestones, not tasks. If the user cannot see it, it is a ticket.
- One next action. The order is EMPTY, then GAP, then the first unblocked ticket, then NEXT.
- `/roadmap` reports; it does not act, and it never starts implementation on its own.
- Never renumber a milestone that has tickets. Append instead.
- The status region is generated. If it is wrong, fix the artefact it reads, then `sync` again.
