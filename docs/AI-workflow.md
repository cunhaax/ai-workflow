# AI-Assisted Development Workflow Guide

## Overview

This repo structures AI-assisted development as a real dev team: a **planner**,
a **plan critic**, a **code critic**, and **QA**, each in its own context
window, backed by one shared copy of the standards they apply — plus
deterministic gates below the LLM layer so the load-bearing rules don't rely
on anyone re-verifying them by hand. Implementation itself is *not*
delegated — the main agent plays the developer; sub-agents plan, critique,
and review.

Distributed as a single Claude Code plugin from `plugins/ai-workflow/` in
this repo's source — deliberately **Claude-native** (sub-agents, skills, the
`skills:` preload), with no portability layer. `AGENTS.md` still gives
baseline, cross-tool project context, but the deep agent/skill definitions
are Claude-specific.

> A project that scaffolds from this plugin starts with project-specific
> rules, commands, and product context left as placeholders in project-owned
> files — `AGENTS.md`, `docs/agent-rules/`, `docs/product-context/` (search
> for `[` and `TODO`). The skills and sub-agents themselves are
> project-agnostic and need no editing. See `README.md` for installing and
> adapting.

## Repository Structure

Shape of a project *after* installing the plugin and running `/init-workflow`:

```
project-root/
├── AGENTS.md                              # Lean project guide (canonical)
├── CLAUDE.md                              # Thin: imports AGENTS.md via `@AGENTS.md`
├── .claude/
│   └── settings.json                      # Permission rules guarding the review gate
├── githooks/
│   └── pre-push                           # Review gate: blocks unreviewed commits and direct pushes to the default branch
├── scripts/
│   ├── review-ok.sh                       # Records a passing review for the current HEAD
│   └── check-hook-status.sh               # Reports whether the pre-push gate is actually wired up
├── docs/
│   ├── adr/                               # Architecture Decision Records
│   ├── agent-rules/                       # Project-owned skill extensions (read at runtime) —
│   │   ├── code-critic.md                 #   review rules + privacy anchors — Step 4 creates
│   │   └── plan-critic.md                 #   risk lenses — these two conditionally, see below
│   └── product-context/                   # Product vision, strategy, requirements
├── .gitignore                             # /init-workflow creates/appends this
└── src/<module>/AGENTS.md                 # Optional, NOT scaffolded — add these yourself
```

The canonical enumeration of what `/init-workflow` scaffolds is
`plugins/ai-workflow/skills/init-workflow/templates/` itself, not this tree —
this diagram is for human orientation and must stay in sync with
`templates/` (`AGENTS.md` Rule 5 in this repo requires it). Every file's own
destination gates its own scaffolding independently — a project that already
has its own `AGENTS.md` still gets the review gate (and vice versa).
`.claude/settings.json` is merged rather than overwritten if a project-scope
install already created it; the three gate files (`githooks/pre-push`,
`scripts/review-ok.sh`, `scripts/check-hook-status.sh`) are each checked for
their own identity before being scaffolded, never silently overwritten.
`docs/agent-rules/code-critic.md`/`plan-critic.md` are the one exception:
`/init-workflow` asks first whether the project already has equivalent docs
elsewhere and points `AGENTS.md` there instead of writing these two, if so
— see that skill's own Step 4 for the full logic.

The plugin itself (`plugins/ai-workflow/agents/`, `plugins/ai-workflow/skills/`)
is **not** vendored into the project — it lives wherever Claude Code resolves
the installed plugin's files. This guide isn't part of that payload either;
it's linked from `plugin.json`'s `homepage` field.

This repo (the plugin's own source) is the one exception: it carries the
plugin's real source *and*, side by side, its own real `AGENTS.md`/`CLAUDE.md`/
`.claude/settings.json`/`docs/agent-rules/*`, because it's a real project in
its own right. It does **not** carry project-local `.claude/skills/`/
`.claude/agents/` copies of its own tooling — tried and rejected, since with
the plugin also installed globally, Claude Code would show both bare
`/feature` and `/ai-workflow:feature` at once with no way to know if they'd
drifted. To dogfood `/feature` etc. on this repo, install the plugin the
same way any consumer would.

## The Three Layers: Skills, Sub-agents, Slash Commands

- **Skills** (`plugins/ai-workflow/skills/<name>/SKILL.md`) are the reusable
  knowledge — standards, checklists, rules, templates. **No orchestration
  concerns** — which is what lets one file back two consumers at once.
- **Sub-agents** (`plugins/ai-workflow/agents/<name>.md`) compose a skill with
  orchestration: frontmatter sets the tools/model/effort the
  agent runs with and **preloads the skill** via `skills:` (Claude Code
  injects the full skill body at startup — sub-agents don't inherit skills
  from the parent conversation); the body is a one-line pointer to the skill,
  plus any limits specific to the agent (e.g. `code-critic`'s read-only Bash).
  The skill itself carries the input, steps, and output.
- **Slash commands** are the skills invoked directly (`/plan-draft`,
  `/code-critic`, …) for ad-hoc use, skipping orchestration. `/feature` is
  the exception — its skill *is* the full orchestrated workflow.

One copy of the knowledge backs both a sub-agent (via preload) and its
matching slash command — nothing is duplicated, nothing can drift.

**Where project-specific content lives.** The skills are project-agnostic:
they name the project's commands, app URL, and default branch *by role*
from `AGENTS.md` → *Commands*, and read the project's own review rules and
risk lenses at runtime from whatever file `AGENTS.md`'s *Review & Planning
Guidance* section names — falling back to `docs/agent-rules/<skill>.md` if
that section is absent or incomplete, and to base rules alone if nothing is
found either way (code-critic states the absence rather than skipping
silently). This indirection means a project can point at a doc it already
had — a style guide, `CONTRIBUTING.md` — instead of duplicating content; see
*Installing and updating the plugin* for how `/init-workflow` decides which
applies. It's also what makes the skills portable as a single plugin rather
than a per-project copy.

Module-level `AGENTS.md` files are the place for constraints in critical
areas (auth, payments) where mistakes are expensive. `docs/adr/` holds
Architecture Decision Records; `docs/product-context/` holds the product
vision/strategy the planner and plan-critic ground their work in. Plans are
never committed — the planner returns plan text to the main agent, which
presents it via plan mode. The plan is one document with a fixed layout from
`plan-draft`'s template, filled in place (the planner writes the plan sections
and `## Delta`, `/feature` the two critique slots and the frontmatter), so
what is approved is what is saved. Every `/feature` run that plans saves the
approved plan (`--plan-only` then stops): it goes to `.ai-workflow/plans/<slug>.md` under
the main worktree, in the local-only `.ai-workflow/` folder that ignores
itself through its own `.gitignore`;
its frontmatter `tier:` copies the approved
plan's Tier. A substantive re-approval later in the same run rewrites it.
`/feature --from-plan <slug>` later runs a saved plan from a feature branch in
any worktree, reading it by absolute path. Plain and `--from-plan` runs mark
it `consumed: <PR URL>` once the PR opens (deleting it is a manual `rm`).

From a linked worktree, `<main-worktree>/.ai-workflow/` is outside the
working directory: `permissions.blockReadsOutsideWorkingDirectories` and
`blockWritesOutsideWorkingDirectories` stop the file tools there, and the
Bash sandbox stops Bash. Grant it per repo by adding
`<main-worktree>/.ai-workflow` to `permissions.additionalDirectories` in the
main checkout's untracked `.claude/settings.local.json`: linked-worktree
sessions were observed to load that file and to apply the entry without a
restart (observed, not documented by Claude Code; create the
folder first if it doesn't exist yet; a grant on a missing folder is
unverified). `/add-dir <main-worktree>/.ai-workflow` grants it for one
session. Never grant it in user-level settings, which would open the repo's
plans to every project. The grant doesn't reach sandboxed Bash, so
whenever a run writes or loads a plan it also writes a *local plan copy* in
the current worktree's own `.ai-workflow/plans/`, which the `review-guide`
script reads (in the main worktree, the plan file itself); the copy is never
read back or marked consumed. Without the grant `/feature` stops and names
this fix, and `/init-workflow` run from a linked worktree checks it ahead of
time. Before 1.16.0, plans lived in `.workflow-plans/`: `/init-workflow`
detects that folder and prints the commands to move it, nothing reads plans
from the old path, and any `permissions.allow` rule or `additionalDirectories`
entry naming it needs updating. `/workflow-retro` and `/workflow-inspect`,
which wrote and read logs (in `.workflow-log/`, from 1.16.0 in
`.ai-workflow/logs/`), were removed in 2.0.0; nothing reads either folder, and
both can be deleted.

## AGENTS.md

Contains the project overview, essential commands, and a reference to the
installed workflow plugin — not the workflow's own steps or standards,
which live in the plugin's skills. Reference them by role, not by a
hardcoded path (this template's own plugin happens to keep its skills at
`plugins/ai-workflow/skills/`, but that's an implementation detail a
project's `AGENTS.md` shouldn't depend on).

```markdown
# Project Name

## Overview
Brief description of the project, its purpose, and how it fits into the broader system.

## Tech Stack
- Language/framework versions, key dependencies, infrastructure

## Commands
- `[BUILD_CMD]` — Build the project
- `[TEST_CMD]` — Run all tests
- `[CHECK_CMD]` — All checks incl. tests
- `[RUN_CMD]` — Dev server (serves at `[APP_URL]`)
- default branch: `[DEFAULT_BRANCH]`

## Project Structure
- `src/api/` — HTTP handlers, request/response types
- `src/domain/` — Business logic, domain models
- `src/infra/` — Database, external service clients

## Key Context
- Product vision, strategy, requirements: `docs/product-context/`
- Architecture Decision Records: `docs/adr/`
- Sub-agents and skills: supplied by the installed AI workflow plugin

## Review & Planning Guidance
- Code review guidance: `docs/agent-rules/code-critic.md`
- Planning guidance: `docs/agent-rules/plan-critic.md`

## Workflow for New Features
Use the `/feature` slash command to trigger the full workflow (plan, critique,
implement, review, QA) with explicit gates between steps. See the installed
plugin's own documentation for the complete definition.
```

Keep `CLAUDE.md` thin, importing `AGENTS.md` with `@AGENTS.md` (this repo's
own approach) rather than a symlink — a single file under two names confuses
agents about which is canonical.

## The Skills

Each summary below is a pointer — the linked `SKILL.md` is the source of
truth. Keep each one focused (Claude Code recommends under ~500 lines; move
bulky reference material into sibling files in the skill's directory).

### `plugins/ai-workflow/skills/plan-draft/SKILL.md` — `/plan-draft`

Produces the implementation plan before any code is written. Its template
covers the whole plan document: frontmatter, a `## Delta` of what changed
since the version last shown, the plan sections, and slots for the
plan-critic's verdict and full review. Opens with a
phone-sized **Approval Summary**, pins a **Contract** section before the
Approach, and treats **tests as the plan's deterministic oracle** — every
user-visible claim maps to a committed test tagged `[AC-<slug>-n]`, and every
edge case to one tagged `[EDGE-<slug>-n]`. The planner picks the `<slug>` once
(ticket ID plus a short feature name, unique across the test suite) and records
it in the plan's Approval Summary; manual "try X, confirm Y" checklists are
banned, except in a project whose `AGENTS.md` says it has no automated test
suite, where each tagged entry is a scripted walkthrough that `/feature`
runs and records in place of the test run. That record is self-reported: the
agent that implemented the change also runs the walkthroughs, and
`code-critic` only reads the result, so it is weaker evidence than a committed
test. Ambiguities surface as `NEEDS_DECISION` in the plan text, never as
questions from inside a sub-agent. (Named
`plan-draft`, not `plan`, to avoid colliding with Claude Code's built-in
plan-mode command.) The Approval Summary also states a risk **Tier** (0/1/2)
with the reason that set it, and Files lists every file by exact
repo-relative path.

### `plugins/ai-workflow/skills/plan-critic/SKILL.md` — `/plan-critic`

Attacks a **draft plan** before it becomes commitment — a wrong plan means
downstream review and QA mostly verify that the wrong thing was built
correctly. Four mandatory methods (pre-mortem, inversion, load-bearing
assumptions, consistency with ADRs/product intent), each producing findings
or an explicit "no concerns, because…". Never rewrites the plan — suggestions
go in their own section; the developer decides. Project-specific risk
lenses live wherever `AGENTS.md`'s *Review & Planning Guidance* points
(defaulting to `docs/agent-rules/plan-critic.md`).

### `plugins/ai-workflow/skills/code-critic/SKILL.md` — `/code-critic`

Reviews the diff adversarially (assume something is wrong; a clean review
must document its disconfirmation attempt). It **owns test completeness** —
`/adversarial-qa` is exploratory, so verifying committed tests cover the
plan *and* the branches/boundaries the plan never enumerated lives here —
and its verdicts (`PASS` / `PASS (N/A)` / `FAIL` / `NEEDS_DECISION` / Open
Question) are what `/feature`'s gates key on. Base standards and privacy
rules live in the skill; project-specific rules and privacy anchors live
wherever `AGENTS.md`'s guidance section points (defaulting to
`docs/agent-rules/code-critic.md`). Any mechanically checkable rule should
graduate to a build-enforced test (next section), after which the reviewer
only checks the diff doesn't weaken it. The skill's base standards are
deliberately short: it assumes general review practice and states only the
calibrations that set a verdict (what is `FAIL` vs `NEEDS_DECISION`, which
test gaps block). The three privacy fitness tests it names are backlog items
for any project holding personal data, not per-PR prose; consent, retention
and data classification are product flows built as tasks, not per-PR review
items.

## Deterministic Enforcement — Below the LLM Layer

Instructions alone drift; three mechanisms enforce the load-bearing gates
mechanically. Two of the three only hold if the all-checks command actually
runs somewhere — `/feature` itself only runs the test command (Step 3),
never all-checks, so making that command run (locally, in a git hook, in
your own CI — whatever fits your project) is on you, not this plugin:

- **Architecture / fitness tests** encode mechanically checkable review
  rules as build failures (layer direction, banned APIs, required
  registrations, reserved route segments, …). code-critic verifies only
  that a diff doesn't *weaken* these tests, never re-derives the rules by
  hand. Start with the layer rule, below. <!-- [TODO: add fitness tests for
  your stack and list them as build-enforced rules in your code review
  guidance file.] -->
- **The pre-push review gate** (`githooks/pre-push`, enabled once per clone
  via `git config core.hooksPath githooks`): after a passing code-critic
  review (no unresolved FAIL items — a FAIL the user explicitly overrides
  counts as resolved), the agent records the reviewed HEAD with
  `scripts/review-ok.sh`; the hook refuses to push any other commit, so
  post-review changes force a re-review. Human bypass: `git push
  --no-verify`. The hook deterministically enforces **freshness** (the
  pushed commit is exactly the reviewed one), not the review's **verdict**
  — `review-ok.sh` records whatever it's told. The verdict is covered by
  the human merge review (recording a pass does not prompt, so unattended
  and parallel runs don't stall; the bypass flags are denied to agents via
  `.claude/settings.json`, best-effort), and `review-ok.sh` warns whenever
  `scripts/check-hook-status.sh` reports the gate isn't actually active —
  not just an unset `core.hooksPath`, but a foreign hook occupying the spot
  too. The same hook also refuses direct pushes to (and deletion of) the
  remote's default branch, so it is meant to change only through a PR even
  without server-side branch protection. The branch is read from the local
  `refs/remotes/<remote>/HEAD`, falling back to origin's. `git clone` sets
  it and `git fetch` never updates it, so after the remote's default branch
  is renamed, run `git remote set-head origin --auto`; if neither is set,
  both `main` and `master` are protected. `ALLOW_DEFAULT_BRANCH_PUSH=1 git
  push` lifts the block; a push still needs a recorded review, a deletion
  does not, and like the other bypasses it is denied to agents via
  `.claude/settings.json`. `--no-verify` and `SKIP_REVIEW_GATE=1` skip both checks. (CI,
  if your project runs it, is further independent evidence that
  tests pass on the pushed state — but wiring that up is your project's own
  responsibility; this workflow's job ends at producing a well-vetted PR.)
- **Secret and dependency scanning** — wire a secret scanner (e.g. gitleaks)
  and a dependency audit into the all-checks command, so committed
  credentials and known-vulnerable dependencies are a build failure, not a
  matter of reviewer attention. <!-- [TODO: add a secret scanner and a
  dependency audit for your stack to the all-checks command.] -->

Deferred QA findings live as tracker tasks tagged **`known-issue`** — not in
the repo, not in session memory — so every agent and session sees the same
triage state. They use the project's tracker as configured in `AGENTS.md` →
*Task Tracking*'s two QA-finding bullets, or GitHub issues via `gh` when
that section, or those specific bullets, are absent, left as a `[TODO:]`
placeholder, or set to `none`. A bullet naming a real command or tool call
an agent can't run is never silently replaced by `gh` — that would query the
wrong tracker. `/feature` stops the whole lifecycle at that point (Rule 2 —
it is mid-pipeline, about to relay findings and open a PR); a standalone
`/adversarial-qa` pass reports it under *Blockers* and continues, since the
rest of the exploration still has value without the known-issues check.

### Your first fitness test: the layer rule

The highest-value fitness test is the **layer-dependency rule** — violations
are invisible in a diff (an `import` line looks harmless) but erode the
architecture over time. Universal, regardless of stack:

- **`domain` must not depend on `api`** — the core is independent of delivery.
- **`api` and `infra` must not depend on each other** — sibling outer layers stay decoupled.
- **No package cycles.**
- **`domain`↔`infra` is a convention choice** — forbid it for clean/hexagonal; allow it for traditional layered. Pick one.

Enforce it with the real dependency-analysis tool for your stack — never a
text/grep check, which can't see package semantics or cycles, and a gate
you can't fully trust defeats the purpose (a false green is worse than an
honest gap the reviewer still sees):

| Stack               | Tool                                             |
|---------------------|--------------------------------------------------|
| Kotlin / Java / JVM | ArchUnit (bytecode) or Konsist (Kotlin-native)   |
| TypeScript / JS     | dependency-cruiser or eslint-plugin-boundaries   |
| Python              | import-linter                                    |
| Go                  | depguard or arch-go                              |

Wire it into the all-checks command so a violation is a build failure, not
a reviewer judgment call, and list it as a build-enforced rule in your code
review guidance file. Add further fitness tests the same way — one per
mechanically checkable rule.

### `plugins/ai-workflow/skills/adversarial-qa/SKILL.md` — `/adversarial-qa`

**Exploratory and adversarial — not a re-verification of the spec.**
Committed end-to-end tests encode the plan's Requirements deterministically
(code-critic checks their completeness); this skill's job is to go
**beyond** them — first decides which surface(s) the feature exposes (UI,
API, or both), then drives a UI surface via Playwright MCP and an API surface
via `curl`/Bash, probing past the happy path on each and surfacing anything
that looks wrong even outside the feature's plan. Checks open `known-issue`
tasks so deferred findings are reported as known, not re-triaged;
STOPs on blockers rather than substituting `curl`/SQL for browser exploration
on a UI surface. Evidence lands in `.qa-evidence/` (gitignored,
session-local), which is why deferred findings must be fully described in
their task.

### `plugins/ai-workflow/skills/feature/SKILL.md` — `/feature`

The full lifecycle the **main** agent runs for non-trivial work: **plan →
critique → implement → test → code-review → QA → PR**. The gates worth
naming: the session must start on a human-created feature branch (agents
may not create one — Rule 3; `--plan-only`, which plans and stops, is exempt; `--from-plan <slug>` still requires one but skips planning
and approval, re-running plan-critic only if the plan's base commit moved;
`--hands-off` needs one too);
plan mode is entered before any planning;
plan-critic may be skipped only for trivial changes **and** only when the
user explicitly asks; `[AC-<slug>-n]`/`[EDGE-<slug>-n]` tests (slug-namespaced so
tags stay unique across the whole suite, not just within one plan) must
cover every acceptance criterion and edge case, are written from the plan
rather than from the implementation, and may not be weakened to pass. The
skill states that outcome, not an order of work; no push or PR
until code-critic passes with no unresolved FAIL items, escalated to Opus on
security-surface diffs; on Tier 2 or a Sensitive Area diff, a second
sub-agent runs the bundled `/code-review high` in parallel with code-critic,
as an independent bug hunt without plan context, and its findings are
triaged with code-critic's and listed in the PR, while only code-critic
records the pass; every `NEEDS_DECISION` and Open Question from review,
and every QA Blocker, is relayed to the user rather than decided by the agent
— unless the run is `--hands-off`, where after approval the agent decides
them (QA Blockers excepted), lists each under **Decided without you** right
after the first PR comment's summary, and opens the PR as a draft when it decided
anything or the Tier is 2; what still stops the run is listed once, in
`SKILL.md` → **Hands-off**;
QA runs only for changes with a UI and/or API surface; the PR description is
a short, commit-ready summary (what and why, Tier, test evidence), since it
usually becomes the merge commit message, and the first PR comment carries the
pipeline's conclusions for a reviewer who did not follow the run: a 3–5 line
summary (the Tier in plain words, what needs their attention, how many files
to read closely or skim), the review guide, then the review and QA outcome
as exceptions only (a clean run is one line of counts, plus one line per
override, deferral, user decision or skipped QA), and last the plan ID →
test table, collapsed. The Tier line and the guide come from the
`review-guide` skill, which step 9 runs before the PR opens and again, to link
each file to its diff, once it is open.

`SKILL.md` itself is a short dispatcher, plus the definitions the phases
share (the plan file's location, the ownership check before touching it, and
the local plan copy the review guide reads).
The steps live in three phase files beside it, read when each phase starts:
`plan.md` holds step 1, including saving and rewriting the plan file;
`build.md` steps 2–8, including loading a saved plan for `--from-plan`; and
`pr.md` step 9, split into opening the PR (including marking the plan file
consumed) and keeping it up to date once open, the seam a later PR feedback
loop would use. A mode is just which phases run: by default plan, build, PR;
`--plan-only` plan alone; `--from-plan` build then PR. `--hands-off` is not a
mode but a modifier: first token (`/feature --hands-off <prompt>`) or right
after the slug (`/feature --from-plan <slug> --hands-off`), never with
`--plan-only` (nothing would execute). Step numbers stay the same across the
files, because other skills refer to them.

**Unattended runs and permission prompts.** A hands-off run still stalls on
any permission prompt. Typically needed: `git add`, `git commit` and
`git push`, `scripts/review-ok.sh`, the project's test (or walkthrough)
commands and its run command for QA, the bundled `review-guide` script,
`gh pr create`/`gh pr comment`/`gh pr view`/`gh issue list`/`gh issue create`
(or the tracker commands `AGENTS.md` → *Task Tracking* names), the bundled
Playwright and context7 MCP tools, and, from a linked worktree, the per-repo
`.ai-workflow/` grant (above) and writes to the worktree's own
`.ai-workflow/` copy. Allow them before starting,
by answering "don't ask again" once or with narrow `permissions.allow` rules
in a personal `.claude/settings.local.json`; never a broad `gh` wildcard, and
never allow `gh pr ready` or `gh pr merge`. The script's path includes the
plugin version, so expect to approve it again after an update (a wildcard
rule for it is unverified). Don't use a mode that skips permission checks:
the gate's deny rules are best-effort. Two more stops to expect: the decision
list lives only in context, so a run that can no longer see all of it (e.g.
after compaction) stops before the PR rather than post a partial list, and a
host without draft PRs (some GitHub plans, for private repos) stops at step
9, after the push.

### `plugins/ai-workflow/skills/review-guide/SKILL.md` — `/review-guide`

Gives a reviewer a short guide to where to look in a PR, split by trust. A
bundled read-only script (`review-guide.sh`, POSIX `sh` + `awk` + `tr`, and
git 2.28 or later) computes the
parts that must be trustworthy: the changed files the saved plan's `## Files`
list didn't name, and the changed files that match a Sensitive Area pattern in
`AGENTS.md` (bullets that start with backticked repo-relative path patterns;
syntax in the script's header). A match sets a floor of Tier 2, so the Tier
only goes up from the plan's; bullets without a leading pattern are counted,
not checked. The skill then writes the judgment parts: the Tier line, decisions
not in the plan, files to read closely vs skim, and what to check by hand. For
prose-only bullets it also names, labelled *judged, not computed*, the changed
files it believes fall under each one (or "none judged"); that can raise the
Tier to 2, never lower it. The guide lists each changed file as an entry once,
so the first place a reviewer meets it is its link: *Read closely* comes first,
each entry tagged `sensitive`, `judged: <area>` or `judged`; the prose areas
name their files by short name rather than repeating paths; *Skim* is
collapsed; and the script's output comes last, verbatim, with its header,
counts and warnings visible and only its path lists collapsed (the script
prints those `<details>` blocks itself).
`/feature` step 9 puts the Tier line in the PR description and the guide
after the first comment's summary; it can also be run
on its own. The `AGENTS.md` template defines the bullet format and asks that
the list be updated in the same change that adds, renames, moves or removes
files in an area (existing projects add that note by hand), and `/init-workflow`
drafts bullets in it. Projects whose Sensitive Areas bullets already start
with backticked paths get the floor as soon as they update the plugin; the
`/init-workflow` doctor runs the script's read-only `--areas` mode on the
first run after updating, reporting issues (patterns that match no committed
file, malformed bullets) and advising on prose-only bullets. A `--from-plan`
run re-approved mid-run
reports unplanned changes as not computed, since its saved plan is not
rewritten. The list of changed files the guide must cover also comes from the
script, its `--changed <default-branch>` mode (the same merge-base diff, paths
never quoted, with a header to check the count, merge-base and HEAD against),
so the agent never runs git with one-off config overrides, which some
sandboxes deny. Once the PR is open, the script's `--links <pr-url> <path>...` mode
(a pure function of its arguments: no git) turns the *Read closely* and *Skim*
paths into links to their diff in the PR's "Files changed" view
(`/changes#diff-<sha256 of the path>`). It falls back to plain paths with a
`Links: not computed` line when the URL is not a github.com PR URL or no
`sha256sum`/`shasum` exists, so links never fail the guide. The description
carries no links, since it is written before the PR number exists.

### `plugins/ai-workflow/skills/init-workflow/SKILL.md` — `/init-workflow`

The bootstrap-and-adaptation pass, run once the plugin is installed (and
re-run any time as a doctor). Scaffolds whichever project-owned files are
missing from `templates/` — each file's own destination gates its own
scaffolding, so this runs the same on a brand-new project or one that
already has some of its own `AGENTS.md`/gate files — then adapts: detects
build/test commands and default branch, drafts `AGENTS.md` from the actual
codebase, points *Review & Planning Guidance* at existing docs or seeds new
ones, and validates the whole setup (hook wiring via
`scripts/check-hook-status.sh`, `CLAUDE.md` import, `.gitignore`, settings,
the `Commands` section, the guidance section resolving to real files, the
Sensitive Areas patterns the PR Tier floor can check, and the shared
`.ai-workflow/` folder: an old plans folder to move, and
access to the main worktree's `.ai-workflow/` from a linked worktree).
Everything is proposed and confirmed before writing. Never edits the
plugin's own mechanism. (Named `init-workflow` to avoid colliding with
Claude Code's built-in `/init`.)

## Sub-agents

Each `plugins/ai-workflow/agents/<name>.md` file is YAML frontmatter
(tools/model/effort + the one skill to preload) followed by the
body, written for the **autonomous** case — which also makes it usable
interactively via `claude --agent <name>`.

- **`planner`** — drafts the plan: applies `plan-draft` (to the prompt, the
  source contents the main agent read, module `AGENTS.md`s, ADRs, product
  docs; it never fetches, and returns `BLOCKED: need <source>` if it lacks
  one) and returns
  plan text only.
- **`plan-critic`** — adversarial plan reviewer. Writes no files: it has no
  dedicated write tool (`Read`, `Bash` only), and since `permissionMode` is
  ignored for plugin sub-agents, that is enforced by the skill, not the
  harness; applies `plan-critic`; surfaces concerns without rewriting.
- **`code-critic`** — reviewer. Read-only Bash inspection only (`git
  diff`, `git log`); never runs the test suite or mutates files; applies
  `code-critic`.
- **`adversarial-qa`** — applies `adversarial-qa` to drive the
  running app through whichever surface(s) it exposes — via Playwright MCP
  tools for UI, `curl`/Bash for API — and surface what the plan and tests
  missed.

There is no `feature` sub-agent — `feature` is a main-agent skill that
orchestrates the four above; `review-guide` and `init-workflow` are likewise
main-agent-only, interactive rather than delegated.

Design choices: external sources (a private tracker card, a spec behind a
login, a public page) are read by the main agent, which has every session
tool, and passed to the `planner` verbatim — no sub-agent carries `WebFetch`,
so a source can never fail to load inside a sub-agent after minutes of
work; the plan-stage critics run on the stronger model tier (a
bad plan poisons everything downstream), while `code-critic` runs a tier
lower by default and is escalated to Opus by `/feature` on security-surface
diffs. Each agent lists exactly the one skill it applies.

## How It Works

Triggering `/feature` runs this flow — solid arrows are information passed
between agents (numbered in flow order); **↻** marks loops outside the
linear sequence (re-review after fixes, decision relays); dotted arrows are
repo context a sub-agent reads:

```mermaid
flowchart TB
    User([User])
    PR([Pull request])

    subgraph Repo [Repo context the sub-agents read]
        direction LR
        ADR["ADRs in docs/adr/"]
        Docs["docs/product-context/"]
        Code["repo code + git diff"]
    end

    Main{{Main agent<br/>orchestrator}}
    Planner[[planner]]
    Critic[[plan-critic]]
    Reviewer[[code-critic]]
    QA[[adversarial-qa]]
    App([Running app])

    User -- "1. feature prompt + links" --> Main

    Main -- "2. prompt + source contents<br/>(read by the main agent, verbatim)" --> Planner
    Planner -- "3. draft plan" ---> Main
    Main -- "↻ re-plan: prompt + sources + previous plan<br/>+ requested changes" ----> Planner

    Main -- "4. draft plan" --> Critic
    Critic -- "5. critique" ---> Main

    Main -- "6. plan + critique" ---> User
    User -- "7. approval / amendments" --> Main

    Main -- "8. implement approved plan" --> Main

    Main -- "9. approved plan + test-run summary" --> Reviewer
    Reviewer -- "10. review: PASS / FAIL /<br/>NEEDS_DECISION / Open Question" ---> Main
    Main -- "↻ fix FAIL or QA-driven change, re-run" ----> Reviewer

    Main -- "11. approved plan (context)<br/>+ open known-issues list" --> QA
    QA -- "12. findings / known issues /<br/>blockers + .qa-evidence/" ---> Main

    Main -- "↻ relay NEEDS_DECISION / Open Questions /<br/>QA findings / blockers" ----> User
    Main -- "13. open PR (review passed,<br/>QA dispositioned)" --> PR

    Planner -.-> ADR & Docs & Code
    Critic -.-> ADR & Docs & Code
    Reviewer -.-> ADR & Code
    QA -. drives via Playwright/curl .-> App

    classDef hub fill:#1d4ed8,stroke:#1e3a8a,color:#ffffff;
    classDef agent fill:#059669,stroke:#065f46,color:#ffffff;
    classDef actor fill:#f59e0b,stroke:#b45309,color:#1f2937;
    classDef ctx fill:#e5e7eb,stroke:#9ca3af,color:#1f2937;

    class Main hub;
    class Planner,Critic,Reviewer,QA agent;
    class User,PR actor;
    class ADR,Docs,Code,App ctx;

    style Repo fill:#f9fafb,stroke:#d1d5db,color:#374151;
```

Each sub-agent runs in its own isolated context — they never talk to each
other; the main agent is the only hub. Step 8 is a self-loop because
implementation is the main agent's own work, done between plan approval and
code review rather than delegated.

Skip criteria for plan-critic (step 4 above): the change is plausibly under
~50 lines of non-test code, touches no *Sensitive Area*, introduces no new
public endpoint/persisted field/dependency, **and** the user explicitly
asked to skip it. QA (steps 11–12) does not re-check Requirements — that's
locked down by committed tests and code-critic; it looks for what they
didn't anticipate.

**Naming collisions, resolved by renaming rather than documenting around
them:** `code-critic` (not `code-review`, which Claude Code bundles and
would otherwise shadow this one), `plan-draft` (not `plan`, Claude Code's
built-in plan-mode command), `init-workflow` (not `init`, Claude Code's
built-in scaffolder). The bundled `/code-review ultra` — a billed, deeper
cloud review — stays reachable as an optional pass on especially high-stakes
changes.

*Unverified so far: whether an installed plugin's skills are namespaced
(`/ai-workflow:feature`) or exposed bare (`/feature`) — this hasn't been
exercised end-to-end yet. This guide uses the bare form as shorthand either
way.*

## Installing and Updating the Plugin

*Also unverified end-to-end — see `README.md` for what's confirmed so far.*

```
/plugin marketplace add cunhaax/ai-workflow
/plugin install ai-workflow@ai-workflow
```

Choose a scope (`user`/`project`/`local`) at install time. Project scope
records the install (and its pinned version, if any) in the project's own
`.claude/settings.json`, so the workflow version is committed and
reviewable like any other dependency bump.

Re-run `/init-workflow` after every plugin update — in doctor mode it
reports anything the update newly expects, the same as it reports any
other setup drift. That includes the gate scripts: each one identified as
this gate's is also compared with the installed template, and a copy that
differs (older, customised, or newer) is shown as a diff and offered for
replacement, never replaced unasked. A symlinked copy is only reported.

### Bundled MCP servers

`plugins/ai-workflow/.mcp.json` declares two MCP servers, both run via
pinned-version `npx` so nothing needs installing by hand:

- **`playwright`** (`@playwright/mcp`, `--browser chrome`) — the browser
  `adversarial-qa` drives (see *Sub-agents* above). Its `env` keeps the
  browser on the local app under test: every request goes to a dead proxy
  (`127.0.0.1:9`, bypassed only for `localhost` and `127.0.0.1`), so a page
  can't reach the internet. `PLAYWRIGHT_MCP_ALLOWED_ORIGINS` additionally
  limits requests to `http://localhost:*` and `http://127.0.0.1:*`, but
  upstream documents it as not a security boundary (it doesn't apply to
  redirects) — the dead proxy is the real barrier. QA of a deployed or
  non-localhost URL fails by design. Needs Node.js 20 or later.
- **`context7`** (`@upstash/context7-mcp`) — up-to-date library/API docs.
  Not gated behind any sub-agent's `tools:` frontmatter — that restriction
  only applies to plugin sub-agents, not the main agent, which already has
  every session tool once the plugin is enabled. The `feature` skill's
  Step 2 (*Implement*) instructs the main agent to use it for
  version-sensitive library/API details instead of relying on
  training-time memory.

**Tool names are plugin-scoped, not bare.** Per the MCP reference
documentation, a tool from a plugin-bundled server is callable as
`mcp__plugin_<plugin-name>_<server-name>__<tool-name>` — e.g.
`mcp__plugin_ai-workflow_playwright__browser_click` — not the bare
`mcp__playwright__browser_click` form a project- or user-configured
server would use. `adversarial-qa.md`'s `tools:` allowlist uses the scoped
form already (it has to — it's a literal allowlist Claude Code matches
against registered tool names). `feature/build.md`'s `context7` mention is
deliberately kept as descriptive prose rather than a hardcoded tool name,
so an upstream rename there can't go stale silently. If this plugin's
`name` in `plugin.json` (currently `ai-workflow`) ever changes,
`adversarial-qa.md`'s allowlist must be updated in lockstep, or the
sub-agent silently loses every browser tool with no obvious error at
review time.

Per Claude Code's plugin reference documentation, MCP servers bundled with
a plugin start whenever the plugin is *enabled* — not lazily, only when an
agent that uses them actually runs (this is documented product behavior,
distinct from the install-flow steps flagged as unverified above, which
this repo has not yet exercised end to end). Enabling this plugin in a
project therefore always spawns both server processes, and on first run
`npx` downloads each package itself. `--browser chrome` does **not**
additionally trigger a browser download on launch: Playwright looks for an
already-installed Google Chrome (or a channel previously provisioned via
`npx playwright install chrome`) and, if neither is present, throws an
actionable error rather than silently fetching one — the same
STOP-and-report posture as this project's other rules (see Rule 2 in
`AGENTS.md`), not a "just works everywhere" guarantee. A machine that
will run `/adversarial-qa` needs Chrome present one way or the other.
Versions are pinned deliberately (not `@latest`) so an upstream release
can't change QA behaviour underneath a project without a reviewed bump to
this file.

## Evolving the System

- **Start small.** Begin with the planner and code-critic; add QA and
  plan-critic once the basic workflow is stable.
- **Track failure patterns.** Every time an agent produces bad output your
  rules didn't catch, add a rule to whatever `AGENTS.md`'s *Review &
  Planning Guidance* section names for code review (`docs/agent-rules/code-critic.md`
  by default — the file is designed to accrete) or a lens to its planning
  counterpart (`docs/agent-rules/plan-critic.md` by default).
  The skills in `plugins/ai-workflow/skills/` stay project-agnostic and plugin-owned,
  so plugin updates never collide with your rules.
- **Tune the workflow itself with evidence, not intuition.** Over several
  features, track what each step cost and caught. A step
  that keeps producing nothing is a candidate for a skip rule or removal — a
  step that keeps catching real problems has earned its place. Change the
  workflow's steps on what several features show, not on how a single
  session felt.
- **Prefer build-enforced rules over prose.** When a new review rule is
  mechanically checkable, encode it as an architecture/fitness test instead of
  (or in addition to) skill text — tests don't drift, don't consume reviewer
  attention, and the human never has to re-verify them.
- **Keep `AGENTS.md` lean.** Project overview, commands, and a reference to the
  workflow skill — detailed standards and steps belong in the skills.
- **Keep each `SKILL.md` focused.** Under ~500 lines; when a skill outgrows that,
  move bulky reference material into sibling files in the skill's directory and
  reference them from `SKILL.md`.
- **Module-level docs for critical areas.** When a module has specific
  constraints, add an `AGENTS.md` in that directory rather than bloating the root.
- **Don't re-embed.** When updating this guide, summarize and link the canonical
  files in `plugins/ai-workflow/` rather than pasting their contents —
  verbatim copies are what drift.
