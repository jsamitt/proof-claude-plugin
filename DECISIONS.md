# Decisions

Why Proof is built the way it is, and the traps found along the way. Each entry is
something that is invisible from the files and expensive to rediscover. Newest first.

Read this before changing the plugin's manifest, hooks or setup.

---

## 2026-12-04 — Commands stay on the session's model; effort and agents do the tuning  ([#35](https://github.com/jsamitt/proof-claude-plugin/issues/35))

**Decision:** Every skill says `model: inherit`. A step that needs more or less thinking
than usual sets `effort` instead: `high` for spec, plan, work and fix, `low` for release.
Every other skill sets none, so the user's own level holds. Cheaper models are used only
in agents, which start with a fresh context: the reviewers on Sonnet (the breaker at
`high`), overridable per project with `models.review`, and the builder on the model
picked at approval. Fable can be picked as the builder but is never recommended, and
escalation stops at Opus.
**Why:** The prompt cache belongs to the model that wrote it, so a command that switches
model partway through a session re-pays for caching the whole conversation. #12 measured
it: `/proof-learn` on Sonnet late in an Opus session cost more than Opus would have. The
Nov 2026 model guide says the same, and says to try effort before changing model.
**Rejected:** Retuning the fixed per-command tiers to the new lineup (keeps paying the
cache cost on every short command). Per-command model overrides in `harness.json`: not
possible, because a skill's frontmatter is fixed in the plugin and only an agent takes a
model when it is spawned.
**Gotcha:** A skill's `effort` replaces the session's level for that turn rather than
raising it, so a user at `xhigh` or `max` gets `high` on the first reply of a judgement
command. `CLAUDE_CODE_EFFORT_LEVEL` overrides it.
**Gotcha:** `CLAUDE_CODE_SUBAGENT_MODEL` does not override an agent's frontmatter model;
only `CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1` does. A model passed when spawning an agent
overrides both.

## 2026-12-04 — Every close gives a reason; the board reads it  ([#37](https://github.com/jsamitt/proof-claude-plugin/issues/37))

**Decision:** Anything that closes an issue sets a reason: completed, not planned or
duplicate. In a cloud session that is `gh api -X PATCH repos/{owner}/{repo}/issues/{n}
-f state=closed -f state_reason=not_planned` (or `duplicate`). `board_reconcile` moves
completed issues to Shipped and takes the rest off the board; a missing reason counts as
completed.
**Why:** A ticked close from the cloud digest set no reason, so reconcile would have shown
dropped work as shipped. And `gh` prints reasons in capitals (`NOT_PLANNED`), so a
lowercase match never fired and closed-as-not-planned issues stayed on the board.

## 2026-12-04 — Without python3 the guards still check, and refuse what they can't read  ([#36](https://github.com/jsamitt/proof-claude-plugin/issues/36))

**Decision:** Both guards have a plain-shell backup mode for when python3 is missing or
fails. It applies the same rules more crudely and refuses any input it cannot fully read:
a failed decode, invalid bytes, an escaped key name. The hooks set `onFailure: block`.
**Why:** Without python3 the guards allowed everything without a word, and even a matched
rule's refusal needed python3 to be sent.
**Amends:** [The guard judges what runs](#2026-09-24--the-guard-judges-what-runs-not-what-is-mentioned).
Backup mode cannot split a command into parts, so it checks the whole text and may refuse
a commit message that mentions a dangerous command. A false refusal is the price of
having no python3.
**Rejected:** Blocking all work until python3 is installed, which stops every session on
that machine.
**Gotcha:** `onFailure` needs Claude Code v2.1.295+; older versions accept the field and
ignore it.
**Gotcha:** `\uXXXX` written by a Claude Code tool call can land in a file already
decoded. Check fixture bytes with `od -c`, and make every new guard test fail without its
fix.

## 2026-12-04 — Proof owns the judgement and borrows Claude Code's mechanics

**Decision:** Proof owns what Claude Code's built-ins cannot know: specs and acceptance
criteria, the criteria-and-risk reviewers, the board and this decisions file. It borrows the
mechanics: after a PR opens, `/proof-work` and `/proof-fix` offer `/steward` (the user
types it); `/proof-work`'s verify step suggests `/verify` when `commands.run` is set. Review
stays Proof's own: `/proof-review` does not call `/code-review`. `/proof-ship` is renamed
`/proof-release` so it is not mistaken for built-in `/ship` (push, PR, watch); the old name
stays as an alias for one release, then goes.
**Why:** `/code-review` has no acceptance criteria and no project risk areas, which is
exactly what makes Proof's review worth having. `/ship` and `/steward` start only when the
user types them, so Proof can only offer them, never run them. Running `/ship` on a branch
Proof already opened a PR for would review it a second time.
**Rejected:** Building Proof's own PR watch (the built-in does it); using `/code-review`
inside `/proof-review` (it would replace criteria-based review with correctness-only).

## 2026-10-13 — Unattended runs trust identities, not titles, and change only an allowlist

**Decision:** The retro routine acts only on retro issues opened by the repository owner
or by the login the run acts as, and a tick applies a config change by itself only for a
short allowlist (add to `review.risk_focus`, `design.rules` or `goals`; set
`voice.audience`; raise `models.builder_min`). Everything else waits for an interactive
`/proof-retro` and an explicit yes. Any future routine follows the same two rules.
**Why:** On a public repository anyone can open an issue, and as its author can edit and
tick it. The first draft found its issue by title, so a stranger's "Proof retro" issue
could make the routine open a pull request from the owner's account, including changes to
`ship.steps`, which `/proof-release` runs. Merging was the only gate.
**Rejected:** A denylist of guard keys written as patterns (`ship.*`, `verify.*`). Setting
the parent key (`ship`) replaces the whole block and matches no pattern, and the list
missed keys that weaken protection without running anything (`review.lenses`,
`project.docs`).

**Gotcha:** GitHub's `author_association` of `MEMBER` or `COLLABORATOR` does not mean the
author can write: an organisation member may only have read access. Check the author's
login against a known identity instead.

**Gotcha:** A routine acts as the owner, so its own issues, edits, commits and pull
requests count as owner activity in every other check. The nightly digest's "activity in
the last 24 hours" and the retro's "anything closed or merged" both had to leave the
routine's own work out explicitly.

## 2026-10-13 — A routine's output must land where the developer already looks

**Gotcha:** A routine posts as the repository owner, and GitHub never notifies you about
issues or comments from your own account. A green run that posts a comment on an old
issue is, in practice, unread.
**Decision:** The monthly retro is posted as a new issue that auto-add puts on the board,
not as a comment on the digest issue. The board and the top of the issue list are where a
solo developer already looks.

## 2026-10-12 — A spec waits at Spec Draft until it is explicitly approved

**Decision:** `/proof-spec` puts an issue at Spec Draft and asks a separate question:
approve the spec, or say what to change. Only an approval moves it to Ready to Dev and
applies the changes to other issues. Speccing an existing issue skips "issue or
Discussion?", and its body is replaced only on approval (until then the draft is a
comment). `/proof-work` refuses an issue without the `ready` label unless it is resuming.
**Why:** Choosing *Issue* was being read as approval, so a spec went straight to Ready
to Dev without the developer ever saying yes to it.
**Rule:** A stage gate is only as strong as the skills that read the stage. Adding one
means updating every reader of it (`/proof-work`, `/proof-handoff`, the chain) in the
same change. The first version of this gate lived only in `/proof-spec`, and review found
`/proof-work` would still build an unapproved spec.

---

## 2026-10-12 — Model tiers last one turn; the build runs on a model the developer picks

> **Amended 2026-12-04** by [Commands stay on the session's model](#2026-12-04--commands-stay-on-the-sessions-model-effort-and-agents-do-the-tuning--35) ([#35](https://github.com/jsamitt/proof-claude-plugin/issues/35)): skills no longer name a model; the builder choice, verification and escalation below still stand.

**Decision:** Each skill names a model in its frontmatter. `/proof-work` and `/proof-fix`
plan on Opus, recommend a builder model, and build in the `proof-builder` agent on the
model chosen at approval (`approve, here` builds in the session). The main session runs
`verify.steps` itself; two failed fix attempts on a builder that is not Opus escalate to
Opus without pausing.
**Why:** The build is most of an issue's cost, and the approval pause is already the
moment the developer reads the plan, so choosing the model there costs nothing extra.
Escalating without asking keeps `/proof-work`'s single pause.
**Rejected:** Making every skill delegate its work to agents so tiers hold across a whole
conversation — a rewrite of all eleven skills, and the conversational ones lose their
back-and-forth. Advice-only (each skill tells you to `/model`) — moves the job onto the
developer every run.

**Gotcha:** A skill's `model:` applies for the rest of the current turn only; the
session's model resumes at the developer's next message. So a tier holds for a skill that
runs start to finish, and only for the first reply of a conversational one.
`context: fork` would hold a model for a whole skill, but a forked skill cannot talk to
the developer.

**Gotcha:** `claude plugin validate` does not check `model:` values — `model: haikuu`
passes. `tests/frontmatter.test.sh` checks them instead, along with each skill's tier and
the unquoted-": " YAML trap.

**Verified (2026-10-12):** Proof's PreToolUse guards fire inside a subagent. A builder-like
subagent's `git push --dry-run origin main` was refused by the bash guard, and its Write to
`yarn.lock` by the write guard. The Stop hook does not fire when a subagent finishes —
which is why the main session, not the builder, runs `verify.steps`.

**Gotcha:** A pause that used to accept any reply must keep accepting it. Approval is read
by intent ("yes", "looks good"), with `approve, <model>` and `approve, here` as extras —
a fixed vocabulary turned the commonest replies into plan revisions.

## 2026-10-06 — Protect the default branch for one person, from real check names

**Decision:** `/proof-init` offers a GitHub ruleset for the default branch: no deletion or
force push, pull request required with **0 approvals**, and required checks taken from
the check runs on the latest pull request.
**Why:** Proof's guard only stops pushes from Claude Code on a machine with the plugin.
GitHub's own form suggests 1 approval, which locks a solo developer out, because you
can't approve your own pull request.
**Rejected:** Reading check names from the workflow files. A check's name depends on job
names, matrix values and `name:` keys, and a required name that never reports blocks
every merge. Names from a real run are the only ones known to report.

**Gotcha:** Private repositories on GitHub's free plan have no rulesets or branch
protection; the API answers 403 "Upgrade to GitHub Pro". The script reports that as a
`CHECK`, not a failure. Proof's local guard is then the only protection.

## 2026-10-06 — Quote a skill description that contains ": "

**Gotcha:** A colon followed by a space inside an unquoted `description:` is a YAML
parse error. The skill still loads, but with empty frontmatter, so Claude Code never
sees its description and won't offer it at the right moment. `proof-learn` and
`proof-retro` shipped like this. Quote any description that holds `: `, and run
`claude plugin validate` before merging, which catches it.

## 2026-10-06 — Size "design it here" by the design question, not the screen count

**Decision:** One change applied the same way across many screens (a token value, a
colour swap) counts as small, and so does refining an existing colour. It's drawn as a
few representative screens, today and after, side by side.
**Why:** A contrast fix that darkened three tokens across about 20 screens failed the
old "one or two screens, no new colours" test, but a four-screen before/after settled it
in one session.
**Rejected:** Keeping the screen count and sending app-wide token changes to "design it
elsewhere": a brief and a hand-off for a question one preview answers.

## 2026-10-06 — Absent config keys are reported, never silently treated as null

**Decision:** a key missing from `.claude/harness.json` is not the same as `null`. Skills
say once that the config predates the key and point to `/proof-init --refresh`, then fall
back sensibly (the changelog step uses a root `CHANGELOG.md`). `--refresh` compares the
config with the current template and asks about every missing key.
**Why:** a project set up by an older Proof had a changelog, but no `ship.changelog` key.
The build skipped the changelog step for every change, and nothing said so.

## 2026-10-06 — Auto-add is checked by behaviour, because its filter can't be read

**Decision:** `setup-board.sh` no longer reports "auto-add on" just because the workflow is
enabled. It reports open issues created since auto-add was saved that aren't on the board
(`ACTION NEEDED (auto-add-filter)`), and otherwise says the filter couldn't be verified.
`/proof-init` tells the user to replace GitHub's pre-filled filter, and to read it back.
**Gotcha:** GitHub pre-fills the auto-add filter with `label:bug`, so with the default only
bugs reach the board.
**Filter:** `is:issue is:open`, issues only. Proof moves work by issue, and each issue card
shows its linked PR; PR cards duplicate them and stay stranded in the first stage. The API exposes whether the workflow is enabled, never its filter.

## 2026-10-06 — Claude Design Systems are built through the Design System artifact type

**Decision:** `/proof-design` builds a project's Claude Design System with the Artifact
tool's Design System type, not `/design-sync` (which most setups lack, and which is for
syncing component libraries). Usage notes come from a grep of real usage, contrast is
measured for every pairing a note recommends, and scale coverage is reported.
**Why:** on the first real run, notes written from each token's intended role were wrong
in seven places across two review rounds, including a "safe" pairing that failed
contrast.

## 2026-10-06 — Specs carry user stories before acceptance criteria

**Decision:** `/proof-spec` writes a **User stories** section ("As a {specific user}, I
want {goal} so that {reason}") before the acceptance criteria, and every criterion must
serve a story. `/proof-work` and the reviewers receive the stories with the criteria.
**Why:** criteria say *what* must be true but not *for whom* or *why*. The reason is what
lets the build and the review judge a case the criteria did not foresee, and tying
criteria to stories exposes scope creep (a criterion serving no story) and gaps (a story
with no criterion).

## 2026-10-06 — /proof-init turns on the GitHub features Proof depends on

**Decision:** `setup-board.sh` checks that Issues and Discussions are on and that an
*Ideas* discussion category exists. Features that are off are reported as a decision, and
switched on with `gh repo edit` only after the user agrees (`--enable-repo-features`). A
missing category is walked through, since the API cannot create one. `/proof-spec` checks
before offering the Discussion landing and says when it is unavailable.
**Why:** Discussions are off on many repositories, so `/proof-spec`'s "park it as a
Discussion" option failed late, after the spec was written.
**Gotcha:** GitHub's GraphQL `hasDiscussionsEnabled` and REST `has_discussions` can briefly
disagree right after the setting changes. Re-read before concluding either way.
**Rejected:** turning features on silently. Discussions add a public tab on a public
repository, which is the owner's call.

## 2026-10-05 — Small designs are made in the spec; every design is recorded in the issue

**Decision:** `/proof-spec` can design a small visual change itself, on a Claude Design
canvas, using the project's design system. A design made in another tool goes through
`/proof-handoff`, which checks it against the code before anything is built and loops
with the design tool until nothing blocks. Whatever route a design takes, it is recorded
in the issue the same way (`_partials/design-record.md`): a frozen copy in the repo, one
row per state with its own acceptance criteria, components by their code names, and the
decisions made. `/proof-work` builds to it and the design reviewer checks against it.
**Why:** Designing in one tool and building in another makes the user the messenger,
checking twice by hand that the design can be built and that the build matches it. For
small changes the cheapest hand-off is none. For every change, "done" needs a fixed
target, or it means "close to the design".
**Rejected:** Attaching outside designs through `/proof-spec <n> <link>` with no check.
It records a design that may not be buildable, which moves the surprise from the design
to the build — the exact problem this exists to solve. Offering "design it here" without a design system: it produces a generic look that
quietly becomes the style.
**Gotcha:** Claude Design artboards are source files (`.dc.html`), so the frozen copy holds
exact values, not pictures. The canvas cannot be rendered to check it from the session, so
comparison works from the source.

## 2026-09-25 — New work is checked against existing work on the way in

**Decision:** `/proof-spec` starts by checking the idea against open issues, Discussions,
issues closed in the last 90 days and the decisions file, and settles every overlap,
supersession and contradiction in the session. `/proof-fix` and discovered work run a
duplicates-only version before filing. One shared partial, `_partials/overlap.md`.
**Why:** `/proof-plan --cleanup` only finds these after they are on the board, when the
context that would settle them has gone. At the door it is one question to someone who
has just been thinking about exactly this.
**Rule:** Settle at the start, apply on commitment: when the spec is approved, or the
Discussion is written (amended 2026-10-12; it was "at creation" before specs waited for
approval). Nothing about another issue changes before then, so an abandoned spec, or one
left at Spec Draft, leaves the board as it found it. In-flight
work is never closed, and a Discussion never supersedes an issue.
**Gotcha:** GitHub's built-in *Item closed* workflow moves every closed issue to the last
stage, so a duplicate closed by this check, by plan's cleanup or from the digest showed
up as **Shipped**. Anything closed without shipping is now archived off the board
(`board_archive`) in the same step. `/proof-init` also offers to delete that workflow and
*Pull request merged*. Where they are gone (every board Proof has set up so far), nothing
moves an issue to Shipped except `/proof-release`'s close-out, so an issue whose PR merged
waits at In Review until then. That is by design: a card reaches Shipped when it ships,
not when it merges (amended 2026-10-13, after #12 sat at In Review and was mistaken for a
broken board).

## 2026-09-24 — The every-issue skills form a chain that always asks

**Decision:** spec → work → review → ship → learn (with `/proof-fix` in place of spec and
work for bugs). Each step ends by asking whether to continue to the next step for the
same issue, pick up a different issue, or pause. Nothing moves on unasked.
**Why:** The user should never have to remember what comes next, but must stay in
control of when: shipping in particular is often batched across several issues, and
merging a PR is always the user's call.
**Gotcha:** A learnings sweep can only see the session it runs in. Work and ship often
happen in different sessions, so `learn` as only the final link would miss the build
conversation, which is where most lessons are. So `learn` is the last link **and** is
offered whenever a chain pauses.

## 2026-09-24 — Learn owns what the project knows; retro owns how the work goes

**Decision:** `/proof-learn` handles individual lessons about the product and the code,
and the decisions file. `/proof-retro` handles patterns across many issues, and changes to
process and config. Learn never proposes process changes; retro never writes the
decisions file directly.
**Why:** Spotting repeated lessons had ended up in three places — learn's review, the
retro, and the nightly digest — each re-deriving it. Now a repeat is tagged once, the
moment it is found (a **🔁 Repeat of** comment), and the retro counts the tags rather than
re-reading everything. A retro finding that is really a lesson goes through the learning
durability gate instead of skipping it.

## 2026-09-24 — The guard judges what runs, not what is mentioned

**Decision:** The bash guard splits a chained command on `&&`, `||`, `;` and newlines,
sets aside parts that only record text (`git commit`, `log`, `show`, `diff`, `grep`,
`tag`, `notes`, `blame`), and checks everything else **together**.
**Why:** Matching the whole command as text refused a test that merely *mentioned* a
destructive database command, and would have refused a commit message describing one —
including the commit that added the rule. Checking the remaining parts together, rather
than one at a time, keeps SQL like `psql -c "SELECT 1; DROP TABLE x"` caught even
though the split lands inside the quotes.
**Rejected:** Checking each part separately — it misses exactly that SQL case.
**Gotcha:** Test the guard from a file (`tests/pre-bash-guard.test.sh`). A test written
inline in a shell command contains the very phrases it tests, and the live guard will
refuse the test itself.

## 2026-09-24 — Changelog lines are written with each change; ship only assembles them

**Decision:** `/proof-work` and `/proof-fix` add a line to `[Unreleased]` in the same PR
as the change. `/proof-release` renames that section to the new version on a release branch
and opens it as its own PR, then deploys once that is merged.
**Why:** The base branch is protected, so a release cannot commit files at deploy time —
an earlier `/proof-release` (then called `/proof-ship`) told itself to commit the version
bump after deploying, which the push guard would have refused. And an entry written while
the change is fresh says *why*; one reconstructed from commit messages at release time only
says *what*.

## 2026-09-24 — Bugs get their own path

**Decision:** `/proof-fix` handles bugs instead of `/proof-spec` then `/proof-work`.
**Why:** Those two are built around something that should exist. A bug is something that
does not work, and the costly mistake is fixing the symptom — so the bug path demands a
reproduction and a proven root cause before any fix, stops after three wrong theories,
and requires a test that fails before the fix and passes after. Most releases of the
first project Proof was used on were bug fixes, so bugs needed a first-class path.

## 2026-09-24 — What GitHub's API can and cannot do to a project board

**Decision:** `setup-board.sh` automates everything the API allows, and `/proof-init`
walks the user through the rest one step at a time, re-running the script to confirm
wherever the API can read the result.
**Can:** set Status options (`updateProjectV2Field` with `singleSelectOptions`), link a
repo, add items, read workflows and whether each is enabled, and delete a workflow.
**Cannot:** create or enable a workflow (so *Auto-add to project* is manual), or read or
set the default repository (not in the schema at all).
**Gotcha:** `singleSelectOptions` replaces the whole option list. Options sent without
their existing `id` are recreated, and every card loses its status. Always send the IDs
back. Renaming a new board's Todo/In Progress/Done in place (same ID) also keeps the
built-in workflows pointed at the right stages.
**Gotcha:** `deleteProjectV2Workflow` on a built-in workflow is permanent. It disappears
from the list and the API cannot recreate it. Only do it on the user's explicit yes.

## 2026-09-24 — Scripts must run on macOS's stock bash 3.2

**Decision:** No `mapfile`/`readarray`, no associative arrays (`declare -A`), and no bare
`"${arr[@]}"` on a possibly-empty array under `set -u`. Use `while IFS= read -r` loops,
a `case` function for lookups, and `${arr[@]+"${arr[@]}"}`.
**Why:** `#!/usr/bin/env bash` on a Mac resolves to `/bin/bash` 3.2 unless the user has
installed a newer bash. `setup-board.sh` died on its first `mapfile`, so the board and
labels never got created. `stop-verify.sh` died the same way, so a project that turned
on `verify.on_stop` got **no verification at all, silently**.
**Gotcha:** Check with `/bin/bash -n` *and* a real run under `/bin/bash`. Syntax
checking passes while `mapfile` still fails at runtime.
**Gotcha (2026-12-04, [#36](https://github.com/jsamitt/proof-claude-plugin/issues/36), [#37](https://github.com/jsamitt/proof-claude-plugin/issues/37)):** `${var//pat/…}` and `${s#*pat}` are
quadratic in bash 3.2. In a hook with a timeout and `onFailure: block`, slow means refused
(a 23KB command took 11 seconds); use sed, tr or awk for anything that grows with input.
An apostrophe in a comment inside a single-quoted `python3 -c '…'` block ends the quote,
and bash reports the error lines away from it.

## 2026-09-24 — Declare nothing in the manifest that lives in a standard folder

**Decision:** `plugin.json` holds only metadata. `skills/`, `agents/` and
`hooks/hooks.json` are all found automatically, and none of them is named in the
manifest.
**Why:** Twice now, naming a standard folder in the manifest broke the plugin in a way
validation did not catch. Listing agents as file paths loaded zero agents. Pointing
`hooks` at `./hooks/hooks.json` loaded the same file twice — one Claude Code version
accepted it silently, a newer one refused to load the plugin at all ("Duplicate hooks
file detected").
**Gotcha:** Different Claude Code versions check manifests differently. A plugin that
loads cleanly in one place can fail in another, so the real check is `claude plugin list`
showing **Status: enabled** on the machine that will actually use it.

## 2026-09-24 — Routines must be created on the Routines page, with repositories attached

**Decision:** `/proof-init` walks the user through creating the nightly routine at
claude.ai/code/routines rather than creating it with a scheduling tool.
**Why:** The scheduling tools available to a session cannot attach repositories or
connectors. A routine created that way started a session with no repositories, could not
read or post anything, and still reported a green, successful run. It was only caught by
checking for the digest.
**Gotcha:** A green run status means "did not crash", never "did the job". Always confirm
a routine by its output.
**Amended 2026-12-04 (#37):** Routines are now called *scheduled tasks*, and `/schedule`
sets one up for the repository it is run from. The page is still the route, now because it
is where both repositories (the project and Proof) and the connectors are chosen up front;
the prompt also attaches a missing repository itself. Not verified: whether `/schedule`
can attach a second repository. Cloud runs also cannot reach the board at all (GitHub's
proxy blocks GraphQL), so they report owed board changes and `board_reconcile` catches up
locally.

## 2026-09-24 — "Command not found" is not a failing test

**Decision:** The finish-line check (`stop-verify.sh`) treats exit code 127 as "could not
run" — a note, not a block.
**Why:** Fresh cloud workspaces do not have a project's packages installed. Treating the
missing test runner as a failure blocked every session from finishing, on every turn,
even when no code had changed.
**Rejected:** Installing dependencies inside the hook — slow, disk-hungry, and the wrong
job for a guard.

## 2026-09-24 — Let the plugin find `agents/` on its own

> **Superseded 2026-09-24** by *Declare nothing in the manifest that lives in a standard
> folder* — this is one case of that rule.

**Gotcha:** Listing agents in `plugin.json` as an array of file paths installs without
error, passes validation, and **registers zero agents**. The directory-string form does not
install at all. Leaving the `agents` key out and letting the default `agents/` folder be
discovered is the only form that loaded all four reviewers.
**Why it matters:** `/proof-review` would have run with no reviewers and nothing would
have said so. `claude plugin details proof` is the check — validation alone is not.

## 2026-09-24 — Quote the plugin path in hook commands

**Gotcha:** `${CLAUDE_PLUGIN_ROOT}` unquoted in `hooks.json` breaks on any machine whose
plugin path contains a space, and a hook that fails to start fails silently — every guard
simply stops running. Quote it: `"\"${CLAUDE_PLUGIN_ROOT}/scripts/hooks/x.sh\""`.

## 2026-09-24 — A `.gitignore` exception cannot reach inside an ignored folder

**Gotcha:** With `.claude/` ignored, `!.claude/harness.json` does nothing — git never looks
inside an ignored folder. Ignore the contents instead: `.claude/*` followed by the
exceptions. `/proof-init` fixes this when it sees it.

## 2026-09-23 — No project facts in the plugin

**Decision:** Every command, deploy step, board stage and risk area lives in each
project's `.claude/harness.json`. Skills say "run the project's test command", never a
specific command.
**Why:** The harness Proof was adapted from had its project baked into its skill text,
which made most of it inapplicable anywhere else.
**Rejected:** Per-project copies of the plugin — they diverge within weeks, and every fix
has to be made twice.
