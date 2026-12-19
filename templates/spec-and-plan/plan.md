<!--
Copy next to spec.md as plan.md and replace every <...>.
A plan says how to build the spec, in what order, and how each step is checked.
A plan with a gap is worse than none: whoever follows it, person or agent, trusts the gap too.
Each step is one reviewable commit that leaves the verify command passing.
Delete a section that does not apply, such as Release when nothing ships.
Before handing it off, check:
- Every step names its files and a check that can fail.
- Every acceptance criterion and edge case appears under some step's Covers.
- No step adds scope the spec does not ask for.
- A manual check says what to do and what you should see.
- Every risk has a fallback.
Then delete this comment.
-->
# Plan: <feature>

Spec: <path or link>. Verify: `<the one command that runs every check>`.

## Before starting

- `<verify command>` passes on `<branch>` at `<sha>`.
- Open questions: <answered, or the default used>.
- Assumptions: <what this plan takes as given about the code; mark any you have not checked>.

## Steps

### 1. <One change>

- Files: `<path>`
- Change: <what changes, in a sentence or two>
- Check: `<command>`; <test name> covers <case>
- Covers: <acceptance criteria and edge case numbers>

Order: <which steps need which; which can run in parallel>.

## Leave alone

- <Files or behaviour that must not change.>

## Risks

- <What could go wrong.> Caught by: <step and check>. Fallback: <what to do instead>.

## Release

- Order: <for example migration, then server, then app>.
- Older app versions: <what they see>.
- Roll back: <how>.

## Done

- Every acceptance criterion and edge case has a passing test or a recorded manual check.
- `<verify command>` passes.
- <Live check: what you run in the app and what you see.>
