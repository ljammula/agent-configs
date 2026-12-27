---
name: handoff
description: >
  Write the handoff for a new session: a dated handoff file in the project's
  notes repo and a start prompt to paste. Use when the user asks for a handoff,
  a handoff blurb, or whether to hand off to a new session, and before stopping
  with agreed steps unfinished.
---

# Handoff

A fresh session must be able to continue from the handoff alone, with no
question back to the user and nothing re-derived.

## Should we hand off?

Answer yes or no first, with the reason:

- **Yes:** the context is long (several compactions, or it has gone stale and
  you are re-reading files you already read); the next steps are decided; no job
  is mid-flight, or the running job is written down well enough to pick up.
- **No:** a job is running and only this session knows how to read it; a fix is
  half-applied; or a decision is pending that the next session cannot make.
  Say what to finish first.

## Where it goes

1. The project's notes repo: the pointer in its `AGENTS.md`/`README.md`, else
   `~/code/<project>-notes`. Use the repo's own layout: an existing
   `HANDOFF-*.md` or `handoff-*.md` naming, `STATUS.md`, `HISTORY.md` or
   `history.md`.
2. No notes repo: print the handoff in chat only, and update the project's
   memory entry for the current goal (one line, absolute date). Never write a
   handoff into the code repo.

## The file

`HANDOFF-<yyyy-mm-dd>-<topic>.md`, in the dated present tense, about one page:

```text
# Handoff <date>: <topic>

<Hard rules: link to the file that holds them; never copy them.>
<Supersedes: the earlier handoff whose next steps this replaces, if any.>

## Start prompt
  (a text block: "Read <path> and do its Next steps in order." plus any start
  condition, e.g. a time window or a usage limit)

## State
  table: repos with branch and SHA; pushed or not; open PRs; running or
  scheduled jobs (where, how to read them); shared resources and their limits;
  what was measured, with the number

## Ruled out
  up to 5 lines, "tried X, failed because Y (evidence)", so no session retries
  it; drop the section when nothing was

## Next steps
  numbered, in order, each with the exact command and its done criterion;
  the decision rule where a result changes the path ("no misses: stop and
  record ...")
```

When a session tries a step and stops, append to the same file instead of
writing a new one: `## Attempt <date> <time>: <outcome>` with what was run,
what it read and what is left.

## Then

1. Update `STATUS.md` (one row: current state and a pointer to the handoff);
   append the session's results to the history file. Results go in history,
   not in the handoff.
2. Commit in the notes repo (`git commit -F <file>`); push if it has a remote.
3. List uncommitted or unpushed work in the code repos in the State table, or
   commit it first. Nothing may exist only in this session.
4. Print the start prompt in chat as a `text` block for the user to paste.

## Do not

- Restate rules that live in `CLAUDE.md`, `AGENTS.md` or a rules file: link them.
- Narrate the session's history in the handoff.
- Write a next step without its command, or a "check X" without what result
  means what.
