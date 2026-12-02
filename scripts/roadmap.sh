#!/usr/bin/env bash
# roadmap.sh — where the project stands, from the repo's own artefacts.
#
# The only implementation. SKILL.md is the wrapper; nothing else parses
# milestones, briefs or tickets.
set -o pipefail

MARK_DSTART='<!-- roadmap:direction:start -->'
MARK_DEND='<!-- roadmap:direction:end -->'
MARK_SSTART='<!-- roadmap:status:start -->'
MARK_SEND='<!-- roadmap:status:end -->'

SKILL_DIR=$(cd "$(dirname "$0")/.." && pwd)

die() { printf 'roadmap: %s\n' "$*" >&2; exit 2; }

# The matt skills this one hands off to. If they are absent, this skill must
# not be used: it drives them rather than reimplementing them.
MATT_SKILLS="grilling grill-with-docs to-tickets"

# ---------------------------------------------------------------- arguments
cmd=""
strict=0

while [ $# -gt 0 ]; do
  case "$1" in
    preflight|init|sync|features|help|-h|--help) [ -z "$cmd" ] && cmd="$1"; shift ;;
    --strict) strict=1; shift ;;
    *) die "unknown argument: $1" ;;
  esac
done

[ -z "$cmd" ] && cmd="sync"

if [ "$cmd" = "help" ] || [ "$cmd" = "-h" ] || [ "$cmd" = "--help" ]; then
  cat <<'EOF'
usage: roadmap.sh [preflight|init|sync] [--strict]

  preflight   check that mattpocock/skills is installed (grilling,
              grill-with-docs, to-tickets); exit 2 when one is missing
  init        create ROADMAP.md from the template (refuses if it exists)
  sync        recompute the status region, write it, and print it (default)
  features    list .scratch/ features in roadmap order, with ticket counts;
              used by /roadmap init to adopt an existing repo

options: --strict  exit 1 when DRIFT, GAP or EMPTY is present
EOF
  exit 0
fi

root=$(git rev-parse --show-toplevel 2>/dev/null) || root=$(pwd)
roadmap="$root/ROADMAP.md"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/roadmap.XXXXXX") || die "cannot create temp dir"
trap 'rm -rf "$tmp"' EXIT

# ---------------------------------------------------------------- preflight
skill_present() { # <name>
  for d in "$root/.claude/skills/$1" "$root/.agents/skills/$1" "$HOME/.agents/skills/$1"; do
    [ -f "$d/SKILL.md" ] && return 0
  done
  for f in "$HOME"/.claude/plugins/cache/*/*/*/skills/*/"$1"/SKILL.md \
           "$HOME"/.claude/plugins/cache/*/*/skills/*/"$1"/SKILL.md; do
    [ -f "$f" ] && return 0
  done
  return 1
}

if [ "$cmd" = "preflight" ]; then
  missing=""
  for s in $MATT_SKILLS; do
    skill_present "$s" || missing="$missing $s"
  done
  if [ -n "$missing" ]; then
    printf 'roadmap: missing matt skills:%s\n' "$missing" >&2
    printf 'roadmap: install `mattpocock/skills` and run this again\n' >&2
    exit 2
  fi
  printf 'roadmap: matt skills present:%s\n' " $MATT_SKILLS"
  exit 0
fi

# ---------------------------------------------------------------- helpers
strip_cr() { tr -d '\r'; }

# "Status: done", "**Status:** done" and "- Status: done" all count: repos
# written before this skill existed use whichever they used.
field() { # field <file> <key>
  awk -v key="$2" '
    BEGIN { k = tolower(key) }
    {
      line = $0; sub(/\r$/, "", line)
      if (tolower(line) ~ ("^[ \t>-]*(\\*\\*)?" k "(\\*\\*)?[ \t]*:")) {
        sub(/^[^:]*:[ \t]*/, "", line); sub(/[ \t]+$/, "", line)
        gsub(/^(\*\*)?|(\*\*)?$/, "", line)
        print line; exit
      }
    }' "$1" 2>/dev/null
}

# One canonical status for a ticket file, whatever dialect the repo wrote it in.
ticket_status() { # <file>
  s=$(field "$1" "Status")
  s=$(printf '%s' "$s" | tr '[:upper:]' '[:lower:]' |
    sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
  case "$s" in
    "") echo "open" ;;
    resolved|done|complete|completed) echo "resolved" ;;
    wontfix|wont-fix|"won't fix") echo "wontfix" ;;
    *) echo "$s" ;;
  esac
}

# "16\t2" for every issue link found under a "Phase N" or "Milestone N" block
# in a spec. Both words are accepted: repos written before the rename still say
# "Phase", and rewriting their specs buys nothing.
spec_map() { # spec_map <spec>
  [ -f "$1" ] || return 0
  strip_cr <"$1" | awk '
    {
      if (match($0, /^[ \t]*(#{1,6}[ \t]*)?(Phase|Milestone)[ \t]+[0-9]+/)) {
        s = substr($0, RSTART, RLENGTH); gsub(/[^0-9]/, "", s); cur = s + 0
        next
      }
      if (cur != "" && match($0, /issues\/[0-9]+-/)) {
        t = substr($0, RSTART, RLENGTH); gsub(/[^0-9]/, "", t)
        printf "%d\t%d\n", t + 0, cur
      }
    }'
}

# One row per milestone in the direction region:
#   | 3 | Session history | sessions | Browse and reopen past sessions |
# prints "3\tsessions\tSession history\tBrowse and reopen past sessions".
collect_phases() {
  [ -f "$roadmap" ] || return 0
  strip_cr <"$roadmap" | awk -v s="$MARK_DSTART" -v e="$MARK_DEND" '
    function trim(x) { gsub(/^[ \t]+/, "", x); gsub(/[ \t]+$/, "", x); return x }
    index($0, s) { inb = 1; next }
    index($0, e) { inb = 0; next }
    inb && /^[ \t]*\|/ {
      n = split($0, a, "|")
      if (n < 5) next
      num = trim(a[2])
      if (num !~ /^[0-9]+$/) next          # header row, separator row
      printf "%d\t%s\t%s\t%s\n", num + 0, trim(a[4]), trim(a[3]), trim(a[5])
    }'
}

# missing | empty | ok — for one "## <heading>" section of a brief.
section_state() { # <file> <heading>
  awk -v h="$2" '
    { sub(/\r$/, "") }
    match($0, "^##[ \t]*" h "[ \t]*$") { inb = 1; got = 1; next }
    inb && /^##[ \t]/ { inb = 0 }
    inb && /[^ \t]/ { n++ }
    END {
      if (!got) print "missing"
      else if (n == 0) print "empty"
      else print "ok"
    }' "$1"
}

# A milestone may not appear in the table without a brief beside it, and a
# brief may not sit in roadmap/ without a milestone naming it.
brief_checks() {
  : >"$tmp/features.txt"
  while IFS=$'\t' read -r n feat title outcome; do
    [ -n "$feat" ] || continue
    printf '%s\n' "$feat" >>"$tmp/features.txt"
    f="$root/roadmap/$feat.md"
    if [ ! -f "$f" ]; then
      printf 'milestone %s names `roadmap/%s.md`, which does not exist\n' "$n" "$feat" >>"$tmp/drift.txt"
      continue
    fi

    h1=$(head -n 1 "$f" | tr -d '\r')
    num=$(printf '%s\n' "$h1" | sed -n 's/^#[ \t]*M\{0,1\}\([0-9][0-9]*\).*/\1/p')
    if [ -z "$num" ]; then
      printf '`roadmap/%s.md` has no `# <milestone> — <title>` heading\n' "$feat" >>"$tmp/drift.txt"
    elif [ "$((10#$num))" -ne "$n" ]; then
      printf '`roadmap/%s.md` is numbered %s, but milestone %s names it\n' "$feat" "$num" "$n" >>"$tmp/drift.txt"
    fi

    for h in "Outcome" "Scope" "Not included" "Acceptance criteria"; do
      case $(section_state "$f" "$h") in
        missing) printf '`roadmap/%s.md` has no `## %s` section\n' "$feat" "$h" >>"$tmp/drift.txt" ;;
        empty)   printf '`roadmap/%s.md` has an empty `## %s` section\n' "$feat" "$h" >>"$tmp/drift.txt" ;;
      esac
    done
  done <"$tmp/phases.tsv"

  if [ -d "$root/roadmap" ]; then
    for f in "$root"/roadmap/*.md; do
      [ -f "$f" ] || continue
      b=$(basename "$f" .md)
      grep -qxF "$b" "$tmp/features.txt" 2>/dev/null ||
        printf '`roadmap/%s.md` is not named by any milestone\n' "$b" >>"$tmp/drift.txt"
    done
  fi
}

collect_tickets() {
  : >"$tmp/tickets.tsv"
  for dir in "$root"/.scratch/*/; do
    [ -d "$dir/issues" ] || continue
    own=$(basename "$dir")
    spec="$dir/spec.md"
    spec_map "$spec" >"$tmp/map.tsv"

    # spec references a ticket file that is not there
    if [ -f "$spec" ]; then
      strip_cr <"$spec" | grep -o 'issues/[0-9][0-9]*-[A-Za-z0-9._-]*\.md' 2>/dev/null | sort -u |
        while IFS= read -r rel; do
          [ -f "$dir$rel" ] ||
            printf '`.scratch/%s/%s` is referenced by the spec but missing on disk\n' "$own" "$rel" >>"$tmp/drift.txt"
        done
    fi

    for f in "$dir"issues/*.md; do
      [ -f "$f" ] || continue
      base=$(basename "$f")
      case "$base" in
        [0-9][0-9]-*) ;;
        *) continue ;;
      esac
      num=${base%%-*}
      slug=${base#*-}; slug=${slug%.md}
      num=$((10#$num))
      status=$(ticket_status "$f")
      blocked=$(field "$f" "Blocked by")
      [ -z "$blocked" ] && blocked="none"
      ph=$(awk -F'\t' -v n="$num" '$1 == n { print $2; exit }' "$tmp/map.tsv")
      rel=".scratch/$own/issues/$base"
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$own" "$num" "$status" "$blocked" "$rel" "$ph" "$slug" >>"$tmp/tickets.tsv"
    done
  done
}

# ---------------------------------------------------------------- features
# One line per .scratch feature, in the order /roadmap init should adopt them:
# shipped first, then in progress, then declared, then untouched. Within a
# group, the order the feature first appeared in the repository.
if [ "$cmd" = "features" ]; then
  : >"$tmp/features.tsv"
  for dir in "$root"/.scratch/*/; do
    [ -d "$dir" ] || continue
    own=$(basename "$dir")
    total=0; res=0; op=0
    for f in "$dir"issues/*.md; do
      [ -f "$f" ] || continue
      base=$(basename "$f")
      case "$base" in [0-9][0-9]-*) ;; *) continue ;; esac
      total=$((total + 1))
      case $(ticket_status "$f") in
        resolved) res=$((res + 1)) ;;
        wontfix) : ;;
        *) op=$((op + 1)) ;;
      esac
    done
    spec=no; [ -f "$dir/spec.md" ] && spec=yes
    if [ "$total" -gt 0 ] && [ "$op" -eq 0 ] && [ "$res" -gt 0 ]; then rank=0
    elif [ "$op" -gt 0 ]; then rank=1
    elif [ "$spec" = yes ]; then rank=2
    else rank=3
    fi
    first=$(git -C "$root" log --reverse --format=%ct -- ".scratch/$own" 2>/dev/null | head -n 1)
    [ -z "$first" ] && first=9999999999
    printf '%d\t%s\t%s\t%d\t%d\t%d\t%s\n' \
      "$rank" "$first" "$own" "$total" "$res" "$op" "$spec" >>"$tmp/features.tsv"
  done
  sort -t $'\t' -k1,1n -k2,2n -k3,3 "$tmp/features.tsv" |
    awk -F'\t' 'BEGIN { print "feature\ttotal\tresolved\topen\tspec" }
                { print $3 "\t" $4 "\t" $5 "\t" $6 "\t" $7 }'
  exit 0
fi

# ---------------------------------------------------------------- compute
compute() { # prints the generated region body
  collect_phases >"$tmp/phases.tsv"
  : >"$tmp/drift.txt"
  brief_checks
  collect_tickets

  # resolved tickets that were never committed
  if git -C "$root" rev-parse --git-dir >/dev/null 2>&1; then
    while IFS=$'\t' read -r own num status blocked rel ph slug; do
      [ "$status" = "resolved" ] || continue
      if [ -z "$(git -C "$root" log -1 --format=%h -- "$rel" 2>/dev/null)" ]; then
        printf '`%s` is resolved but has never been committed\n' "$rel" >>"$tmp/drift.txt"
      fi
    done <"$tmp/tickets.tsv"
  fi

  : >"$tmp/drafts.txt"
  if [ -d "$root/roadmap/drafts" ]; then
    for f in "$root"/roadmap/drafts/*.md; do
      [ -f "$f" ] || continue
      printf '%s\n' "${f#"$root"/}" >>"$tmp/drafts.txt"
    done
  fi

  awk -F'\t' -v pfile="$tmp/phases.tsv" -v tfile="$tmp/tickets.tsv" \
      -v dfile="$tmp/drift.txt" -v kfile="$tmp/drafts.txt" -v meta="$tmp/meta" '
    function trim(s) { gsub(/^[ \t]+/, "", s); gsub(/[ \t]+$/, "", s); return s }
    function isopen(s) {
      return s == "open" || s == "in-progress" || s == "ready-for-agent" ||
             s == "ready-for-human" || s == "needs-triage" || s == "needs-info"
    }
    function valid(s) {
      return isopen(s) || s == "resolved" || s == "wontfix"
    }
    function esc(s) { gsub(/\|/, "/", s); return s }
    function drift(s) { nd++; dtext[nd] = s }
    function cell(p) {
      c = (res[p] + 0) "/" (total[p] + 0)
      if ((wf[p] + 0) > 0) c = c " · " wf[p] " wontfix"
      if ((blkcount[p] + 0) > 0) c = c " · " blkcount[p] " blocked"
      return c
    }

    FILENAME == pfile {
      if (NF >= 3) {
        i = ++np
        pn[i] = trim($1); pf[i] = trim($2); pt[i] = trim($3)
        po[i] = (NF >= 4 ? trim($4) : "")
        porder[pn[i]] = i; pfcount[pf[i]]++
        if (!(pf[i] in pfseen)) pfseen[pf[i]] = pn[i]; else pfseen[pf[i]] = ""
      }
      next
    }
    FILENAME == tfile {
      if (NF >= 6) {
        k = ++nt
        tfeat[k] = trim($1); tnum[k] = trim($2); tst[k] = tolower(trim($3))
        tblk[k] = trim($4); tpath[k] = trim($5); tph[k] = trim($6)
        tslug[k] = (NF >= 7 ? trim($7) : "")
        st[tfeat[k] SUBSEP tnum[k]] = tst[k]
      }
      next
    }
    FILENAME == dfile {
      if (length($0) > 0) drift($0)
      next
    }
    FILENAME == kfile {
      if (length($0) > 0) { ndraft++; draftpath[ndraft] = $0 }
      next
    }

    END {
      # ---- milestone assignment
      for (k = 1; k <= nt; k++) {
        p = tph[k]
        if (p == "") {
          if (pfcount[tfeat[k]] == 1) p = pfseen[tfeat[k]]
          else if (pfcount[tfeat[k]] > 1) {
            drift("`" tfeat[k] "/" tnum[k] "` — cannot tell which milestone it belongs to")
          } else {
            unpl[tfeat[k]]++
          }
        }
        ph[k] = p

        if (p != "" && !(p in porder))
          drift("`" tfeat[k] "/" tnum[k] "` — milestone " p " is not in this roadmap")
        if (tst[k] != "" && !valid(tst[k]))
          drift("`" tfeat[k] "/" tnum[k] "` — unknown status `" tst[k] "`")
      }

      # ---- blockers
      for (k = 1; k <= nt; k++) {
        blk[k] = 0
        m = split(tblk[k], a, ",")
        for (j = 1; j <= m; j++) {
          tok = tolower(trim(a[j])); sub(/\.$/, "", tok)
          if (tok == "" || tok == "none" || tok == "-") continue
          if (tok !~ /[0-9]/) continue
          if (index(tok, "/")) {
            f = tok; sub(/\/.*/, "", f)
            nn = tok; sub(/^.*\//, "", nn); nn = nn + 0
          } else {
            f = tfeat[k]; nn = tok + 0
          }
          key = f SUBSEP nn
          if (key in st) {
            if (st[key] != "resolved" && st[key] != "wontfix") blk[k]++
          } else {
            drift("`" tfeat[k] "/" tnum[k] "` — blocked by `" tok "`, which does not exist")
          }
        }
        if (isopen(tst[k]) && blk[k] == 0 && ph[k] != "" && (ph[k] in porder)) {
          pos = porder[ph[k]] + 0
          nnow++; nowpos[nnow] = pos; nownum[nnow] = tnum[k] + 0
          nowk[nnow] = k
        }
      }
      # insertion sort: milestone order, then ticket number
      for (i = 2; i <= nnow; i++) {
        for (j = i; j > 1 && (nowpos[j] < nowpos[j - 1] ||
             (nowpos[j] == nowpos[j - 1] && nownum[j] < nownum[j - 1])); j--) {
          swap = nowpos[j]; nowpos[j] = nowpos[j - 1]; nowpos[j - 1] = swap
          swap = nownum[j]; nownum[j] = nownum[j - 1]; nownum[j - 1] = swap
          swap = nowk[j]; nowk[j] = nowk[j - 1]; nowk[j - 1] = swap
        }
      }

      # ---- counts
      for (k = 1; k <= nt; k++) {
        p = ph[k]
        if (p == "" || !(p in porder)) continue
        total[p]++
        if (tst[k] == "resolved") res[p]++
        else if (tst[k] == "wontfix") wf[p]++
        else open[p]++
        if (blk[k] > 0) blkcount[p]++
      }

      # ---- states
      prev = ""
      for (i = 1; i <= np; i++) {
        p = pn[i]
        if (total[p] > 0) {
          if (open[p] > 0) state[i] = "ACTIVE"
          else if (res[p] == 0) { state[i] = "EMPTY"; nempty++; firstempty = (firstempty == "" ? i : firstempty) }
          else state[i] = "DONE"
        } else {
          if (prev == "DONE") { state[i] = "GAP"; ngap++; firstgap = (firstgap == "" ? i : firstgap) }
          else { state[i] = "NEXT"; nnext++; firstnext = (firstnext == "" ? i : firstnext) }
        }
        prev = state[i]
      }

      # ---- the one next action
      if (nempty > 0)
        nextact = "Review M" pn[firstempty] " — " esc(pt[firstempty]) ": every ticket is wontfix"
      else if (ngap > 0)
        nextact = "Run /grill-with-docs for M" pn[firstgap] " — " esc(pt[firstgap])
      else if (nnow > 0)
        nextact = "Grab ticket #" tnum[nowk[1]]
      else if (nnext > 0)
        nextact = "Run /grill-with-docs for M" pn[firstnext] " — " esc(pt[firstnext])
      else
        nextact = "Nothing to do"

      # ---- current work
      cur = 0
      for (i = 1; i <= np; i++) if (state[i] != "DONE") { cur = i; break }
      if (cur > 0) {
        curlabel = "M" pn[cur] " — " esc(pt[cur])
        curstate = state[cur]
      } else {
        curlabel = "—"; curstate = "—"
      }
      if (nnow > 0) {
        curticket = "#" tnum[nowk[1]] " — " tslug[nowk[1]]
        curpath = tpath[nowk[1]]
      } else {
        curticket = "—"; curpath = ""
      }

      # ---- body
      print ""
      print "## Execution Status"
      print ""
      print "### Current Work"
      print ""
      print "| Field | Value |"
      print "| --- | --- |"
      printf "| **Milestone** | %s |\n", curlabel
      printf "| **Status** | %s |\n", curstate
      printf "| **Ticket** | %s |\n", curticket
      printf "| **Next action** | %s |\n", nextact
      if (curpath != "") {
        print ""
        printf "**Ticket:** `%s`\n", curpath
      }
      print ""
      print "### Milestone Progress"
      print ""
      if (np > 0) {
        print "| Milestone | Status | Progress |"
        print "| --- | --- | --- |"
        for (i = 1; i <= np; i++)
          printf "| M%s — %s | %s | %s |\n", pn[i], esc(pt[i]), state[i], cell(pn[i])
      } else {
        print "_No milestones yet._"
      }

      if (ndraft > 0) {
        print ""
        print "### Drafts"
        print ""
        for (i = 1; i <= ndraft; i++) printf "- `%s` — awaiting approval\n", draftpath[i]
      }

      nun = 0
      for (f in unpl) nun++
      if (nun > 0) {
        print ""
        print "### Unplanned"
        print ""
        for (f in unpl) printf "- `.scratch/%s` — %d ticket(s), no milestone in this roadmap\n", f, unpl[f]
      }

      if (nd > 0) {
        print ""
        print "### Drift"
        print ""
        for (i = 1; i <= nd; i++) print "- " dtext[i]
      }

      # ---- meta for --strict
      printf "empty=%d\ngap=%d\ndrift=%d\nnext=%d\nnow=%d\n", nempty, ngap, nd, nnext, nnow > meta
    }' "$tmp/phases.tsv" "$tmp/tickets.tsv" "$tmp/drift.txt" "$tmp/drafts.txt"
}

# ---------------------------------------------------------------- commands
write_status() {
  body="$1"
  [ -f "$roadmap" ] || die "no ROADMAP.md at $roadmap — run: roadmap.sh init"
  grep -qF "$MARK_SSTART" "$roadmap" 2>/dev/null || die "ROADMAP.md has no status markers"
  grep -qF "$MARK_SEND" "$roadmap" 2>/dev/null || die "ROADMAP.md has no status markers"

  strip_cr <"$roadmap" | awk -v s="$MARK_SSTART" -v e="$MARK_SEND" -v bf="$body" '
    index($0, s) { print; while ((getline l < bf) > 0) print l; skip = 1; next }
    index($0, e) { skip = 0; print; next }
    skip { next }
    { print }' >"$tmp/ROADMAP.md"

  mv "$tmp/ROADMAP.md" "$roadmap"
}

finish() {
  body="$1"
  cat "$body"
  misses=$(awk -F= '/^(empty|gap|drift)=/ { if ($2 + 0 > 0) n = 1 } END { print n + 0 }' "$tmp/meta")
  if [ "$strict" -eq 1 ] && [ "$misses" -ne 0 ]; then
    printf '\nroadmap: --strict failed (Drift, GAP or EMPTY above)\n' >&2
    exit 1
  fi
  exit 0
}

case "$cmd" in
  init)
    [ -f "$roadmap" ] && die "ROADMAP.md already exists at $roadmap"
    [ -f "$SKILL_DIR/templates/ROADMAP.md" ] || die "template missing: $SKILL_DIR/templates/ROADMAP.md"
    cp "$SKILL_DIR/templates/ROADMAP.md" "$roadmap" || die "cannot write $roadmap"
    printf 'roadmap: created %s\n' "$roadmap"
    compute >"$tmp/body.md"
    write_status "$tmp/body.md"
    finish "$tmp/body.md"
    ;;

  sync)
    [ -f "$roadmap" ] || die "no ROADMAP.md at $roadmap — run: roadmap.sh init"
    compute >"$tmp/body.md"
    write_status "$tmp/body.md"
    printf 'roadmap: wrote %s\n' "$roadmap"
    finish "$tmp/body.md"
    ;;

  *)
    die "unknown command: $cmd"
    ;;
esac
