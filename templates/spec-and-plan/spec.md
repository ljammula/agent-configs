<!--
Copy next to the work as spec.md and replace every <...>.
A spec says what to build and how to tell it is right; how to build it goes in plan.md.
Agree the spec before writing the plan. Delete a section that does not apply; never leave one empty.
Before handing it off, check:
- The problem has evidence and names no solution.
- Non-goals cover the obvious next asks.
- Someone else could write a test from each acceptance criterion as written.
- No files, tables, endpoints or libraries; those go in the plan.
- Every open question has an owner and a default.
For edge cases, cover what applies: time zones and clock changes, offline,
failure and retry, permissions, deleted or missing data, two devices or users
at once, limits.
Then delete this comment.
-->
# Spec: <feature>

## Problem

<What users cannot do today, and the evidence: a ticket, a number, a quote.>

## Users

<Who hits this, and where: iOS, Android, web, API.>

## Goals

- <Observable outcome.>
- <Metric: from <value> to <value> by <date>, if there is one.>

## Non-goals

- <Nearby thing this does not do.>

## Acceptance criteria

1. <When <action> in <state>, <observable result>.>

## Edge cases

1. <Case>: <expected behaviour>.

## Open questions

- <Question> Owner: <who>. Needed before: <plan step or date>. Default: <answer if nobody decides>.
