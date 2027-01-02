#!/usr/bin/env bash
# Offline tests for claude/hooks/done-gate.py, on throwaway repos.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HOOK="$ROOT/claude/hooks/done-gate.py"
PYTHON="${PYTHON:-python3}"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t.invalid
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
unset GH_REPO
failed=0

# repo <name> <owner> <check exit code>: a repo with scripts/check.sh that counts its runs.
repo() {
  git init -q -b main "$T/$1"
  git -C "$T/$1" remote add origin "https://github.com/$2/$1.git"
  mkdir -p "$T/$1/scripts"
  printf '#!/bin/sh\necho ran >>%q\necho "check output"\nexit %s\n' "$T/$1.runs" "$3" >"$T/$1/scripts/check.sh"
  git -C "$T/$1" add -A && git -C "$T/$1" commit -qm init
}
runs() { [ -f "$T/$1.runs" ] && wc -l <"$T/$1.runs" | tr -d ' ' || echo 0; }
# expect <name> <exit code> <folder> <command>
expect() {
  local got
  jq -n --arg c "$4" --arg d "$T/$3" '{tool_input:{command:$c},cwd:$d}' | "$PYTHON" "$HOOK" >"$T/out" 2>&1
  got=$?
  if [ "$got" = "$2" ]; then echo "ok $1"; else echo "FAIL $1: exit $got, want $2"; sed 's/^/    /' "$T/out"; failed=1; fi
}
count() { if [ "$(runs "$2")" = "$3" ]; then echo "ok $1"; else echo "FAIL $1: $(runs "$2") runs, want $3"; failed=1; fi; }

repo good ljammula 0
repo bad ljammula 1
repo other someoneelse 1

expect "passing check lets a PR open" 0 good "gh pr create --title x --body-file f"
expect "same commit is not checked again" 0 good "gh pr create --fill"
count "the check ran once" good 1
expect "failing check blocks a PR" 2 bad "gh pr create --title x --body-file f"
grep -q "check output" "$T/out" && echo "ok the failure shows the log" || { echo "FAIL log not shown"; failed=1; }
expect "failing check blocks pr ready" 2 bad "gh pr ready 12"
expect "failing check blocks a push to main" 2 bad "git push origin main"
expect "bare push on main" 2 bad "git push"
expect "HEAD:main refspec" 2 bad "git push origin HEAD:main"
expect "full ref and force" 2 bad "git push -u origin +refs/heads/main"
expect "git -C from another folder" 2 good "git -C $T/bad push origin main"
expect "cd then publish" 2 good "cd $T/bad && gh pr create --fill"
expect "cd with a relative path" 2 good "cd ../bad; git push"
expect "cd to a variable" 2 good 'cd "$SOMEWHERE" && gh pr create --fill'
expect "env prefix" 2 bad "GH_PAGER= gh pr create --fill"
expect "redirect after push" 2 bad "git push origin main 2>&1 | tail -3"
expect "draft PR passes" 0 bad "gh pr create --draft --title x --body-file f"
expect "ready --undo passes" 0 bad "gh pr ready --undo"
expect "branch push passes" 0 bad "git push -u origin feat/x"
expect "dry run passes" 0 bad "git push --dry-run origin main"
expect "branch delete passes" 0 bad "git push origin --delete main"
expect "text that only mentions a push" 0 bad "echo 'git push origin main'"
expect "unrelated command" 0 bad "git status"
# Forms a shell accepts that must still be gated.
expect "substitution" 2 bad 'URL=$(gh pr create --fill)'
expect "substitution in quotes" 2 bad 'echo "url: $(gh pr create --fill)"'
expect "line continuation" 2 bad $'git push \\\n  origin main'
expect "inside if" 2 bad "if true; then git push origin main; fi"
expect "git -C \$PWD" 2 bad 'git -C "$PWD" push origin main'
expect "git -C to an unknown folder" 2 good 'git -C "$SOMEWHERE" push origin main'
repo "with space" ljammula 1
expect "quoted path with a space" 2 good "git -C \"$T/with space\" push origin main"
expect "quoted env value" 2 bad 'GIT_SSH_COMMAND="ssh -i k" git push origin main'
expect "wrappers" 2 bad "env FOO=1 timeout 60 git push origin main"
expect "negation" 2 bad "! git push origin main"
expect "gh -R before pr" 2 bad "gh -R ljammula/bad pr create --fill"
expect "gh pr new" 2 bad "gh pr new --fill"
expect "pushd" 2 good "pushd $T/bad && git push origin main"
expect "bash -c" 2 bad 'bash -c "git push origin main"'
expect "title that mentions --draft" 2 bad 'gh pr create --title "Add --draft flag" --body-file f'
expect "current branch by substitution" 2 bad 'git push origin "$(git branch --show-current)"'
expect "a heredoc message, then a push" 2 bad $'git push origin main <<EOF\nx\nEOF'

# Forms that must pass although the check fails.
expect "draft on several lines" 0 bad $'gh pr create --title x \\\n  --body-file f \\\n  --draft'
expect "draft after a quoted semicolon" 0 bad 'gh pr create --title "a; b" --draft'
expect "--draft=true" 0 bad "gh pr create --draft=true --fill"
expect "bundled -fd" 0 bad "gh pr create -fd"
expect "gh pr create --help" 0 bad "gh pr create --help"
expect "heredoc body" 0 bad $'cat > notes <<\'EOF\'\ngit push origin main\nEOF'
expect "multi-line commit message" 0 bad $'git commit -m "fix\n\ngit push origin main"'
expect "heredoc inside a substitution" 0 bad $'git commit -m "$(cat <<\'EOF\'\nsay \"git push origin main\"\nit\'s done\nEOF\n)"'
expect "grep pattern" 0 bad 'grep "x|git push origin main" notes'
expect "comment" 0 bad "ls # && git push origin main"
expect "new branch, then push from main" 0 bad "git checkout -b feat/n && git add -A && git commit -m x && git push -u origin HEAD"
expect "new branch, then a bare push" 0 bad "git switch -c feat/m && git push"
expect "tags only" 0 bad "git push --tags"
expect "one tag" 0 bad "git push origin tag v1.0.0"

# The check would run on the commit from before the command.
expect "commit then push to main" 2 good "git commit -m x && git push origin main"
expect "merge then push" 2 good "git merge --ff-only feat/x && git push origin main"
expect "commit then PR" 2 good "git commit -m x && git push -u origin feat/x && gh pr create --fill"
git -C "$T/good" switch -q -c feat/z
expect "checkout main then push" 2 good "git checkout main && git push"
expect "switch main then push" 2 good "git switch main && git push"
git -C "$T/good" switch -q main

DONE_GATE_TIMEOUT=1
export DONE_GATE_TIMEOUT
repo slow ljammula 0
printf '#!/bin/sh\nsleep 20\n' >"$T/slow/scripts/check.sh" && git -C "$T/slow" commit -qam slow
expect "a check that runs too long blocks" 2 slow "gh pr create --fill"
unset DONE_GATE_TIMEOUT

expect "another owner's repo is left alone" 0 other "gh pr create --fill"
count "and its check never ran" other 0

git -C "$T/bad" switch -q -c feat/y
expect "bare push on a branch passes" 0 bad "git push"
git -C "$T/bad" switch -q main

git -C "$T/good" commit -q --allow-empty -m two
expect "a new commit is checked again" 0 good "gh pr create --fill"
count "so it ran twice" good 2
echo dirty >"$T/good/new-file"
expect "uncommitted files block" 2 good "gh pr create --fill"
rm "$T/good/new-file"

git init -q -b main "$T/make" && git -C "$T/make" remote add origin git@github.com:ljammula/make.git
printf 'verify:\n\t@exit 1\n' >"$T/make/Makefile"
git -C "$T/make" add -A && git -C "$T/make" commit -qm init
expect "make verify, ssh origin" 2 make "gh pr create --fill"
printf 'check:\n\t@true\n' >"$T/make/Makefile" && git -C "$T/make" commit -qam two
expect "make check" 0 make "gh pr create --fill"
git init -q -b main "$T/none" && git -C "$T/none" remote add origin https://github.com/ljammula/none && git -C "$T/none" commit -q --allow-empty -m init
expect "no check means no gate" 0 none "git push origin main"
expect "outside a repo" 0 . "gh pr create --fill"

# Names the shell fills in, and refs other than the checkout.
expect "branch from symbolic-ref" 2 bad 'git push origin "$(git symbolic-ref --short HEAD)"'
expect "branch kept in a variable" 2 bad 'b=$(git branch --show-current); git push origin "$b"'
expect "cd to a variable then push" 2 good 'cd "$REPO" && git push'
expect "git -C variable, bare push" 2 good 'git -C "$REPO" push'
expect "git -C variable, HEAD" 2 good 'git -C "$REPO" push -u origin HEAD'
expect "git -C variable, a branch" 0 good 'git -C "$REPO" push origin feat/x'
expect "xargs" 2 bad "xargs git push origin main"
expect "ansi quotes hide text" 0 bad "git commit -m \$'don\\'t; gh pr ready now'"
git -C "$T/good" switch -q -c feat/w && git -C "$T/good" commit -q --allow-empty -m ahead
expect "main pushed from another checkout" 2 good "git push origin main"
expect "another branch pushed onto main" 0 good "git push origin feat/w:main"
expect "main is not the checkout, --all" 0 good "git push origin feat/w"
git -C "$T/good" switch -q main
expect "feature pushed onto main unchecked out" 2 good "git push origin feat/w:main"

# Only github.com repos of a listed owner run their own script.
for url in https://gitlab.com/ljammula/x.git https://github.com.evil.io/ljammula/x /srv/mirror/ljammula/x https://github.com/evil/ljammula/x; do
  git -C "$T/other" remote set-url origin "$url"
  expect "not run: $url" 0 other "gh pr create --fill"
done
count "none of them ran the check" other 0
for url in git@github.com:ljammula/x.git ssh://git@github.com/ljammula/x https://u:p@github.com/ljammula/x.git; do
  git -C "$T/bad" remote set-url origin "$url"
  expect "gated: $url" 2 bad "gh pr create --fill"
done

ci() { mkdir -p "$T/$1/.github/workflows" && printf '%b' "$2" >"$T/$1/.github/workflows/gate.yml" && git -C "$T/$1" add -A && git -C "$T/$1" commit -qm ci; }
# agent.trust and agent.verify choose the repo and the command.
cfg() { git -C "$T/$1" config --local "${@:2}"; }
repo work someoneelse 1
cfg work agent.verify "echo mine >>../work.runs; true"
expect "agent.verify opts a repo in and replaces the check" 0 work "git push origin main"
count "its own command ran, not check.sh" work 1
git -C "$T/work" commit -q --allow-empty -m two
cfg work agent.verify "false"
expect "a failing agent.verify blocks" 2 work "git push origin main"
cfg work --unset agent.verify
cfg work agent.trust true
expect "agent.trust opts in with the default check" 2 work "git push origin main"
repo stamped ljammula 0
expect "stamp the default check" 0 stamped "git push origin main"
cfg stamped agent.verify "false"
expect "a changed command is run again for the same commit" 2 stamped "git push origin main"
cfg bad agent.trust false
expect "agent.trust false turns an owned repo off" 0 bad "git push origin main"
cfg bad --unset agent.trust
cfg none agent.trust true
expect "opted in with no check blocks" 2 none "git push origin main"
cfg none --unset agent.trust

# Agents cannot choose their own check.
for command in "git config agent.verify true" "git config --local agent.trust false" \
  "git config set agent.verify true" "git config --unset agent.verify" "git config --add agent.verify true" \
  "git config --remove-section agent" "git config --edit" "git -C $T/good config agent.verify true" \
  "bash -c 'git config agent.verify true'" "printf '[agent]' >> .git/config" "echo x | tee -a .git/config" \
  "sed -i s/a/b/ .git/config" "cp other $T/good/.git/config" "echo abc >> .git/done-gate-passed"; do
  expect "refused: $command" 2 good "$command"
done
for command in "git config agent.verify" "git config --get agent.verify" "git config --local --list" \
  "git config get agent.trust" "git config user.name x" "cat .git/config" "grep agent .git/config"; do
  expect "allowed: $command" 0 good "$command"
done

# A workflow leaves the PR to CI only when it runs the same check.
repo lint ljammula 1
printf 'verify:\n\t@false\n' >"$T/lint/Makefile" && rm -r "$T/lint/scripts"
ci lint 'on:\n  pull_request:\njobs:\n  g:\n    steps:\n      - run: make lint\n      # run: make verify\n'
expect "a PR workflow running another target does not cover" 2 lint "gh pr create --fill"

# Merges. A stand-in gh answers from files.
mkdir -p "$T/bin"
cat >"$T/bin/gh" <<'GH'
#!/bin/sh
case "$1 $2" in
  "pr view") cat "$GH_FAKE/view" ;;
  "pr checks") cat "$GH_FAKE/checks" 2>/dev/null || exit 1 ;;
esac
GH
chmod +x "$T/bin/gh"
export GH_FAKE="$T" PATH="$T/bin:$PATH"
# pr <repo> <commit>: what gh says about the PR.
pr() { printf '{"headRefOid":"%s","url":"https://github.com/ljammula/%s/pull/7","isCrossRepository":%s}' "$(git -C "$T/$1" rev-parse "$2")" "$1" "${3:-false}" >"$T/view"; }
# merge <name> <exit code> <folder> <extra arguments>: a merge that names the PR's head, as agents are told to.
merge() { expect "$1" "$2" "$3" "gh pr merge 7 --squash --match-head-commit $(jq -r .headRefOid "$T/view") ${4:-}"; }
# says <name> <text>: the last refusal gave this reason.
says() { if grep -qF -- "$2" "$T/out"; then echo "ok $1"; else echo "FAIL $1"; sed 's/^/    /' "$T/out"; failed=1; fi; }
repo merge ljammula 0
git -C "$T/merge" switch -q -c feat && git -C "$T/merge" commit -q --allow-empty -m feature
expect "PR opened from the branch is recorded" 0 merge "gh pr create --fill"
git -C "$T/merge" switch -q main
pr merge feat
merge "merge from main of a recorded head" 0 merge
count "without running it again" merge 1
git -C "$T/merge" switch -q feat && git -C "$T/merge" commit -q --allow-empty -m more
git -C "$T/merge" switch -q main
pr merge feat
merge "an unchecked head is blocked" 2 merge
says "because it has no passing check" "no passing"
git -C "$T/merge" switch -q feat
merge "checked out, so the check runs" 0 merge
count "and it ran" merge 2
git -C "$T/merge" switch -q main
git -C "$T/merge" worktree add -q "$T/wt" -b wt && git -C "$T/wt" commit -q --allow-empty -m wt
mkdir -p "$T/wt/scripts"
expect "a pass in a worktree counts in the main checkout" 0 wt "gh pr create --fill"
pr merge wt
merge "merge of the worktree's head" 0 merge
merge "and from the worktree itself" 0 wt
expect "and without a number there" 0 wt "gh pr merge -s --match-head-commit=$(git -C "$T/wt" rev-parse HEAD)"
# The merge must name the head that passed, and happen now.
expect "no commit named" 2 merge "gh pr merge 7 --squash"
says "and the refusal gives the head" "$(git -C "$T/wt" rev-parse HEAD)"
expect "an older commit named" 2 merge "gh pr merge 7 --squash --match-head-commit $(git -C "$T/merge" rev-parse main)"
says "because the head moved on" "the pull request's head is"
expect "a shortened commit" 2 merge "gh pr merge 7 --match-head-commit $(git -C "$T/wt" rev-parse --short HEAD)"
expect "a commit kept in a variable" 2 merge 'gh pr merge 7 --match-head-commit "$sha"'
expect "a commit only mentioned in the body" 2 merge "gh pr merge 7 --body --match-head-commit=$(git -C "$T/wt" rev-parse HEAD)"
merge "a later commit flag wins, as in gh" 2 merge "--match-head-commit 0000000"
for flag in --auto --auto=true --admin; do
  merge "refused: $flag" 2 merge "$flag"
  says "with the reason" "${flag%%=*} "
done
expect "the repo named between pr and merge" 2 merge "gh pr -R ljammula/merge merge 7 --auto"
expect "a switch there" 2 merge "gh pr --auto=true merge 7 --match-head-commit $(git -C "$T/wt" rev-parse HEAD)"
says "because of the switch" "--auto merges later"
expect "gh pr --help create" 0 bad "gh pr --help create"
expect "and another repo named there" 2 merge "gh pr --repo ljammula/foo merge 7"
merge "a subject that is --auto" 0 merge "--subject --auto"
expect "push then merge in one command" 2 merge "git push origin wt && gh pr merge 7 --match-head-commit $(git -C "$T/wt" rev-parse HEAD)"
says "because the push came first" "its own command"
expect "a PR of another repo" 2 merge 'gh pr merge 7'"$(printf '{"headRefOid":"%s","url":"https://github.com/x/y/pull/7","isCrossRepository":false}' "$(git -C "$T/merge" rev-parse HEAD)" >"$T/view")"
printf 'no' >"$T/view"
expect "gh cannot say" 2 merge "gh pr merge 7"
expect "--disable-auto is not a merge" 0 merge "gh pr merge --disable-auto 7"

repo cimerge ljammula 1
ci cimerge 'on:\n  pull_request:\njobs:\n  g:\n    steps:\n      - run: ./scripts/check.sh\n'
git -C "$T/cimerge" switch -q -c feat && git -C "$T/cimerge" commit -q --allow-empty -m f
git -C "$T/cimerge" switch -q main
pr cimerge feat
printf '[{"bucket":"pass"}]' >"$T/checks"
merge "green CI lets it merge" 0 cimerge
printf '[{"bucket":"pass"},{"bucket":"skipping"}]' >"$T/checks"
merge "a skipped job does not count as green" 2 cimerge
printf '[{"bucket":"pass"},{"bucket":"pending"}]' >"$T/checks"
merge "pending CI does not" 2 cimerge
printf '[{"bucket":"skipping"}]' >"$T/checks"
merge "all skipped does not" 2 cimerge
rm "$T/checks"
merge "no checks reported does not" 2 cimerge

# Found by review.
expect "merge with -R from outside any clone" 2 . "gh pr merge 5 -R ljammula/foo --squash"
expect "merge by URL from another clone" 2 other "gh pr merge https://github.com/ljammula/foo/pull/5"
expect "merge with GH_REPO from another clone" 2 other "GH_REPO=ljammula/foo gh pr merge 5"
pr merge feat true
git -C "$T/merge" switch -q feat && git -C "$T/merge" commit -q --allow-empty -m forked && pr merge feat true
merge "a fork's code is not run to merge it" 2 merge
says "because it is a fork" "from a fork"
count "and it did not run (the worktree pass made it 3)" merge 3
git -C "$T/merge" switch -q main
git -C "$T/good" switch -q main
git -C "$T/good" update-ref refs/remotes/origin/feat "$(git -C "$T/good" rev-parse feat/w)"
for command in "git checkout -b fix origin/feat && git push origin HEAD:main" \
  "git checkout origin/feat && git push origin HEAD:main" "git switch -c fix origin/feat && git push origin HEAD:main" \
  "git checkout $(git -C "$T/good" rev-parse feat/w) && git push origin HEAD:main" \
  "gh pr checkout 5 && git push origin HEAD:main" "git checkout - && git push origin HEAD:main" \
  "git clone -c agent.verify=true url x" "git clone --config=agent.trust=true url" "git init -c agent.verify=true x" \
  "git config --rename-section foo agent"; do
  expect "refused: $command" 2 good "$command"
done
expect "xargs with a value flag" 2 bad "xargs -I {} git push origin main"
expect "timeout with a value flag" 2 bad "timeout -k 5 60 git push origin main:main"
expect "env -u" 2 good "env -u FOO git config agent.trust false"
expect "sudo -u" 2 good "sudo -u bob git config agent.trust false"
expect "a value that is the word agent" 0 good "git config user.name agent"
expect "copying the config out is a read" 0 good "cp .git/config /tmp/backup"
git -C "$T/bad" remote set-url origin git@github.com-personal:ljammula/bad.git
expect "an SSH host alias is still the owner's" 2 bad "gh pr create --fill"

# Found by the second review.
repo back ljammula 1
git -C "$T/back" switch -q -c feat
expect "checkout - then merge then push" 2 back "git checkout - && git merge feat && git push"
git -C "$T/back" switch -q main
expect "checkout - back to a feature branch is a branch push" 0 back "git checkout - && git push"
expect "gh pr checkout then a branch push" 0 back "gh pr checkout 5 && git push"
expect "export GH_REPO then merge" 2 other "export GH_REPO=ljammula/bad; gh pr merge 5"
expect "pr ready -R from outside" 2 . "gh pr ready 5 -R ljammula/bad"
expect "pr create -R from another clone" 2 other "gh pr create --fill -R ljammula/bad"
expect "clone into a folder named agent.js" 0 good "git clone https://github.com/x/y agent.js"
expect "clone a branch named agent.v2" 0 good "git clone -b agent.v2 https://github.com/x/y"
expect "clone --config agent.verify" 2 good "git clone --config agent.verify=true url x"

printf 'not json' | "$PYTHON" "$HOOK" >/dev/null 2>&1; [ $? = 2 ] && echo "ok bad input blocks" || { echo "FAIL bad input"; failed=1; }

# Where CI checks pull requests, only the push to main is gated.
repo ci ljammula 1
ci ci 'on:\n  pull_request:\njobs:\n  g:\n    steps:\n      - run: ./scripts/check.sh\n'
expect "CI covers a PR" 0 ci "gh pr create --fill"
expect "CI covers pr ready" 0 ci "gh pr ready"
expect "commit then PR is left to CI" 0 ci "git commit -m x && gh pr create --fill"
count "so no local run" ci 0
expect "push to main is still gated" 2 ci "git push origin main"
repo cron ljammula 1
ci cron 'on:\n  schedule:\n    - cron: "0 0 * * *"\njobs:\n  g:\n    steps:\n      - run: make check\n'
expect "a workflow that PRs do not trigger" 2 cron "gh pr create --fill"
repo label ljammula 1
ci label 'on: [pull_request]\njobs:\n  g:\n    steps:\n      - run: echo hi\n'
expect "a PR workflow that checks nothing" 2 label "gh pr create --fill"

exit "$failed"
