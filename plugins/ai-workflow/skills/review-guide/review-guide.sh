#!/bin/sh
# Computes the trustworthy parts of /feature's PR review guide. Read-only.
#
# Usage: sh review-guide.sh <default-branch> [<plan-file> | --plan-reapproved]
#        sh review-guide.sh --changed <default-branch>
#        sh review-guide.sh --areas
#        sh review-guide.sh --links <pr-url> <path>...
# Run inside the work tree (--links needs none). Prints markdown to stdout;
# /feature step 9 pastes it verbatim, last, in the review guide, which follows
# the summary in the PR's first comment (--links lines are entries the guide's author
# extends, see below).
#   <plan-file>        absolute path of the plan file inside the current work
#                      tree (/feature's local plan copy,
#                      .ai-workflow/plans/<slug>.md under the work tree root;
#                      in the main worktree, the saved plan itself), so a
#                      sandbox blocking reads outside the working directory
#                      does not hide it; the caller passes it, nothing is
#                      resolved here
#   --plan-reapproved  a --from-plan run was re-approved at step 2, so the saved
#                      plan is stale: the unplanned list is not computed
#   (no 2nd argument)  no plan file was saved
#   --changed          (first argument only) the full changed-file list, below
#   --areas            (first argument only) the Sensitive Areas check, below
#   --links            (first argument only) clickable file links, below
#
# Output, in order: a header (the base ref, origin/<default-branch> if it
# exists, else the local branch; merge-base; HEAD; the plan's basename, or
# "no plan file", "plan re-approved this run" or "plan file not readable");
# "Sensitive paths changed: <n> → floor 2" or "0 → none" (→ is U+2192), with
# the changed paths that match a Sensitive Area pattern; then, when they
# apply, the prose-only bullet count, "no patterns defined", mid-list bullets
# and patterns matching no file at HEAD; then "Unplanned changes", the changed
# paths the plan's "## Files" list did not name, and last "Unparsed plan Files
# bullets" if there are any. A part that cannot be computed says
# "not computed (<reason>)". Each non-empty path list (the sensitive matches,
# the unplanned paths) follows its count line inside a collapsed
# <details><summary>…</summary> block, with the blank lines GitHub needs
# around it, so the header, counts and warnings stay visible.
#
# Exit 0 whenever output was printed. Exit 1, "review-guide: <problem>" on
# stderr and nothing on stdout, for a usage error, no work tree, an
# unresolvable base, no merge-base or a failing git command.
#
# --changed: every changed path the review guide must list, from the same
# base, merge-base and diff as the PR mode (shared code). One header line,
# "Changed files: <n> — base `<ref>` · merge-base `<sha>` · HEAD `<sha>`",
# then the <n> paths, one per line, raw (no bullet, backticks or quoting).
# The guide's author reconciles its entries against <n> and checks the
# merge-base and HEAD against the PR mode's header; this output is never
# pasted into the guide. Exit codes as above.
#
# --areas: the doctor check behind /init-workflow. It reads the work tree's
# root AGENTS.md from disk (so it sees edits not yet committed) and checks the
# patterns against the files at HEAD, with the same parser and matching as the
# PR mode. It takes no other argument and diffs nothing. It prints the pattern
# count, the placeholder count, the prose-only bullets (informational: the
# review guide's author judges them, nothing path-checks them), then each
# issue: a bullet ending mid-list, a pattern matching no file at HEAD, a
# symlinked AGENTS.md (the PR mode reads the blob, so it finds no patterns),
# no commit at HEAD, and the most specific of no AGENTS.md, no "## Sensitive
# Areas" section or no areas at all. The last line is "Result: ok" with no
# issue, else "Result: <n> issue(s)". Exit codes as above, plus exit 1 for an
# unreadable AGENTS.md.
#
# --links: turns paths into links to their diff in the PR's "Files changed"
# view. A pure function of its arguments: it runs no git, needs no work tree
# and writes nothing. <pr-url> is the URL `gh pr create` prints, accepted only
# as https://github.com/<owner>/<repo>/pull/<digits> with at most one trailing
# "/" (owner and repo use A-Za-z0-9._-); the link is rebuilt from the parsed
# parts as <that PR>/changes#diff-<sha256 of the path>. The hash is of the
# exact path argument bytes (no "./" stripping, no URL-encoding), by sha256sum
# if found, else shasum -a 256. Prints one line per non-empty path, in order:
# "- [`<path>`](<link>)", or "- `<path>`" when no link can be made; then, only
# if any is plain, one line "Links: not computed (<reason>)" for a URL that is
# not a github.com PR URL or no hash tool, or "Links: not computed for <k>
# path(s) (hash tool failed)". Exit 0 whenever lines were printed. Exit 1, a
# usage line on stderr and nothing on stdout when no URL or no path follows.
# Pass paths as --changed prints them, never retyped. Known
# limitations: a path with a backtick breaks the code span; a path that is not
# in the PR's diff, or is a rename's old name, links to the top of the page;
# other hosts (GitHub Enterprise, GitLab) get plain paths; that GitHub hashes
# the raw path bytes is verified for ASCII paths only, and that anchors
# survive new commits is reasoned, not tested.
#
# Changed paths: git diff -z --no-renames --no-relative <merge-base> HEAD, so
# a rename is a delete plus an add (a planned MOVE lists both paths), and
# paths are repo-relative from any subdirectory. Every path list (that diff
# and ls-tree) is read with -z, so git never quotes a path; no git config is
# overridden for it. A path containing a newline is split into two lines (a
# known limitation). --no-relative needs git 2.28 or later; older git fails
# with "git diff failed".
#
# Plan parsing: skip the leading frontmatter; ignore fenced blocks; stop at a
# line starting "# Plan-critic review"; read the "## Files" section's
# column-0 bullets "- NEW|EDIT|DELETE|MOVE <path>" (first backticked token,
# else first bare token; MOVE takes both paths). Other bullets are "unparsed".
#
# Sensitive Areas: the "## Sensitive Areas" section of AGENTS.md, in both the
# merge-base and HEAD versions, so the floor only goes up. Each column-0 bullet
# starts with its path pattern(s) in backticks, separated by "," or " / " or a
# space; only that leading run counts. Patterns are repo-relative and anchored
# at the repo root (a bare name matches only at the root; use */name for any
# depth). A pattern also covers everything under it. * matches any characters
# including /; ? and [...] work as in a shell, byte-wise (LC_ALL=C); ** matches
# zero or more directories (a/**/b matches a/b). A bullet with no leading pattern is
# "prose-only": counted, not checked. A pattern matching no file at HEAD is
# listed, since a typo would otherwise under-report silently.
#
# The awk is POSIX awk without regex intervals or character classes: mawk
# (the default on Debian and Ubuntu) does not support them.
#
# Known limitations: if AGENTS.md is a symlink, git show prints the link
# target and no patterns are found (the output says so); fence tracking
# ignores marker type and length, so nested fences in a plan can end a skip
# early; the zero-match check is a shell loop over patterns x files, slow on
# very large repos; only tested with macOS awk.

set -eu
LC_ALL=C
export LC_ALL

die() {
    echo "review-guide: $*" >&2
    exit 1
}

tab=$(printf '\t')

parse_areas() {
    awk '
    function emit(tok, disp,    g1, g2) {
        sub(/^\.\//, "", tok); sub(/^\//, "", tok); sub(/\/+$/, "", tok)
        if (tok == "") return
        g1 = tok; gsub(/\*\*/, "*", g1)
        g2 = tok; gsub(/\/\*\*\//, "/", g2); sub(/^\*\*\//, "", g2); gsub(/\*\*/, "*", g2)
        print "P\t" disp "\t" g1 "\t" g2
    }
    function bullet(text,    e, tok, n, last, sep) {
        sub(/^ +/, "", text)
        if (substr(text, 1, 5) == "[TODO") { todo++; return }
        if (substr(text, 1, 1) != "`") { prose++; print "Q\t" NR "\t" text; return }
        while (substr(text, 1, 1) == "`") {
            e = index(substr(text, 2), "`")
            if (e == 0) break
            tok = substr(text, 2, e - 1); text = substr(text, e + 2)
            if (tok ~ /^\[TODO/) { if (n == 0) todo++; return }
            if (tok != "") { emit(tok, tok); n++; last = tok }
            sep = 0
            if (match(text, /^ *, */)) sep = 1
            else if (match(text, /^ +\/ +/)) sep = 1
            else if (match(text, /^ +\/ *$/)) sep = 1
            else if (match(text, /^ +/)) sep = 0
            else break
            text = substr(text, RLENGTH + 1)
        }
        if (sep && text == "" && n > 0) print "M\t" last
    }
    {
        line = $0; out = ""
        while (1) {
            if (cm) {
                i = index(line, "-->")
                if (i == 0) { line = ""; break }
                line = substr(line, i + 3); cm = 0
            } else {
                i = index(line, "<!--")
                if (i == 0) break
                out = out substr(line, 1, i - 1); line = substr(line, i + 4); cm = 1
            }
        }
        line = out line
    }
    line ~ /^## Sensitive Areas/ { sec = 1; seen = 1; next }
    line ~ /^## / { sec = 0; next }
    sec && line ~ /^[-*] / { bullet(substr(line, 3)) }
    END { print "X\t" prose + 0; print "Y\t" todo + 0 "\t" seen + 0 }
    '
}

parse_plan() {
    awk '
    function entry(l,    t, tag, rest, p1, p2, a, n, i, q) {
        if (!match(l, /^[-*] +(NEW|EDIT|DELETE|MOVE) +/)) { bad++; return }
        t = substr(l, RSTART, RLENGTH); rest = substr(l, RLENGTH + 1)
        sub(/^[-*] +/, "", t); sub(/ +$/, "", t); tag = t
        if (substr(rest, 1, 1) == "`") {
            q = index(substr(rest, 2), "`")
            if (q > 0) { p1 = substr(rest, 2, q - 1); rest = substr(rest, q + 2) }
            if (tag == "MOVE" && (q = index(rest, "`")) > 0) {
                rest = substr(rest, q + 1)
                if ((q = index(rest, "`")) > 0) p2 = substr(rest, 1, q - 1)
            }
        } else {
            n = split(rest, a, / +/)
            p1 = a[1]; sub(/:$/, "", p1)
            if (tag == "MOVE") for (i = 1; i < n; i++) if (a[i] == "→") { p2 = a[i + 1]; sub(/:$/, "", p2); break }
        }
        sub(/^\.\//, "", p1); sub(/^\.\//, "", p2)
        if (p1 == "") { bad++; return }
        parsed++; print "F\t" p1
        if (p2 != "") print "F\t" p2
    }
    NR == 1 && $0 == "---" { fm = 1; next }
    fm { if ($0 == "---") fm = 0; next }
    $0 ~ /^[ \t]*(```|~~~)/ { fence = !fence; next }
    fence { next }
    $0 ~ /^# Plan-critic review/ { exit }
    $0 ~ /^#+ / {
        if (sec) { sec = 0; done = 1 }
        if (!done && $0 ~ /^## Files([ \t].*)?$/) { sec = 1; seen = 1 }
        next
    }
    sec && $0 ~ /^[-*] / { entry($0) }
    END { print "S\t" seen + 0 "\t" parsed + 0 "\t" bad + 0 }
    '
}

# matches <path> <glob>: the glob names the path or a parent of it
matches() {
    case $1 in
    $2 | $2/*) return 0 ;;
    esac
    return 1
}

# zlist <subcommand> <arg>...: runs "git <subcommand> -z <arg>..." and prints
# its paths one per line. It adds -z itself, so no caller can forget it. The
# pipe through tr would hide git's exit status (POSIX sh has no pipefail), so
# a "/" line is appended only when git succeeds, and checked and stripped here:
# a repo-relative path is never "/", so a failing git cannot fake it. Returns
# 1 when it is missing. Never "simplify" this into a bare pipe.
zlist() {
    zl_sub=$1
    shift
    zl_out=$({ git "$zl_sub" -z "$@" && printf '/'; } | tr '\000' '\n') || return 1
    case $zl_out in
    /) return 0 ;;
    *"
/") printf '%s\n' "${zl_out%"
/"}" ;;
    *) return 1 ;;
    esac
}

# resolve_base <default-branch>: the PR mode's and --changed's shared base.
# Sets ref (origin/<branch> if it exists, else <branch>), mb, mb_short,
# head_short and changed (the changed paths, merge-base to HEAD).
resolve_base() {
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "not inside a git work tree"
    if git rev-parse --verify -q "refs/remotes/origin/$1^{commit}" >/dev/null 2>&1; then
        ref="origin/$1"
    elif git rev-parse --verify -q "$1^{commit}" >/dev/null 2>&1; then
        ref=$1
    else
        die "cannot resolve base '$1'"
    fi
    mb=$(git merge-base "$ref" HEAD 2>/dev/null) || die "no merge base between $ref and HEAD"
    mb_short=$(git rev-parse --short "$mb") || die "cannot resolve merge base"
    head_short=$(git rev-parse --short HEAD) || die "cannot resolve HEAD"
    changed=$(zlist diff --no-renames --no-relative --name-only "$mb" HEAD) || die "git diff failed"
}

usage="usage: sh review-guide.sh <default-branch> [<plan-file>|--plan-reapproved] | --changed <default-branch> | --areas | --links <pr-url> <path>..."

# unmatched: sets zero to a "Pattern matches no file at HEAD" line for each
# pattern in $pats that no path in $files matches (a global, set directly)
unmatched() {
    zero=""
    while IFS=$tab read -r kind disp g1 g2; do
        [ "$kind" = P ] || continue
        found=0
        while IFS= read -r f; do
            if matches "$f" "$g1" || matches "$f" "$g2"; then
                found=1
                break
            fi
        done <<EOF
$files
EOF
        [ "$found" = 1 ] || zero="${zero}Pattern matches no file at HEAD: \`$disp\`
"
    done <<EOF
$pats
EOF
}

if [ "${1-}" = --links ]; then
    [ $# -ge 3 ] || die "usage: sh review-guide.sh --links <pr-url> <path>..."
    url=${2%/}
    shift 2
    ok=0
    rest=${url#https://github.com/}
    case $rest in
    "$url") ;;
    */*/pull/*)
        owner=${rest%%/*}
        t=${rest#*/}
        repo=${t%%/*}
        t=${t#*/}
        num=${t#*/}
        case $owner$repo in
        "" | *[!A-Za-z0-9._-]*) ;;
        *)
            if [ -n "$owner" ] && [ -n "$repo" ] && [ "${t%%/*}" = pull ]; then
                case $num in
                "" | *[!0-9]*) ;;
                *) ok=1 ;;
                esac
            fi
            ;;
        esac
        ;;
    esac
    tool=""
    if command -v sha256sum >/dev/null 2>&1; then
        tool=sha256sum
    elif command -v shasum >/dev/null 2>&1; then
        tool="shasum -a 256"
    fi
    failed=0
    for p in "$@"; do
        [ -n "$p" ] || continue
        h=""
        if [ "$ok" = 1 ] && [ -n "$tool" ]; then
            h=$(printf '%s' "$p" | $tool 2>/dev/null) || h=""
            h=${h%% *}
            case $h in
            *[!0-9a-f]*) h="" ;;
            esac
            [ ${#h} -eq 64 ] || h=""
            [ -n "$h" ] || failed=$((failed + 1))
        fi
        if [ -n "$h" ]; then
            printf '%s\n' "- [\`$p\`](https://github.com/$owner/$repo/pull/$num/changes#diff-$h)"
        else
            printf '%s\n' "- \`$p\`"
        fi
    done
    if [ "$ok" = 0 ]; then
        echo "Links: not computed (not a github.com pull request URL)"
    elif [ -z "$tool" ]; then
        echo "Links: not computed (no sha256sum or shasum)"
    elif [ "$failed" -gt 0 ]; then
        echo "Links: not computed for $failed path(s) (hash tool failed)"
    fi
    exit 0
fi

if [ "${1-}" = --changed ]; then
    [ $# -eq 2 ] || die "$usage"
    resolve_base "$2"
    n=$(printf '%s\n' "$changed" | awk '$0 != "" { c++ } END { print c + 0 }')
    printf '%s\n' "Changed files: $n — base \`$ref\` · merge-base \`$mb_short\` · HEAD \`$head_short\`"
    [ -z "$changed" ] || printf '%s\n' "$changed"
    exit 0
fi

if [ "${1-}" = --areas ]; then
    [ $# -eq 1 ] || die "$usage"
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "not inside a git work tree"
    top=$(git rev-parse --show-toplevel) || die "cannot resolve the work tree root"
    agents="$top/AGENTS.md"
    files=""
    nocommit=0
    if git rev-parse --verify -q "HEAD^{commit}" >/dev/null 2>&1; then
        head_short=$(git rev-parse --short HEAD) || die "cannot resolve HEAD"
        files=$(zlist ls-tree -r --full-tree --name-only HEAD) || die "git ls-tree failed"
        where="files at HEAD \`$head_short\`"
    else
        nocommit=1
        where="no commit at HEAD"
    fi
    exists=0
    symlink=0
    rec=""
    if [ -e "$agents" ] || [ -L "$agents" ]; then
        { [ -f "$agents" ] && [ -r "$agents" ]; } || die "AGENTS.md is not a readable file"
        exists=1
        [ ! -L "$agents" ] || symlink=1
        rec=$(parse_areas <"$agents")
    fi
    pats=$(printf '%s\n' "$rec" | grep '^P' | sort -u || true)
    npats=$(printf '%s\n' "$pats" | awk 'NF { c++ } END { print c + 0 }')
    prose=$(printf '%s\n' "$rec" | awk -F'\t' '$1 == "X" { n = $2 } END { print n + 0 }')
    todo=$(printf '%s\n' "$rec" | awk -F'\t' '$1 == "Y" { n = $2 } END { print n + 0 }')
    seen=$(printf '%s\n' "$rec" | awk -F'\t' '$1 == "Y" { n = $3 } END { print n + 0 }')
    mids=$(printf '%s\n' "$rec" | awk -F'\t' '$1 == "M" { print "Sensitive Areas bullet ends mid-list: `" $2 "`" }')
    zero=""
    [ "$nocommit" = 1 ] || unmatched
    issues=0
    out="**Sensitive Areas check by review-guide.sh** — \`AGENTS.md\` (work tree) · $where

Patterns: $npats
"
    [ "$todo" = 0 ] || out="${out}Placeholder bullets: $todo
"
    if [ "$prose" != 0 ]; then
        out="${out}Prose-only bullets: $prose (judged by the agent in the review guide, not path-checked)
"
        out="${out}$(printf '%s\n' "$rec" | awk -F'\t' '$1 == "Q" { print "Prose-only bullet, line " $2 ": " substr($0, length($1) + length($2) + 3) }')
"
    fi
    if [ -n "$mids" ]; then
        out="${out}$mids
"
        issues=$((issues + $(printf '%s\n' "$mids" | awk 'END { print NR }')))
    fi
    if [ -n "$zero" ]; then
        out="${out}$zero"
        issues=$((issues + $(printf '%s' "$zero" | awk 'END { print NR }')))
    fi
    if [ "$symlink" = 1 ]; then
        out="${out}AGENTS.md is a symlink; PR mode cannot read it, so the floor will not fire
"
        issues=$((issues + 1))
    fi
    if [ "$exists" = 0 ]; then
        out="${out}No AGENTS.md at the repo root
"
        issues=$((issues + 1))
    elif [ "$seen" = 0 ]; then
        out="${out}No \"## Sensitive Areas\" section in AGENTS.md
"
        issues=$((issues + 1))
    elif [ "$npats" = 0 ] && [ "$prose" = 0 ]; then
        out="${out}No Sensitive Areas defined
"
        issues=$((issues + 1))
    fi
    if [ "$nocommit" = 1 ]; then
        out="${out}Patterns not checked against files: no commit at HEAD
"
        issues=$((issues + 1))
    fi
    if [ "$issues" = 0 ]; then
        out="${out}Result: ok
"
    else
        out="${out}Result: $issues issue(s)
"
    fi
    printf '%s' "$out"
    exit 0
fi

[ $# -ge 1 ] && [ $# -le 2 ] || die "$usage"
plan_arg=${2-}

resolve_base "$1"
files=$(zlist ls-tree -r --full-tree --name-only HEAD) || die "git ls-tree failed"

head_rec=""
base_rec=""
if git cat-file -e HEAD:AGENTS.md 2>/dev/null; then
    head_rec=$(git show HEAD:AGENTS.md | parse_areas)
fi
if git cat-file -e "$mb:AGENTS.md" 2>/dev/null; then
    base_rec=$(git show "$mb:AGENTS.md" | parse_areas)
fi
pats=$(printf '%s\n%s\n' "$head_rec" "$base_rec" | grep '^P' | sort -u || true)
prose=$(printf '%s\n' "$head_rec" | awk -F'\t' '$1 == "X" { n = $2 } END { print n + 0 }')
mids=$(printf '%s\n' "$head_rec" | awk -F'\t' '$1 == "M" { print $2 }')

hits=""
nhits=0
while IFS= read -r p; do
    [ -n "$p" ] || continue
    found=0
    while IFS=$tab read -r kind disp g1 g2; do
        [ "$kind" = P ] && [ "$found" = 0 ] || continue
        if matches "$p" "$g1" || matches "$p" "$g2"; then
            found=1
            hits="$hits- \`$p\` matches \`$disp\`
"
            nhits=$((nhits + 1))
        fi
    done <<EOF
$pats
EOF
done <<EOF
$changed
EOF

unmatched

plan_label="no plan file"
reason="no plan file"
planned=""
unparsed=0
case $plan_arg in
"") ;;
--plan-reapproved)
    plan_label="plan re-approved this run"
    reason="plan re-approved this run; the saved plan is the pre-deviation version"
    ;;
*)
    if [ -f "$plan_arg" ] && [ -r "$plan_arg" ]; then
        plan_label="plan \`$(basename "$plan_arg")\`"
        rec=$(parse_plan <"$plan_arg")
        seen=$(printf '%s\n' "$rec" | awk -F'\t' '$1 == "S" { print $2 }')
        parsed=$(printf '%s\n' "$rec" | awk -F'\t' '$1 == "S" { print $3 }')
        unparsed=$(printf '%s\n' "$rec" | awk -F'\t' '$1 == "S" { print $4 }')
        if [ "$seen" != 1 ]; then
            reason='no "## Files" section in the plan text'
        elif [ "$parsed" = 0 ]; then
            reason='no parseable entries in "## Files"'
        else
            reason=""
            planned=$(printf '%s\n' "$rec" | awk -F'\t' '$1 == "F" { print $2 }')
        fi
    else
        plan_label="plan file not readable"
        reason="plan file not readable"
    fi
    ;;
esac

out="**Computed by review-guide.sh** — base \`$ref\` · merge-base \`$mb_short\` · HEAD \`$head_short\` · $plan_label

"
if [ "$nhits" -gt 0 ]; then
    out="${out}Sensitive paths changed: $nhits → floor 2

<details><summary>Sensitive paths ($nhits)</summary>

$hits
</details>

"
else
    out="${out}Sensitive paths changed: 0 → none
"
fi
[ "$prose" = 0 ] || out="${out}Not path-checked: $prose prose-only Sensitive Areas bullet(s)
"
[ -z "$pats" ] && out="${out}No Sensitive Area patterns defined; not re-checked
"
[ -z "$mids" ] || out="${out}$(printf '%s\n' "$mids" | while IFS= read -r m; do printf 'Sensitive Areas bullet ends mid-list: `%s`\n' "$m"; done)
"
out="$out$zero
"
if [ -n "$reason" ]; then
    out="${out}Unplanned changes: not computed ($reason)
"
else
    unplanned=""
    nun=0
    while IFS= read -r p; do
        [ -n "$p" ] || continue
        if ! printf '%s\n' "$planned" | grep -Fxq -- "$p"; then
            unplanned="$unplanned- \`$p\`
"
            nun=$((nun + 1))
        fi
    done <<EOF
$changed
EOF
    if [ "$nun" -gt 0 ]; then
        out="${out}Unplanned changes: $nun

<details><summary>Unplanned paths ($nun)</summary>

$unplanned
</details>

"
    else
        out="${out}Unplanned changes: none
"
    fi
    [ "$unparsed" = 0 ] || out="${out}Unparsed plan Files bullets: $unparsed
"
fi
printf '%s' "$out"
