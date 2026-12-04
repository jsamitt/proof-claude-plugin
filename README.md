# Proof

A Claude Code development harness for **solo builders**. Spec → build → review → ship,
with a running record of why the thing is built the way it is.

Working alone with an AI assistant, the mistakes compound quietly. You forget why you
decided something, and nobody is nearby to say an idea isn't sound. The assistant builds
whatever you ask, filling every gap in your instructions with assumptions about intent,
behaviour and design. It also makes confident claims from what's in the current session
that turn out to be false once you check the code. So lessons get learned twice, and
things break without anyone noticing.

A **harness** is the scaffolding around your AI assistant: the steps every piece of work
goes through, the checks it must pass, and a record of what was decided and why. The AI
still builds; the harness makes sure it builds the right thing and remembers what it
learned.

Most AI development harnesses are team harnesses: staged handoffs, review boards,
parallel work queues. Those solve coordination problems. Working alone you do not have
coordination problems — you have **memory problems and second-opinion problems**. Proof
keeps the parts that address those and drops the rest.

## Why a harness at all, and why this size

Working alone with Claude Code, you can run with no structure at all, or borrow a
harness built for a team. Both cost you, in different ways:

| | No harness | Proof | Team harness |
|---|---|---|---|
| **Getting started** | Instant | One `/proof-init` | Stages, roles and handoffs to set up |
| **Why it's built this way** | Lost in old chat transcripts | Recorded on the issue, the important parts kept in a decisions file | Recorded, across many documents |
| **Planning** | The first idea wins | Two or three real options, user stories and checkable criteria, in one conversation | Idea, epic and technical spec, each a separate stage |
| **Review** | Your own eyes, tired | Reviewer agents on every PR, checking your project's own risks | Review boards and approvals built for several people |
| **Board, changelog, docs** | By hand, so mostly not | Kept up to date automatically, as the work happens | By hand, or by a process owner |
| **Lessons** | Learned again next month | Captured at each step, searchable later | Captured in retros |
| **What you pay for** | Rework and forgotten reasons | A few questions per issue | Ceremony whose job is moving information between people |

No harness is fast until the third time you rebuild something you'd already decided
against. A team harness is safe, but most of its stages exist to coordinate people, and
alone you pay for the coordination without needing it.

Proof sits between them. It keeps the two things a solo builder actually lacks, **a
memory and a second opinion**, and automates the process work around them: the board,
labels, changelog, docs and the record of decisions. You decide what to build and
approve the plan. Proof handles the bookkeeping, so your attention goes on the product.

## Before you install

Don't take a stranger's word for a plugin that runs commands in your repository. Clone
this repo and hand it to your own AI coding assistant first: ask it to review the skills,
hooks and scripts for safety and effectiveness, and to make any changes your setup needs.
Then install it. Everything Proof does is in plain-English skill files and short shell
scripts, so the review is quick.

## Install

```bash
claude plugin marketplace add jsamitt/proof-claude-plugin
claude plugin install proof@proof
```

Proof's hooks need **python3** and the GitHub CLI (`gh`). macOS has python3 once the
Xcode command line tools are installed (the same install that provides `git`).

Then, in any project, **on your own computer**:

```
/proof-init
```

It reads the repo, asks what it cannot infer, and writes `.claude/harness.json`. It also
adds a project settings file so Claude Code offers Proof to anyone who opens the project,
creates the GitHub board and labels, and optionally sets up the nightly digest and the
monthly retro.

It also offers to **protect your main branch on GitHub**, with settings that work for one
person: no deleting or force-pushing, every change through a pull request, **0 required
approvals** (GitHub won't let you approve your own, so requiring one locks you out), and
required checks only for CI that actually runs. Proof's own guard already refuses pushes
to main, but only from Claude Code on your computer; this covers everywhere else.

Run it on your computer rather than in a cloud session. Cloud sessions have GitHub's
command-line tool, but GitHub's proxy there blocks GitHub Projects (the board) and the
`gh issue` and `gh pr` commands, so the board can't be created or updated from one.

### Updating

```bash
claude plugin update proof@proof
```

Then restart Claude Code. Cloud sessions and the nightly digest download a fresh copy
each time, so they need nothing.

You don't have to remember. When a newer Proof is released, the first new session in a
project whose Proof is behind opens Claude's first reply with one line, such as
*"Proof 0.11.0 is available (this project has 0.10.0). Update now?"*, and then carries
on with what you asked. It checks the install that project actually runs: a project or
worktree with its own install gets its own offer, and that install is the one updated.

- **Yes:** Claude runs the update for that install (`claude plugin update proof@proof`,
  or `claude plugin update proof@proof --scope project` from the project or worktree
  folder) and tells you to restart Claude Code. The new version only runs after the
  restart.
- **Not now:** that version is never offered again for that install. The next release
  is offered as normal.

The latest version is read from the GitHub repo you added the marketplace from, at most
once a day per machine, with a 3-second limit. Offline, slow, failing or up to date, you
see nothing and the session starts as usual. Resumed, cleared and compacted sessions are
never interrupted. The day's answer and the versions you turned down are kept in Claude
Code's plugin data folder, outside every repo.


## Commands

**Every issue, in order.** Each step ends by asking whether to go on to the next one for
the same issue, pick up a different issue, or pause. Nothing moves on unasked.

```
spec ─→ (handoff) ─→ work ─┐
                           ├─→ review ─→ release ─→ learn
fix  ──────────────────────┘
```

Bugs take `/proof-fix` instead of spec and work. `/proof-handoff` is only for issues
designed in another tool.

| Command | What it does |
|---|---|
| `/proof-spec "<idea>"` | Checks what it overlaps, supersedes or contradicts, and settles each → user stories, acceptance criteria and a priority rating; for visual changes, how it gets designed. Then asks: a board-tracked **issue**, or a parked **Discussion**? An issue waits at Spec Draft until you approve the spec; `/proof-spec <n>` on an existing issue skips the question |
| `/proof-handoff <issue> <link>` | For a design made in another tool: sorts every element into exists / new / not buildable as drawn, checks every state has a frame, and writes the revisions for the design tool. Repeat until nothing blocks; then it records the design and the issue is ready to build |
| `/proof-work <issue>` | Plan, with a recommended builder model → *you approve* (and pick the model) → build, verify, keep docs true, PR. Pauses again only for a decision the plan did not anticipate. Resumes from its checkpoint if interrupted |
| `/proof-fix "<symptom>"` | For bugs: reproduce → root cause, proven → *you approve* the fix and its builder model → fix with a test that fails before and passes after → PR |
| `/proof-review [pr]` | Reviewers on the diff: correctness, breaker, project risk, and design where there is UI |
| `/proof-release` | Prepare the release (version, changelog, app-store notes) as a PR; once merged, run the preflight and deploy steps in order, halting on failure. Formerly `/proof-ship`, which still works for one release and says so |
| `/proof-learn` | **What the project knows.** Sweep the session for lessons about the product and code; search, promote and prune the decisions file. The last step of every issue, and offered whenever you pause, since only the session that had the conversation can sweep it |

**When a situation calls for it** — not part of every issue:

| Command | What it does |
|---|---|
| `/proof-init` | Configure Proof for a project: the board, labels, and the GitHub features Proof uses (Issues, Discussions). Turns on what it can after asking; walks you through the rest. Once per project |
| `/proof-plan` | What to work on next, in what order; re-check stale priorities; optional cleanup. Applies anything you ticked in the digest first |
| `/proof-retro` | **How the work goes.** Monthly or after a release: shipped against plan, where work waited, estimates against reality, what keeps breaking, how often lessons repeated, whether goals moved. Posted as a *Proof retro* issue with at most three process changes to tick. Can run by itself; see *The monthly retro* |
| `/proof-design` | Establish a design system, wire it so the other skills obey it, or report drift |

## Proof and Claude Code's built-in commands

Claude Code now ships its own `/code-review`, `/verify`, `/ship` and `/steward`. They do
the mechanics well. Proof adds the judgement around them: what the change was meant to do,
what in your project must not break, and a record that outlasts the session. Use both.

| Claude Code built-in | What it does | Proof counterpart | When to use which |
|---|---|---|---|
| `/code-review` | One general reviewer looks at the current diff, a PR, branch or path for correctness bugs, following your `CLAUDE.md`. `--fix` applies findings, `--comment` posts them on the PR | `/proof-review` | Proof's review checks the change against the issue's acceptance criteria and your declared risk areas, using three independent reviewers. Use it on any PR from `/proof-work` or `/proof-fix`. Use `/code-review` for a quick look at work that has no issue |
| `/verify` | Builds and runs the app to confirm a change does what it should, rather than falling back on tests | the `verify` step of `/proof-work` | `/proof-work` runs your `verify.steps` and leaves the manual checks to you. When the project can run (`commands.run` is set) and a check means seeing the change working, it suggests you type `/verify` |
| `/ship` | Commits and pushes, opens a PR if there is none, reviews it, then watches it, fixing failing checks, conflicts and review comments until you merge | `/proof-work` and `/proof-fix` open the PR; `/proof-release` is something else entirely | Use `/ship` for work that has no Proof issue. `/proof-release` has nothing to do with `/ship`: it prepares a version, changelog and deploy |
| `/steward` | The same PR watch as `/ship`, without the commit, PR and review step | Offered at the end of `/proof-work` and `/proof-fix` | Once Proof has opened the PR, type `/steward` to have it watched. Claude Code only lets you start it, so Proof can offer it but never starts it |

**Do not run built-in `/ship` on a branch `/proof-work` already opened a PR for.** It would
review the change a second time. Type `/steward` instead.

**Renamed: `/proof-ship` is now `/proof-release`.** Typing `/proof-ship` still works for one
release. Claude can no longer start it on its own, so a scheduled task or prompt that
names `/proof-ship` must switch to `/proof-release` now.

**What only Proof does:** turns an idea into specced, approved acceptance criteria; builds
against those criteria and stops for decisions the plan did not cover; reviews against the
criteria and your project's own risk areas; keeps the board and the decisions file up to
date; and prepares a release (version, changelog, deploy). The built-ins know none of that.

## The one rule

**Proof contains no project facts.** Every command, deploy step, board stage and risk
area lives in `.claude/harness.json` inside each project. Skills say "run the project's
test command", never `npm test`.

This is the whole reason it is reusable. A harness with the project baked into its
instructions is not a harness — it is that project, written as one — and it breaks the
moment you point it at something else.

```jsonc
{
  "commands":  { "test": "npm test", "typecheck": "npm run typecheck" },
  "verify":    { "on_stop": true, "steps": ["test"],
                 "manual":  ["Run the changed flow on a phone-sized screen"] },
  "board":     { "name": "My App", "field": "Status",
                 "stages": { "in_dev": "In Dev", "in_review": "In Review" } },
  "review":    { "risk_focus": ["Checkout must never charge twice",
                                "Users can only read their own workspace's data"] },
  "design":    { "tokens": "src/theme.ts", "platform": "web",
                 "rules":  ["Use spacing tokens, never raw pixel values"] },
  "ship":      { "steps": [ { "name": "Deploy API", "run": "npm run deploy" } ] }
}
```

A `null` command means *this project does not have one* — the step is skipped and said
so out loud. Proof never guesses a command from the file tree.

## What it does automatically

- **Board and labels** move on every transition, without being asked
- **Learnings** are captured at four points — spec, build, review, ship — as issue
  comments under a fixed heading, so they are searchable later. `/proof-learn` also
  sweeps a whole session on demand, so you do not have to notice a lesson in the moment
  to keep it. Promotion to the decisions file is gated on four questions and your
  confirmation, because that file is read at the start of every spec and every build —
  a weak entry there costs attention forever
- **Nothing new duplicates something old.** Before a spec starts, it is checked against
  open issues, Discussions, recently closed issues and the decisions file. Overlaps,
  supersessions and contradictions are settled in the session, and the changes to other
  issues are applied only when the new one is created. Bugs and discovered work get a
  lighter duplicate check before anything is filed
- **Specs say who and why.** Each spec opens with user stories ("As a parent checking
  progress, I want … so that …") before its acceptance criteria. Every criterion serves a
  story, and the build and the review use the stories to judge cases the criteria
  didn't foresee
- **Discovered work** is collected during a run and presented at the end with a
  recommendation for each item. Nothing is filed without your approval
- **Priority** is rated at spec time on value, effort and confidence — High/Medium/Low,
  never a fake-precise score. Stored as a `P1`/`P2`/`P3` label, with the reasoning in the
  issue body. Low confidence adds `needs-investigation` rather than quietly lowering the
  priority, because those are the issues where a little learning changes the most
- **Goals** anchor priority. The config lists what the project is trying to achieve
  now; every value rating names the goal it serves, and `/proof-plan` flags work that
  serves none — and goals nobody is working on
- **The changelog** gets a line with each change, in the same PR, while the reason is
  fresh. `/proof-release` turns those into the release, and drafts app-store "What's New"
  text for the people who use the app
- **Docs stay true.** Before each PR, `/proof-work` checks whether the change made the
  project's docs wrong, and fixes the facts in the same PR
- **Commands stay on your session's model** and think harder only where it pays; the
  reviewers and the build run on cheaper models you can choose. See *Models* below
- **Plain language by default.** Everything you read leads with what changes for users,
  then cost, then risk, then technical detail — plain on top, exact underneath

## Models

**Commands run on your session's model.** None of them switches model when it starts.
The prompt cache belongs to the model that wrote it, so switching partway through a
session re-pays for caching the whole conversation, and Proof's commands mostly run
partway through one. A short command on a cheaper model late in a session can cost more
than staying put. Run the sessions where you spec and plan on Opus (Claude Code's
default) or Fable; on a smaller model, specs and plans are written on it too.

Instead of switching model, a command sets how hard the model thinks (`effort`) where a
step needs more or less than usual:

| Effort | Commands | Why |
|---|---|---|
| **high** | `/proof-spec`, `/proof-plan`, `/proof-work`, `/proof-fix` | Judgement: what to build, in what order, and how. Planning and root causes |
| **low** | `/proof-release` (and its `/proof-ship` alias) | Running the project's own release steps in order |
| your own | every other command | Careful reading and writing against rules the project already set; your setting is enough |

A command's effort covers its first reply; after your next message, your own level
returns. It replaces your level rather than raising it, so if you normally run at
`xhigh` or `max`, that first reply runs at `high`.

**Cheaper models are used where they cost no cache:** in agents, which start with a
fresh context.

- **The reviewers** run on Sonnet, the breaker at `high` effort. Set `models.review` in
  the config (`haiku`, `sonnet`, `opus` or `fable`) to run all of them on another model,
  such as Opus for a project with payments
- **The builder** runs on a model you pick for each issue (below)

`haiku` means Haiku 5.5 on the Anthropic API, and Haiku 4.5 on every other provider.

**Scheduled tasks** (the nightly digest and the retro) read Proof's skill files as text,
so none of this applies to them: they run on the model and effort set on the task's page.
`/proof-init` suggests Sonnet there; a scheduled run starts fresh, so it costs no cache.

**The build is where most of the cost is**, so `/proof-work` and `/proof-fix` let you
choose. The plan (or proposed fix) ends with a line like:

> **Recommended builder: Sonnet** — 3 files, no declared risk areas, lint and build will
> catch slips. Reply `approve` to use it, `approve, opus` (or `haiku`) to pick another,
> or `approve, here` to build in this session.

- **Opus** is recommended when the plan touches a declared risk area, is labelled for
  investigation, spans more than five files, or carries an unsure item that is hard to
  undo. **Haiku** only for small copy or config changes with verification to catch
  slips. **Sonnet** otherwise. A P1, or a design with three or more states, raises the
  pick a tier. **Fable** is never recommended; name it (`approve, fable`) for the hardest
  builds, such as a major refactor
- The build runs in the `proof-builder` agent on that model. Its step-by-step work is in
  its own transcript; the main session reports when it is done or needs you, and passes
  its questions to you
- The main session runs `verify.steps` itself, so you see the real output. If a Haiku or
  Sonnet builder still fails after two fix attempts, an Opus builder takes over without
  stopping, and the PR says so
- Approve however you like — "yes", "looks good" and `approve` all take the
  recommendation; name a model to pick another. `approve, here` builds in the main
  session on the session's model, which keeps its cache. Under `--guided`, the build
  always runs here
- `models.builder_min` in the config sets a floor on the **recommendation**: a project
  with payments can make sure Haiku is never suggested for its code. It is not a lock —
  you can still name a lower model when you approve, and you'll be told it is below the
  minimum
- Proof's guards apply inside the builder too: it cannot push to `main` or edit
  protected files any more than the main session can

## Designs that get built as drawn

For anything visual, `/proof-spec` asks how it should be designed, and offers only the
routes that fit:

- **Design it here.** For small changes, Claude designs it during the spec, on a Claude
  Design canvas, using your project's design system. No hand-off between tools, because
  there is no second tool. "Small" means existing components, no new visual direction,
  and a narrow design question: one or two screens, **or one change applied the same way
  everywhere**. A contrast fix that darkens a colour across the whole app is small; it's
  drawn as a few representative screens, today and after, side by side. Offered only when the session can make Claude Design canvases *and* the project
  has a design system to design with; otherwise you would get a generic look nobody chose
- **Design it elsewhere.** Bigger work goes to your design tool, starting from a brief
  the spec writes. When the design is ready, `/proof-handoff <issue> <link>` checks it
  against the code before anything is built: what already exists, what is new, what
  cannot be built as drawn, and which states have no frame. It writes the changes for
  the design tool, ready to paste, and repeats until nothing blocks
- **Wireframe**, for when layout is the question, or **no design** when the criteria
  already pin it down

Either way, the approved design is **recorded in the issue**: a frozen copy saved in the
repo, one row per state with its own acceptance criteria, the components to reuse or
create, and the decisions made along the way. `/proof-work` builds to it and reports a
**design match** per state in the PR; the design reviewer checks the build against it.
"Close to the design" stops counting as done.

`/proof-design` sets up the design system this depends on, including a Claude Design
System for the project so designs are made from its real tokens. Its usage notes are
written from how the code actually uses each token, not from intent, and it measures the
contrast of every pairing it recommends, so a design can't quietly copy a pair that's
hard to read.

## What it deliberately does not do

No *mandatory* idea tier, no epic workflow stage, no parallel work swarm, no review of
documents before code exists, no rehearsal review before the real one. Each of those
exists to move information between people. Alone, they cost time and buy nothing.

Two things survive in smaller form, because they earn it solo for different reasons
than they did on a team: a **Discussion** is offered as a place to park a worked-out
concept *off* the board, and oversized work can split into a **parent with native
sub-issues** — both decided inside `/proof-spec`, neither a stage anything must pass
through.

## A very small team

Proof is built for one person, but it should stretch to two or three. This is untested,
so treat it as a starting point. A PM and an engineer could split the steps: the PM runs
`/proof-spec` and `/proof-learn`; the engineer runs `/proof-work`, `/proof-review` and
`/proof-release`. The board, the issue comments and the decisions file become the shared
memory between them, since all of them live in the repo or on GitHub. The main addition is
a human review alongside the reviewer agents before anything merges. Proof already leaves
merging to a person, so this is a change of habit, not of the plugin.

## Other AI assistants

Proof is a Claude Code plugin, but most of it isn't specific to Claude. The skills are
plain-English instructions, every project fact lives in `.claude/harness.json`, and the
guards are shell scripts. To use it with another assistant, such as Codex or Gemini, hand
it this repo and ask it to turn the skills into its own commands and instruction files,
and the guards into its own hooks, if it has them. Two parts won't carry over: the Claude
Design routes in `/proof-spec`, `/proof-handoff` and `/proof-design`, and the nightly
digest and monthly retro, which run as Claude Code scheduled tasks.

## The nightly digest

Optionally, a scheduled run posts a short digest after days you worked on the project —
what moved, what to pick up next, and a few calls to make, each a checkbox. Tick them on
your phone; they are applied that night, or immediately if you run `/proof-plan`. Quiet
days post nothing. The nightly run proposes and applies what you ticked; it never
decides anything itself.

`/proof-init` sets it up and walks you through it. Three things to know:

- **Create the scheduled task on the web page (Scheduled tasks on claude.ai/code; they
  were called routines until recently), with both the project repository and this one
  attached.** The page is where you choose both repositories and the connectors up
  front. `/schedule` sets a task up for the repository you run it from, and a task
  without the Proof repository runs, reports success, and does nothing.
- **A green run status only means it did not crash.** Confirm it worked by the digest
  appearing on the project's Proof digest issue.
- **The board can lag by a day.** The nightly run is in the cloud, where the board can't
  be reached. When it owes a board change (an issue it closed is still on the board), the
  digest says so in one line, and your next `/proof-plan` or `/proof-release` puts it right.

## The monthly retro

Optionally, a second scheduled task runs `/proof-retro` for you. It checks once a week and posts
a retro about once a month, as a new **Proof retro: {month}** issue on your board, with up
to three suggested changes to tick. Each weekly check applies what you have ticked:
config changes arrive as one pull request for you to merge, and habit changes are marked
acknowledged. Only a short list of safe changes is applied from a tick alone (adding a
risk area, a design rule or a goal; raising the builder minimum). Anything that changes
what Proof runs, reviews or protects waits until you run `/proof-retro` yourself and say
yes. Months with
nothing closed or merged post nothing. It is separate from the nightly digest and
changes nothing about it.

It only acts on retro issues opened by you: the repository owner, or the account the
scheduled task runs as. On a public repository anyone can open an issue titled "Proof
retro", and the task runs as you, so it ignores those.

`/proof-init` sets it up, and `/proof-retro` offers to when you run it yourself. The same
rules as the digest apply: create it on the web page with both repositories,
and confirm it by its output (a retro issue, or a one-line "nothing due"), not by a green
run. GitHub does not notify you about issues from your own account, so the retro shows
up on your board and issue list, not as a notification.

## Guardrails

Seven hooks, all cheap, all on by default except verify on stop:

| Hook | Blocks |
|---|---|
| Bash guard | **Refuses** `rm -rf` on a root, force-push, push straight to main, `reset --hard`, writing `.env`, wiping a remote database, `DROP DATABASE`. **Asks you** before dropping or emptying a table, deleting every row, pushing migrations to the live database, or discarding uncommitted work |
| Write guard | Secrets, keys, lockfiles, and anything in `protected_paths` |
| Branch check | **Refuses** a commit or push when the folder is on a branch this session didn't put it on: another Claude session in the same folder, or a manual switch, moved it. Claude asks you which branch the work belongs on rather than switching back. If the new branch is right, `git switch <that branch>` accepts it and the next commit goes through |
| Verify on stop | Finishing while `verify.steps` fail (opt-in per project) |
| Compaction archive | Nothing — it saves the transcript before it is summarised |
| Update check | Nothing — on a new session, offers a newer Proof when this project's install is behind (see *Updating*) |
| Python check | Nothing — on a new session, warns once if python3 is missing (see below) |

Database rules only fire when a database tool is actually run, and a commit message
that *mentions* a dangerous command is not refused — but a dangerous command chained after
one still is. The cases live in `tests/pre-bash-guard.test.sh` and `tests/pre-write-guard.test.sh`.

If python3 is missing or broken, the guards switch to **backup mode** rather than
switching off: a plain-shell check of the same rules that still refuses destructive
commands and protected files, but may also refuse a commit message that only mentions
one, and skips the branch check. A guard that crashes or times out refuses the action
too (`onFailure: block`, Claude Code v2.1.295 and later).

The branch check remembers each session's branch (in `.git/proof-sessions/`, never
committed) on its first command, and after that only when it switches itself, so a
routine `git status` after another session's switch never accepts it. Commands aimed at
another folder, through `cd` or `git -C`, are not checked. Git run from inside a script,
alias or shell function isn't seen: a branch moved that way is refused once, and
`git switch <branch>` accepts it. The cases live in `tests/session-branch.test.sh`.

The update check's cases, including the command for user, project and worktree installs,
live in `tests/update-check.test.sh`.

Guards are narrow on purpose. One that fires on ordinary work gets switched off, and
then it guards nothing.

## Layout

```
.claude-plugin/    plugin.json, marketplace.json
skills/            the eleven commands and the `proof-ship` alias, plus _partials/ shared by them
agents/            the four reviewers, and the builder
hooks/             hooks.json
scripts/           board.sh, setup-board.sh, hooks/
templates/         harness.json (per-project config), nightly-prompt.md and retro-prompt.md
                   (scheduled-task prompts)
tests/             regression cases for the guards, and a check on skill models
DECISIONS.md       why Proof is built the way it is, and the traps found along the way
```

## Changing Proof itself

Changes go through a branch and a pull request. Proof's own guard blocks pushes straight
to `main` — including from a session working on Proof.

Before merging, install the branch and check that everything loads:

```bash
claude plugin validate .claude-plugin/plugin.json
claude plugin marketplace add /path/to/your/checkout && claude plugin install proof@proof
claude plugin details proof     # expect 11 skills, 5 agents, 6 hook events
for t in tests/*.test.sh; do bash "$t"; done   # expect 0 failed in each
claude plugin list              # expect "Status: enabled" for proof
```

Validation passing is not enough on its own, and neither is one machine: Claude Code
versions check plugins differently. Keep `plugin.json` to metadata only — see
`DECISIONS.md` for the two times naming a standard folder broke the plugin.


## License

MIT. See [LICENSE](LICENSE).
