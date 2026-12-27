# <Project> — agent guide

<One sentence: what the project is and its main parts.> Terms are defined in `GLOSSARY.md`.

## Commands

Run every command here before writing it down; a command that does not work is worse than none.

| Task | Command |
|---|---|
| Every check a change must pass | `make verify` (define it in the `Makefile`; CI, where the repo has it, runs the same) |
| One test | `<run a single test by name>` |
| <Contract, end-to-end or integration suite> | `<command>` |
| Run the app | `<command and port>` |

## Layout

```text
<path>/   <what lives here, one line per folder an agent will touch>
```

## Rules

What the code does that a reader cannot guess from one file. Each rule names where it applies.

- <Wiring: where a new endpoint, job or model must be registered, and what breaks if it is not.>
- <Shapes: the error format, status codes, response fields other code or tests rely on.>
- <Data: migrations, soft deletes, ordering and default limits.>
- <Generated or vendored code that must not be edited by hand, and how to regenerate it.>

## Tests

- <Where tests live, the helpers they use, and how they get a database or fixtures.>
- When you change behaviour an existing test asserts, change the test in the same commit and say why.
