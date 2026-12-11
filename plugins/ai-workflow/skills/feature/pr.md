# /feature — step 9: PR

Part of `/feature` (`SKILL.md` beside this file, whose mode table decides when
this phase runs). Files named below are beside this one.

## Input

`build.md`'s *Output*: a committed HEAD with a passing review recorded, the
approved plan text, the plan file path if one was saved or read, the final
test evidence, the review and QA outcomes with every decision the user made
on them, and the run facts step 9 reports (hands-off: with the `D<n>` list).

## 9. PR

Only after: code review passed, every QA finding dispositioned and every
Blocker decided (or QA skipped).

### Open the PR

**Review guide**: before opening the PR, run the `review-guide` skill. It
returns the Tier line and the Review guide. Pass it the default branch and the
plan source: the **Local plan copy**'s path (`SKILL.md`) of the plan this run
last wrote (1d or `plan.md` → *Rewrite*) or `--from-plan` read;
`--plan-reapproved` after a `--from-plan` step 2 re-approval; nothing
if no plan file was saved. Its paths are plain until the PR is open; then apply
its step 4 (links) with the PR URL before posting the first comment.

The PR description usually becomes the merge commit message: keep it short
and commit-ready. Pipeline details go in the first PR comment.

**PR description** (about 10–15 lines):
- **What and why**: requirements + approach in a few sentences, the decisions
  that shape the change (one line each), link to the source spec if any
- **Tier**: the Tier line `review-guide` returned
- **Test evidence**: one line, test count + result of the final full run (no
  suite: walkthroughs run + result, naming any waived)
- In the description only: no commit SHAs, no review/QA process narration, no
  instructions to the reviewer (the first comment has them)

**First PR comment**, posted right after opening the PR (e.g. `gh pr
comment`), written for a reviewer who did not follow the run, in this order:
1. **Summary**, 3–5 lines: the Tier in plain words (0: low risk; 1: an
   ordinary change; 2: high risk, so read with care), with the Tier line's
   reason; what needs the reviewer's attention (each
   exception below in a few words, hands-off: the `D<n>` count, or "nothing
   beyond the guide"); and `<a> files to read closely, <b> to skim`, the
   guide's counts. No links or paths
2. Hands-off only: **Decided without you** (below)
3. The **Review guide** `review-guide` returned (SHAs allowed). On a
   github.com PR with a non-empty *Read closely* or *Skim*, a guide with
   neither link lines nor a `Links: not computed` line is incomplete
4. **Review & QA outcome** (below)
5. **Plan ID → test table** (below), last and collapsed

No comments on the host → put them under `##` headings at the end of the
description, in the same order (plain paths, `<details>` blocks kept), and
tell the user to trim them at merge. `--from-plan`: the outcome section also
says: run from a saved plan via `--from-plan`, the `base-commit`, and whether
a re-critique ran; when it did, its verdict and one exception line per
amendment not applied (`build.md` → *Loading a saved plan*). No plan
file was saved (the user chose to continue) → say so there. Never put the
plan file's absolute path in the PR description or the first comment.

**Hands-off** (`SKILL.md`): open a draft (`gh pr create --draft`) when any
`D<n>` exists or the Tier line's tier is 2, and never mark it ready; no draft
possible → STOP per Rule 2, never a normal PR. **Decided without you**: one
line per `D<n>` with its fields (`SKILL.md`), material deviations first, else
`Hands-off run: no decisions were needed.` Review/QA outcome and the guide
cite the `D<n>`, not restate it.

**Review & QA outcome**, exceptions only. A clean result is one line of
counts; then one line per exception, each with what happened and who decided:
- **Review**: `Review: <verdict> after <r> round(s)`, plus, when the second
  reviewer (`build.md` step 4) ran, its finding count split into fixed and
  duplicates of a `code-critic` item. One line each for: a user-overridden
  FAIL; a `NEEDS_DECISION` or Open Question and the user's decision; a
  `/code-review` finding left unfixed and the user's decision; the user
  choosing to proceed without the second reviewer
- **QA**: `QA: <n> finding(s), <f> fixed`, or `QA skipped: no UI or API
  surface`. One line each for: a finding deferred (with task id) or ignored;
  a Blocker and the user's decision; a partial or skipped run and why.
  Describe in words; no `.qa-evidence/` paths

**Plan ID → test table**: inside `<details>` with `<summary>Plan <slug>:
<n> criteria and edge cases → tests</summary>`, blank lines as in the
guide's *Skim* block. One row per `AC-n` (plan's Approval Summary) and per
`EDGE-n` (plan's Edge Cases) with the criterion/edge case and its
`[AC-<slug>-n]`/`[EDGE-<slug>-n]`-tagged test(s), by test class or file
(method names only where needed; no suite: the walkthrough and its result).
Every ID has a row with at least one test or walkthrough

**Plan file**: after the PR opens, run `SKILL.md` → **Ownership check** on the
file at the path this run last wrote (1d or `plan.md` → *Rewrite*) or read
(`--from-plan`), then set the frontmatter's `consumed: <PR URL>` line
(replacing any existing one). A permission blocks the check's read or the
edit → report the PR URL and the block per Rule 2, with **Plan file
location**'s fix (`SKILL.md`). The check fails → ask. The edit fails → report
the PR URL and the failure per Rule 2. PR not opened → no marker

### After the PR is open

Any commit made once the PR is open (e.g. fixes after a review comment):
- Follow `build.md` step 6 (re-run step 3, commit, re-review, record) before
  pushing
- Then run `review-guide` again, passing the PR URL, and replace the Tier
  line and the guide, then update the comment's Summary and **Review & QA
  outcome** to match

## Output

- Open PR with the description and the first comment above
- The plan file marked consumed, if one was saved or read
