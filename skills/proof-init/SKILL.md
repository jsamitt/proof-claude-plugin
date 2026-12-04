---
name: proof-init
description: Use once per project — not part of every issue — when setting up the Proof harness for the first time, or when its configuration is out of date — inspects the repo, asks what it cannot infer, and writes .claude/harness.json plus the GitHub board and labels
model: inherit
---

# Initialise Proof on a project

Writes `.claude/harness.json` — the file every other Proof skill reads. Run once per
project. Re-run when commands, deploy steps or risk areas change.

```
/proof-init
/proof-init --refresh     # update an existing config, keep what is still true
```

Talk to the user per `_partials/voice.md` throughout.

## 1. Infer everything you can

Do the reading before the asking. The user should confirm, not dictate.

- `package.json` scripts (root and any sub-app), plus lockfiles and CI workflows —
  CI is the most reliable source of the *real* test command
- Existing project docs (`CLAUDE.md`, `README.md`, `CONTRIBUTING.md`) — often state
  the build, deploy and conventions outright
- Framework and platform signals: `app.json`/`eas.json`, `next.config`, `vite.config`,
  `Dockerfile`, `railway.json`, `vercel.json`, `fly.toml`
- Test files actually present — and be honest if there are almost none
- `.env` files and other secrets, for `protected_paths` (record the paths, never read
  the values)
- Whether a GitHub project board already exists for this repo

## 2. Ask only what you could not infer

One question at a time, each with your inferred answer as the default so the user can
confirm in a word. Cover, in order:

1. **What is this project, in a sentence** — and who uses it
2. **Commands** — present what you found; ask only about gaps
3. **How it gets shipped** — the real sequence, in order, including any manual steps
4. **Risk areas** — the brief for the risk reviewer. Ask directly: *what would be
   genuinely bad if it broke?* Payments, auth, user data, privacy/regulatory exposure,
   store compliance, anything irreversible. This answer does more for review quality
   than anything else in the config.
   Then, with those risks in view, ask whether builds should ever run below a given
   model (`models.builder_min`: `haiku`, `sonnet`, `opus`, or no floor). Suggest
   `sonnet` when the risks include money, auth or data loss; otherwise no floor.
   Then ask which model the reviewers should run on (`models.review`: `haiku`, `sonnet`,
   `opus`, `fable`, or the default). Suggest `opus` when the risks include money, auth or
   data loss; otherwise the default (Sonnet), which is cheaper and enough for most diffs.
   Write the value in lower case, or `null` for the default.
5. **Goals** — two to four things the project is trying to achieve right now, in plain
   words (*"Pass App Store review"*, *"Grow Pro sign-ups"*). Every priority rating will
   name the goal it serves, so these are worth a minute. Skip if the user has none yet;
   never invent them.
6. **Changelog and version** — if the repo has a changelog or a version file, confirm
   which files hold the version and which is the changelog. Look at the last release
   commit to see how they move together. Ask whether it ships to an app store that needs
   "What's New" text (`ship.store_notes`).
7. **Board** — stage names, or accept the defaults

Do not ask about anything you can see. Asking a user to type a command that is sitting
in their CI file is how a setup tool earns a reputation for being tedious.

## 3. Write the config

Copy `templates/harness.json` and fill it in. Rules:

- **Refreshing (`--refresh`):** compare the existing config with the current
  `templates/harness.json`. Every key the template has and the config lacks was added in
  a newer Proof (for example `ship.changelog`, `ship.store_notes`, `goals`,
  `labels.needs_design`). Ask about each, in the step 2 order, inferring an answer where
  you can (a `CHANGELOG.md` → `ship.changelog`). Keep every existing value the user has
  not changed, and say which keys you added.

- Run each command you record once, if it is safe and quick. A command that fails
  **today** can go in `commands`, but not in `verify.steps`. Otherwise every piece of work
  fails verification before it starts. Tell the user it fails and why.
- A command you are not sure about is `null`, not a guess. `null` means the skills skip
  that step and say so; a wrong command means they run something meaningless and pass.
- `verify.manual` holds checks only the human can do — simulator runs, device testing,
  visual checks. Skills surface these; they never claim them as done.
- `ship.steps` is an ordered list of `{name, run}`, optionally `{expect}` for a smoke
  test. Manual steps get `run: null` and are presented as instructions.
- `review.risk_focus` is prose, one concrete risk per line, in the project's own terms.

Show the finished config and **pause for approval** before writing.

## 4. Set up the board and labels

Only after the config is approved:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/setup-board.sh"   # reads .claude/harness.json
```

The script lives in the plugin, not the project, so always call it by that path.

**It needs GitHub's command-line tool (`gh`), signed in with project access, on the
user's own computer.** Cloud sessions have `gh`, but GitHub's proxy there blocks GitHub
Projects (the board), `gh issue` and `gh pr`, so the board cannot be created from one. If
you are in one, say so plainly, skip this step, and tell the
user to run `/proof-init --refresh` in Claude Code on their own computer. Do not report the
board as set up. Until it runs, priority labels do not exist, so anything that applies a
rating will have nothing to apply. If board creation fails on permissions, the fix is
usually `gh auth refresh -s project,read:project`. If the user would rather not, set
`board.enabled` to false. Labels alone still work.

### What the script does on its own

It is idempotent, so it's safe on a board that already has some of this.

- creates the board and links the repo
- sets the Status stage options from `board.stages`. A new board's *Todo / In Progress /
  Done* are renamed in place, so existing cards and GitHub's built-in workflows keep
  pointing at the right stages. Never set these options by any other route: sending
  options without their existing IDs wipes every card's status.
- adds every open issue that isn't on the board yet (the *Proof digest* issue stays off)
- creates the labels

### What needs the user: walk them through it, one step at a time

The script flags each step below with a tag. Steps 1, 3 and 6 you can finish yourself
once the user agrees; GitHub's API cannot do the rest. Go through
each flagged step **as its own exchange**: say what it's for in one line, give the link and
the exact clicks, then **wait for the user** before moving on. Do not batch them into one
list, and do not move to step 5 until each is done or explicitly skipped. Where the API
can confirm the result, **re-run the script and check**. The user saying "done" is not
confirmation.

1. **`DECIDE (repo-features)`** — ask this first. Proof files work as **Issues** and
   parks worked-out ideas as **Discussions** (`/proof-spec`'s second landing option;
   `/proof-plan` and the overlap check read them). Either can be switched off on a
   repository. Name what is off and what each is for, and say plainly that turning on
   Discussions adds a Discussions tab to the repository (visible to anyone who can see
   it). On a yes, re-run the script with `--enable-repo-features` and confirm it reports
   them on. If the user declines Discussions, say that `/proof-spec` will offer issues
   only, and move on.
2. **`ACTION NEEDED (ideas-category)`**: rare, because GitHub creates an *Ideas* category
   when Discussions are switched on, but it can be deleted or renamed. Nothing in the API
   can create one. Steps: the link the script prints → Name: `Ideas`, Format:
   *Open-ended discussion* → Create. Re-run the script and confirm it reports the
   category present.
3. **`ACTION NEEDED (pr-merged-workflow)` and `DECIDE (item-closed-workflow)`** — the two
   built-in close/merge workflows, handled **oppositely**. The board's **Shipped** stage
   means *merged to the default branch* (board.md: "PR merged → shipped"); `/proof-release`
   is the separate release of already-merged work. So:
   - **"Pull request merged" → keep it ON, targeting the shipped stage.** A merge happens
     on GitHub, **outside any skill run**, so this workflow is the only thing that moves a
     card to Shipped reliably in the moment — without it, issues stick in In Review (the
     exact failure this step prevents). The API cannot enable or retarget it, so if the
     script reports it off (`ACTION NEEDED (pr-merged-workflow)`), walk the user through it
     as its own step: `<board>/workflows` → **Pull request merged** → set Status to the
     shipped stage → Save and turn on. On a board this script set up, the renamed
     Done→Shipped option keeps an already-on workflow pointing at Shipped; the API can't
     read the target, so ask the user to confirm it reads the shipped stage. Treat
     `board_reconcile` (run by `/proof-release` and `/proof-plan`) as the skill-side
     backstop, not a replacement — it only sweeps on the next skill run, not at merge.
   - **"Item closed" → offer to remove it.** It fires on *every* close — duplicates and
     not-planned included — which is why `board_archive` exists to undo it. Remove it with
     `--remove-done-workflows` (permanent; recommended, so only real merges reach Shipped),
     or keep it if the user would rather lean on `board_archive`. Reversible alternative:
     toggle it off at `<board>/workflows`.
4. **`ACTION NEEDED (auto-add)`** or **`ACTION NEEDED (auto-add-filter)`**. Without
   auto-add, only issues a Proof skill touches reach the board; issues opened on the
   GitHub website or by other tools never do. Steps: `<board>/workflows` → *Auto-add to
   project* → Edit → Repository: this repo → Filter → Save and turn on. Free accounts get
   one auto-add workflow.
   **The filter is the trap.** GitHub pre-fills it with `label:bug` (for example
   `is:issue,pr is:open label:bug`), which silently skips every issue that isn't a bug.
   Tell the user to **replace** it with exactly `is:issue is:open` (issues only: Proof
   tracks work by issue, each issue card already shows its linked PR, and PR cards would
   sit in the first stage forever because no skill moves them), and ask them to
   read back what the filter box says. The API can see that auto-add is on but never its
   filter, so the user's read-back is the only direct check.
   Then re-run the script. It checks behaviour: any open issue created since auto-add was
   saved that isn't on the board is reported as `auto-add-filter`. With no new issues
   yet, it can't prove the filter either way. Say so, and record the user's read-back as
   the confirmation.
5. **`CHECK (default-repo)`**: where *+ Add item* on the board creates issues. Steps:
   `<board>/settings` → Default repository → this repo. Nothing can read this setting,
   so ask the user to confirm it's set, and record that the confirmation is theirs.

6. **`DECIDE (branch-protection)`**: the default branch has no protection on GitHub.
   Proof's bash guard refuses pushes straight to it, but only in Claude Code on a machine
   with the plugin installed; a push from anywhere else goes through. Show the user the
   settings the script proposes and why each is set that way for one person:
   - block deletion and force pushes
   - require a pull request, with **0 approvals**: GitHub won't let you approve your own
     pull request, so requiring one locks you out of your own repository
   - required checks: only the ones the script found on the latest pull request. None
     found means none required, because a required check that never runs blocks every
     merge. If CI exists but hasn't run on a pull request yet, say so: re-run after the
     first one to add its checks by hand at `settings/rules`
   It changes a repository setting, so ask. On a yes, re-run the script with
   `--protect-default-branch` and confirm it reports the ruleset created.
   **`CHECK (branch-protection)`** instead means a private repository on a plan without
   rulesets. Nothing can be turned on; say that Proof's local guard is the only
   protection, and that GitHub Pro or a public repository adds it.
   **Already protected** (the script says "left as is"): say so and move on. Never
   change protection someone already set up.

If the user skips a step, note it as an open item in the hand-back (step 9).

## 5. Load Proof for anyone who opens the project

Write `.claude/settings.json` so Claude Code offers or loads Proof automatically, on the
user's computer and in cloud sessions:

```json
{
  "extraKnownMarketplaces": {
    "proof": { "source": { "source": "github", "repo": "jsamitt/proof-claude-plugin" } }
  },
  "enabledPlugins": { "proof@proof": true }
}
```

If the file already exists, **merge** these keys in. Never overwrite other settings.

Then check `.gitignore`. Both `.claude/harness.json` and `.claude/settings.json` must be
tracked. The common trap: a rule that ignores the whole `.claude/` folder **cannot** be
undone for a single file inside it. Git will not look inside an ignored folder, so a
`!.claude/harness.json` line after it does nothing. Replace the folder rule with one that
ignores the folder's *contents*:

```gitignore
.claude/*
!.claude/harness.json
!.claude/settings.json
```

Then verify with `git check-ignore` that both files are tracked and
`.claude/settings.local.json` is still ignored. Say what you changed.

If `/proof-` commands do not appear in a cloud session, check that the session can reach
GitHub, and that the project's `.claude/settings.json` is on the branch the session
cloned.

## 6. Seed the decisions file

If `learnings.file` does not exist, create it with a short header explaining what it is
and how entries get there. Do not backfill it with invented history.

## 7. Optional: the nightly digest

Ask whether the user wants a short digest posted after days they work on the project
(see `_partials/digest.md`). If not, skip this step.

If yes:

1. **The config and settings must be on the default branch first.** The nightly run
   clones the default branch. If steps 3–6 are on a feature branch, say so and wait for
   the merge before going further.
2. **Create the digest issue** titled **Proof digest**, with the body from the end of
   `_partials/digest.md`. Ask the user to **pin** it; that cannot be done from here.
3. **Fill in `templates/nightly-prompt.md`** with the project repository, the owner's
   GitHub login, their time zone, and the digest issue number. Show the finished prompt.
4. **The user creates the scheduled task on the web page, not you.** The page is where
   both repositories and the connectors are chosen up front; `/schedule` sets a task up
   for the repository it is run from, and a task missing the Proof repository runs,
   reports success, and does nothing. (The prompt attaches a missing repository itself,
   but attaching both here is the reliable path.) Walk the user through it:
   - Open **Scheduled tasks** on claude.ai/code (claude.ai/code/routines; they were
     called *routines* until recently) → **New**
   - Name it, paste the prompt
   - **Repositories:** add the project repository **and** `jsamitt/proof-claude-plugin`
   - **Trigger:** Schedule → Daily, at their chosen time. It is entered in local time and
     handles daylight saving
   - **Model:** Sonnet, if the page offers a choice. The task reads Proof's skill files
     as text, so their `effort` settings do not apply; the model and effort set here
     are what it runs on
   - **Connectors:** keep GitHub if listed; remove the rest. A scheduled task can use
     every tool it is given without asking
   - **Create**, then **Run now**
5. **Confirm it worked by the digest, not the status.** A green run only means it did not
   crash. Check the digest issue for a new comment. If there is none, the run's transcript
   (open it from the task's page) says why. The digest says, in one line, when the
   board could not be updated from the cloud; the next `/proof-plan` on the user's
   computer catches it up.

## 8. Optional: the monthly retro

Ask whether the user wants a retro to appear by itself about once a month (see
`/proof-retro`). It is separate from the nightly digest and changes nothing about it. If
not, skip this step.

If yes:

1. **The config must be on the default branch first**, as for the digest.
2. **Make sure the `proof-retro` label exists**: re-run `scripts/setup-board.sh`, which
   creates it. (The retro creates it too if it can, but a project set up before the
   label existed is better fixed now.)
3. **Fill in `templates/retro-prompt.md`** with the project repository, the owner's GitHub
   login and their time zone. Show the finished prompt.
4. **The user creates the scheduled task on the web page, not you**, for the same reason
   as the digest. Walk them through it:
   - Open **Scheduled tasks** on claude.ai/code → **New**; name it so it is clearly not
     the digest, e.g. *Proof retro — {repo}*, and paste the prompt
   - **Repositories:** add the project repository **and** `jsamitt/proof-claude-plugin`.
     Without both it runs, reports success, and does nothing
   - **Trigger:** Schedule → **Weekly**. If only Daily is offered, Daily works too: each
     run checks whether a retro is due and stops if not, so the extra runs are short
   - **Model:** Sonnet, if the page offers a choice. A scheduled run starts a fresh
     session, so a smaller model costs no cache, and the retro reads more than it judges
   - **Connectors:** keep GitHub if listed; remove the rest
   - **Create**, then **Run now**
5. **Confirm it worked by its output.** After **Run now**, either a **Proof retro:** issue
   appears, or the run's transcript ends with one line saying why nothing was due. A
   project with no closed issues or merged pull requests in the last 30 days has nothing
   to look back on yet; that line is the correct result.

## 9. Hand back

Report: the config path, what you inferred vs. what the user told you, the board URL,
and the one-line next step — `/proof-spec "<something you want to build>"`.

List anything from step 4 that is still open **first**: Issues or Discussions left off
(and what that means: no Discussion landing in `/proof-spec`), a missing Ideas category, a
skipped or unconfirmed auto-add workflow or default repository, the done-workflows
decision if it was deferred, and an unprotected default branch (declined, or not
available on the repository's plan). Give the link for each.

Flag honestly anything that will limit the harness: no test command, an empty test
suite, no typecheck, no board permissions, a board not yet created because this was a
cloud session. The user should know where the safety net has holes before they rely on it.
