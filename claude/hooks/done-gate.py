#!/usr/bin/env python3
"""PreToolUse hook (Bash): a repository's own check must pass before Claude publishes.

Gated: `gh pr create` without --draft, `gh pr ready`, and `git push` to main or
master. Draft PRs and branch pushes pass, so work in progress can be pushed.
The check is the first of scripts/check.sh, `make verify`, `make check`; a repo
with none is not gated. A pass is remembered per commit in the git dir. Exit 2
blocks the call.

Where a workflow already runs checks on every pull request, PRs are left to CI
and only a push to main or master is gated: those checks can take longer than a
hook may wait.

It runs a repository's script without a permission prompt, so it does that only
for repos whose origin is on github.com under an owner in DONE_GATE_OWNERS. A
fork kept under such an owner still runs whatever its upstream put in the script.

It reads the command text, so it catches habits, not a determined workaround:
aliases, scripts that push, `gh api`, and `gh pr merge` are not seen.
"""
import glob
import json
import os
import re
import signal
import subprocess
import sys
import tempfile

OWNERS = os.environ.get("DONE_GATE_OWNERS", "ljammula").split()
# Below the hook's timeout in settings.json: a hook that times out does not block.
CHECK_TIMEOUT = int(os.environ.get("DONE_GATE_TIMEOUT", "840"))
DEFAULT_BRANCHES = ("main", "master")
ON_PULL_REQUEST = re.compile(r"^\s*(?:- )?pull_request\b|^on:.*\bpull_request\b", re.M)
RUNS_CHECKS = re.compile(r"scripts/check\.sh|\bmake [a-z][\w-]*|\btests/[\w./-]+\.(?:sh|py)\b")
HEAD_MOVERS = ("am", "cherry-pick", "commit", "merge", "pull", "rebase", "reset", "revert")
KEYWORDS = ("!", "{", "}", "if", "then", "elif", "else", "while", "until", "do", "time")
WRAPPERS = ("command", "env", "exec", "nice", "nohup", "rtk", "sudo", "timeout", "xargs")
GITHUB_ORIGIN = re.compile(r"^(?:https://(?:[^@/]+@)?github\.com/|(?:ssh://)?git@github\.com[:/])"
                           r"([^/:]+)/[^/]+?(?:\.git)?/*$")
CURRENT_BRANCH = ("$(git branch --show-current)", "$(git rev-parse --abbrev-ref HEAD)")
# gh pr create flags that take a value, so the value is never read as a flag.
GH_VALUE_FLAGS = ("-a", "-B", "-b", "-F", "-H", "-l", "-m", "-p", "-r", "-T", "-t",
                  "--assignee", "--base", "--body", "--body-file", "--head", "--label",
                  "--milestone", "--project", "--recover", "--reviewer", "--template", "--title")
PUSH_VALUE_FLAGS = ("-o", "--push-option", "--repo", "--receive-pack", "--exec")
ENTER, LEAVE = ["("], [")"]  # subshell markers in the command list


class Block(Exception):
    pass


class Scanner:
    """Splits shell text into simple commands (lists of words). Quoted text stays
    one word, heredoc bodies are skipped, and what $(...) runs is listed."""

    def __init__(self, text):
        self.s = text.replace("\\\n", "")
        self.i = 0
        self.commands = []

    def scan(self, closer=""):
        words, word, heredocs, skip = [], None, [], False

        def end_word():
            nonlocal word, skip
            if word is not None and not skip:
                words.append(word)
            if word is not None:
                skip = False
            word = None

        def end_command():
            nonlocal words
            end_word()
            if words:
                self.commands.append(words)
            words = []

        while self.i < len(self.s):
            c = self.s[self.i]
            if c == closer:
                self.i += 1
                break
            if c in " \t":
                end_word()
                self.i += 1
            elif c == "\n":
                end_command()
                self.i += 1
                self.skip_heredocs(heredocs)
            elif c == "#" and word is None:
                self.i = self.find("\n")
            elif self.s.startswith("<<", self.i) and not self.s.startswith("<<<", self.i):
                end_word()
                heredocs.append(self.heredoc_word())
            elif c in "<>" or self.s.startswith("&>", self.i):
                if word is not None and word.isdigit():
                    word = None
                end_word()
                self.i = self.past(self.i, "<>&|")
                skip = True  # the next word is the redirection's target
            elif c in ";&|":
                end_command()
                self.i = self.past(self.i, ";&|")
            elif c == "(":
                end_command()
                self.i += 1
                self.subshell(")")
            elif c == ")":
                end_command()
                self.i += 1
            else:
                word = (word or "") + self.piece()
        end_command()

    def find(self, what):
        at = self.s.find(what, self.i)
        return len(self.s) if at < 0 else at

    def past(self, i, chars):
        while i < len(self.s) and self.s[i] in chars:
            i += 1
        return i

    def subshell(self, closer):
        self.commands.append(ENTER)
        self.scan(closer)
        self.commands.append(LEAVE)

    def heredoc_word(self):
        match = re.compile(r"<<-?[ \t]*(\\?[\"']?)([A-Za-z0-9_.-]+)[\"']?").match(self.s, self.i)
        if not match:
            self.i += 2
            return ""
        self.i = match.end()
        return match.group(2)

    def skip_heredocs(self, heredocs):
        while heredocs:
            end = heredocs.pop(0)
            while end and self.i < len(self.s):
                stop = self.find("\n")
                line, self.i = self.s[self.i:stop], stop + 1
                if line.lstrip("\t") == end:
                    break

    def piece(self):
        """The next part of a word: a quoted string, a substitution or one character."""
        c = self.s[self.i]
        if self.s.startswith("$'", self.i):
            return self.ansi_quoted()
        if c == "'":
            self.i += 1
            stop = self.find("'")
            text, self.i = self.s[self.i:stop], stop + 1
            return text
        if c == '"':
            return self.double_quoted()
        if c == "\\":
            self.i += 2
            return self.s[self.i - 1:self.i]
        return self.substitution() or self.char()

    def ansi_quoted(self):
        self.i += 2
        text = ""
        while self.i < len(self.s) and self.s[self.i] != "'":
            if self.s[self.i] == "\\":
                self.i += 1
            text += self.s[self.i:self.i + 1]
            self.i += 1
        self.i += 1
        return text

    def char(self):
        self.i += 1
        return self.s[self.i - 1]

    def substitution(self):
        """$(...) or `...` at the cursor: its commands are listed, its text returned."""
        if self.s.startswith("$((", self.i):
            start, self.i = self.i, self.find("))") + 2
            return self.s[start:self.i]
        opener = "$(" if self.s.startswith("$(", self.i) else "`" if self.s[self.i] == "`" else ""
        if not opener:
            return ""
        start = self.i
        self.i += len(opener)
        self.subshell(")" if opener == "$(" else "`")
        return self.s[start:self.i]

    def double_quoted(self):
        self.i += 1
        text = ""
        while self.i < len(self.s) and self.s[self.i] != '"':
            if self.s[self.i] == "\\" and self.s[self.i + 1:self.i + 2] in ('"', "\\", "$", "`"):
                self.i += 1
                text += self.char()
            else:
                text += self.substitution() or self.char()
        self.i += 1
        return text


def commands_of(text):
    scanner = Scanner(text)
    scanner.scan()
    return scanner.commands


def unwrap(words):
    """Drops keywords, VAR=x prefixes and wrappers such as env or timeout 60."""
    i = 0
    wrapped = False
    while i < len(words):
        word = words[i]
        if word in KEYWORDS or re.match(r"[A-Za-z_][A-Za-z0-9_]*\+?=", word):
            i += 1
        elif os.path.basename(word) in WRAPPERS:
            wrapped, i = True, i + 1
        elif wrapped and (word.startswith("-") or word == "proxy" or re.match(r"\d+[smhd]?$", word)):
            i += 1
        else:
            break
    return words[i:]


def git(folder, *args):
    done = subprocess.run(["git", "-C", folder, *args], capture_output=True, text=True)
    return done.stdout.strip() if done.returncode == 0 else ""


def join_dir(folder, target):
    """The folder a `cd target` from `folder` lands in, or None when it cannot be told."""
    home = os.environ.get("HOME", "")
    for name, value in (("$HOME", home), ("${HOME}", home), ("$PWD", folder), ("${PWD}", folder)):
        if value:
            target = target.replace(name, value)
    if target == "~" or target.startswith("~/"):
        target = home + target[1:]
    if target == "-" or "$" in target or "`" in target:
        return None
    if os.path.isabs(target):
        return target
    return os.path.join(folder, target) if folder else None


class Walk:
    """Follows the commands in order and collects the folders that publish."""

    def __init__(self, folder):
        self.folder = folder
        self.branch = None  # set once the command itself switches branch
        self.moved = False
        self.stack = []
        self.publishes = []  # (folder, moved, ref pushed to main, or None for a PR)

    def run(self, commands):
        for raw in commands:
            if raw == ENTER:
                self.stack.append((self.folder, self.branch))
            elif raw == LEAVE:
                if self.stack:
                    self.folder, self.branch = self.stack.pop()
            else:
                self.one(unwrap(raw))

    def one(self, words):
        if not words:
            return
        name, args = os.path.basename(words[0]), words[1:]
        if name in ("cd", "pushd"):
            paths = [a for a in args if a == "-" or not a.startswith("-")]
            self.folder = join_dir(self.folder, paths[0] if paths else "~")
        elif name == "popd":
            self.folder = None
        elif name in ("bash", "sh", "zsh", "eval"):
            self.nested(name, args)
        elif name == "git":
            self.git(args)
        elif name == "gh":
            self.gh(args)

    def nested(self, name, args):
        script = " ".join(args) if name == "eval" else ""
        for i, arg in enumerate(args):
            if name != "eval" and re.match(r"-[a-z]*c$", arg) and i + 1 < len(args):
                script = args[i + 1]
                break
        if script:
            self.run([ENTER, *commands_of(script), LEAVE])

    def current_branch(self, folder):
        """The branch checked out, "" when detached, None when it cannot be told."""
        if self.branch is not None:
            return self.branch
        return git(folder, "branch", "--show-current") if folder else None

    def git(self, args):
        folder, i = self.folder, 0
        while i < len(args) and args[i].startswith("-"):
            if args[i] == "-C" and i + 1 < len(args):
                folder = join_dir(folder, args[i + 1])
            i += 2 if args[i] in ("-C", "-c", "--git-dir", "--work-tree", "--namespace") else 1
        if i >= len(args):
            return
        verb, rest = args[i], args[i + 1:]
        if verb == "push":
            source = self.pushed_to_default(folder, rest)
            if source is not None:
                self.publishes.append((folder, self.moved, source))
        elif verb in ("checkout", "switch"):
            self.switch(folder, verb, rest)
        elif verb in HEAD_MOVERS:
            self.moved = True

    def switch(self, folder, verb, args):
        new_flags = ("-b", "-B") if verb == "checkout" else ("-c", "-C", "--create", "--force-create")
        names = [a for a in args if not a.startswith("-")]
        for i, arg in enumerate(args[:-1]):
            if arg in new_flags:
                self.branch = args[i + 1]
                return
        if "--" in args or len(names) != 1 or not folder:
            return
        name = names[0]
        is_branch = git(folder, "rev-parse", "--verify", "-q", "refs/heads/" + name) or git(
            folder, "rev-parse", "--verify", "-q", "refs/remotes/origin/" + name)
        if (verb == "switch" or is_branch) and name != self.current_branch(folder):
            self.branch, self.moved = name, True

    def pushed_to_default(self, folder, args):
        """The local ref this push puts on main or master ("" for the checkout), else None."""
        positional, i, tags = [], 0, False
        while i < len(args):
            arg = args[i]
            if arg in ("--dry-run", "-n", "--delete", "-d"):
                return None
            if arg in ("--all", "--mirror", "--branches"):
                return ""
            tags = tags or arg == "--tags"
            if not arg.startswith("-"):
                positional.append(arg)
            i += 2 if arg in PUSH_VALUE_FLAGS else 1
        refs = positional[1:]  # the first is the remote
        if not refs:
            branch = self.current_branch(folder)
            return "" if not tags and (branch is None or branch in DEFAULT_BRANCHES) else None
        for n in range(len(refs)):
            source = self.source_to_default(folder, refs, n)
            if source is not None:
                return source
        return None

    def source_to_default(self, folder, refs, n):
        """What refspec refs[n] pushes to main or master, else None."""
        if refs[n] == "tag" or (n and refs[n - 1] == "tag"):
            return None
        source, colon, target = refs[n].lstrip("+").partition(":")
        if colon and not source:
            return None  # a deletion
        target = target if colon else source
        # A name the shell fills in may be the current branch, so treat it as that.
        if target in ("HEAD", "@") or "$" in target or "`" in target:
            target = self.current_branch(folder)
            if target is None:
                return ""
        if target != "refs/heads/*" and re.sub(r"^refs/heads/", "", target) not in DEFAULT_BRANCHES:
            return None
        return "" if source in ("HEAD", "@") or "$" in source or "`" in source or "*" in source else source

    def gh(self, args):
        i = 0
        while i < len(args) and args[i].startswith("-"):
            i += 2 if args[i] in ("-R", "--repo", "--hostname") else 1
        if args[i:i + 1] != ["pr"] or i + 1 >= len(args):
            return
        verb, rest = args[i + 1], args[i + 2:]
        if "--help" in rest or "-h" in rest:
            return
        creates = verb in ("create", "new") and not is_draft(rest)
        if creates or (verb == "ready" and "--undo" not in rest):
            self.publishes.append((self.folder, self.moved, None))


def is_draft(args):
    i = 0
    while i < len(args):
        arg = args[i]
        if arg in ("--draft", "--draft=true"):
            return True
        if re.match(r"-[A-Za-z]{2,}$", arg):  # bundled short flags, such as -fd
            for letter in arg[1:]:
                if letter == "d":
                    return True
                if "-" + letter in GH_VALUE_FLAGS:
                    break
        elif arg == "-d":
            return True
        i += 2 if arg in GH_VALUE_FLAGS else 1
    return False


def check_command(root):
    if os.path.isfile(os.path.join(root, "scripts/check.sh")):
        return ["bash", "scripts/check.sh"]
    try:
        with open(os.path.join(root, "Makefile"), errors="replace") as handle:
            makefile = handle.read()
    except OSError:
        return None
    for target in ("verify", "check"):
        if re.search(r"^%s:" % target, makefile, re.M):
            return ["make", target]
    return None


def checked_by_ci(root):
    for path in glob.glob(os.path.join(glob.escape(root), ".github/workflows/*.y*ml")):
        with open(path, errors="replace") as handle:
            text = handle.read()
        if ON_PULL_REQUEST.search(text) and RUNS_CHECKS.search(text):
            return True
    return False


def owned(root):
    match = GITHUB_ORIGIN.match(git(root, "remote", "get-url", "origin"))
    return bool(match) and match.group(1) in OWNERS


def dirty_files(root):
    return "\n".join(git(root, "status", "--porcelain").splitlines()[:5])


def run_check(root, command):
    """Runs the check; blocks when it fails or takes too long."""
    log = tempfile.NamedTemporaryFile(prefix="done-gate-", suffix=".log", delete=False)
    with log:
        proc = subprocess.Popen(command, cwd=root, stdin=subprocess.DEVNULL, stdout=log,
                                stderr=subprocess.STDOUT, start_new_session=True)
        try:
            code = proc.wait(timeout=CHECK_TIMEOUT)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, signal.SIGKILL)
            proc.wait()
            code = None
    if code == 0:
        os.unlink(log.name)
        return
    with open(log.name, errors="replace") as handle:
        tail = "".join(handle.readlines()[-30:])
    why = "failed" if code is not None else "was stopped after %ss" % CHECK_TIMEOUT
    raise Block("`%s` %s. Fix it, commit, and retry, or ask the user to publish. Full log: %s\n%s"
                % (" ".join(command), why, log.name, tail))


def gate(folder, moved, source):
    if not folder or not os.path.isdir(folder):
        raise Block("cannot tell which folder this publishes from. cd to a literal path.")
    root = git(folder, "rev-parse", "--show-toplevel")
    command = check_command(root) if root and owned(root) else None
    if not command or (source is None and checked_by_ci(root)):
        return
    if moved:
        raise Block("this command changes what is checked out or committed and then publishes, "
                    "so the check would run on the old commit. Run the publish as its own command.")
    head = git(root, "rev-parse", "HEAD")
    if source and git(root, "rev-parse", "--verify", "-q", source + "^{commit}") != head:
        raise Block("this pushes %s, but the check runs on the commit checked out here. "
                    "Check out what you push." % source)
    stamp = os.path.join(git(root, "rev-parse", "--absolute-git-dir"), "done-gate")
    if dirty_files(root):
        raise Block("commit or remove these first, so the check runs on what you publish:\n" + dirty_files(root))
    if os.path.isfile(stamp):
        with open(stamp) as handle:
            if handle.read().strip() == head:
                return
    run_check(root, command)
    if dirty_files(root):
        raise Block("the check passed but changed files. Commit them and retry:\n" + dirty_files(root))
    with open(stamp, "w") as handle:
        handle.write(head + "\n")


def main():
    command = None
    try:
        payload = json.load(sys.stdin)
        command = str((payload.get("tool_input") or {}).get("command") or "")
        if not re.search(r"\bpush\b|\bpr\b", command):
            return 0
        walk = Walk(payload.get("cwd") or os.getcwd())
        walk.run(commands_of(command))
        for folder, moved, source in walk.publishes:
            gate(folder, moved, source)
    except Block as reason:
        print("done-gate: %s" % reason, file=sys.stderr)
        return 2
    except Exception as error:  # a broken gate must not let a publish through unnoticed
        print("done-gate: could not check this command (%r). Run the publish as a plain command." % error,
              file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
