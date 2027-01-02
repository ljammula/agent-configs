#!/usr/bin/env python3
"""Shell-command hook: a repository's own check must pass before an agent publishes.

Runs as a PreToolUse hook in Claude Code, Codex and Copilot CLI, and from
pi/extensions/publish-gate.ts in pi. Gated: `gh pr create` without --draft,
`gh pr ready`, `gh pr merge`, and `git push` to main or master. Draft PRs and
branch pushes pass, so work in progress can be pushed. Exit 2 blocks the call.

Which repos: `git config agent.trust true|false` in the clone decides; unset, a
repo whose origin is on github.com under an owner in DONE_GATE_OWNERS is gated.
The gate runs the repo's script without a permission prompt, so trust a repo
only if you would run its check yourself. A fork still runs what its upstream
put in the script.

Which check: `git config agent.verify "<command>"` (this alone also opts the
repo in), else the first of scripts/check.sh, `make verify`, `make check`. A
repo you opted in that has no check is blocked. A pass is remembered per commit
and command in the git dir.

Where a workflow runs that same check on every pull request, opening a PR is
left to CI. A merge needs a recorded pass for the PR's head commit, or green
pull request checks there, or that commit checked out here. It must also pass
that commit as --match-head-commit, so GitHub refuses it if the PR moves on, and
--auto and --admin are refused.

It also refuses commands that change the agent.* git settings, so the agent
cannot pick its own check. It reads the command text, so it catches habits, not
a determined workaround: aliases, scripts that push, `gh api`, edits of
.git/config by a file tool, and a check script rewritten to pass are not seen.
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
# gh calls made before the check; both together stay inside the hook's timeout.
GH_TIMEOUT = 25
STAMP = "done-gate-passed"
DEFAULT_BRANCHES = ("main", "master")
ON_PULL_REQUEST = re.compile(r"^\s*(?:- )?pull_request\b|^on:.*\bpull_request\b", re.M)
HEAD_MOVERS = ("am", "cherry-pick", "commit", "merge", "pull", "rebase", "reset", "revert")
KEYWORDS = ("!", "{", "}", "if", "then", "elif", "else", "while", "until", "do", "time")
WRAPPERS = ("command", "env", "exec", "nice", "nohup", "rtk", "sudo", "timeout", "xargs")
# Forms of `git config` that only read.
CONFIG_READS = ("--get", "--get-all", "--get-regexp", "--get-urlmatch", "--list", "-l", "get", "list")
CONFIG_WRITES = ("--add", "--replace-all", "--unset", "--unset-all", "--remove-section",
                 "--rename-section", "set", "unset", "remove-section", "rename-section")
CONFIG_VALUE_FLAGS = ("-f", "--file", "--blob", "--type", "--default", "--comment", "--value")
# gh pr merge flags that take a value.
MERGE_VALUE_FLAGS = ("-A", "--author-email", "-b", "--body", "-F", "--body-file", "-t", "--subject",
                     "--match-head-commit", "-R", "--repo")
PROTECTED = re.compile(r"(?:^|/)\.git/(?:config|config\.worktree|%s)$" % STAMP)
# The commands this gate reads. An SSH alias such as github.com-personal counts as github.com.
FOLLOWED = ("git", "gh", "bash", "sh", "zsh", "eval")
GITHUB_ORIGIN = re.compile(r"^(?:https://(?:[^@/]+@)?github\.com/|(?:ssh://)?git@github\.com(?:-[\w-]+)?[:/])"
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


HANDS_OFF = ("this would change the gate's own settings. Agents may not write .git/config or the "
             "agent.* git settings; ask the user to run it.")


def config_values(args):
    """The key=value settings given to git clone or init with -c or --config."""
    found = []
    for i, arg in enumerate(args):
        if arg in ("-c", "--config") and i + 1 < len(args):
            found.append(args[i + 1])
        elif arg.startswith("--config="):
            found.append(arg[len("--config="):])
        elif arg.startswith("-c"):
            found.append(arg[2:])
    return found


def writes_agent_config(args):
    """Whether `git config <args>` changes an agent.* setting or opens an editor."""
    if "--edit" in args or "-e" in args or args[:1] == ["edit"]:
        return True
    positional, i, writes = [], 0, False
    while i < len(args):
        arg = args[i]
        if arg in CONFIG_READS:
            return False
        writes = writes or arg in CONFIG_WRITES
        if not arg.startswith("-") and arg not in CONFIG_WRITES:
            positional.append(arg)
        i += 2 if arg in CONFIG_VALUE_FLAGS else 1
    renames = any("rename-section" in arg for arg in args)
    keys = positional if renames else positional[:1]
    if not any(re.match(r"agent(\.|$)", key, re.I) for key in keys):
        return False
    return writes or len(positional) > 1


class Scanner:
    """Splits shell text into simple commands (lists of words). Quoted text stays
    one word, heredoc bodies are skipped, and what $(...) runs is listed."""

    def __init__(self, text):
        self.s = text.replace("\\\n", "")
        self.i = 0
        self.commands = []
        self.targets = []  # words that are redirection targets

    def scan(self, closer=""):
        words, word, heredocs, skip = [], None, [], False

        def end_word():
            nonlocal word, skip
            if word is not None and not skip:
                words.append(word)
            elif word is not None:
                self.targets.append(word)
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
    if any(PROTECTED.search(target) for target in scanner.targets):
        raise Block(HANDS_OFF)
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
    # A wrapper flag can take a value (xargs -I {}, sudo -u name): look past it.
    if wrapped and i < len(words) and os.path.basename(words[i]) not in FOLLOWED:
        for later in range(i + 1, len(words)):
            if os.path.basename(words[later]) in FOLLOWED:
                return words[later:]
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
        self.publishes = []  # (folder, moved, ref pushed to main or None for a PR, repo named)
        self.merges = []  # (folder, moved or pushed first, PR selector, -R repo, arguments)
        self.pushed = False
        self.left = None  # the branch the command last switched away from
        self.gh_repo = os.environ.get("GH_REPO", "")

    def run(self, commands):
        for raw in commands:
            if raw == ENTER:
                self.stack.append((self.folder, self.branch))
            elif raw == LEAVE:
                if self.stack:
                    self.folder, self.branch = self.stack.pop()
            else:
                env_repo = next((word[8:] for word in raw if word.startswith("GH_REPO=")), "")
                if raw[:1] == ["export"] and env_repo:
                    self.gh_repo = env_repo
                self.one(unwrap(raw), env_repo)

    def one(self, words, env_repo=""):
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
            self.gh(args, env_repo)
        elif name in ("tee", "cp", "mv", "install", "ln", "rm") or (
                name == "sed" and any(a.startswith(("-i", "--in-place")) for a in args)):
            # Copying from the file is a read; copying or linking onto it is not.
            written = args[-1:] if name in ("cp", "install", "ln") else args
            if any(PROTECTED.search(a) for a in written):
                raise Block(HANDS_OFF)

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
        cloned = verb in ("clone", "init") and any(v.lower().startswith("agent.") for v in config_values(rest))
        if cloned or (verb == "config" and writes_agent_config(rest)):
            raise Block(HANDS_OFF)
        if verb == "push":
            self.pushed = True
            source = self.pushed_to_default(folder, rest)
            if source is not None:
                self.publishes.append((folder, self.moved, source, ""))
        elif verb in ("checkout", "switch"):
            self.switch(folder, verb, rest)
        elif verb in HEAD_MOVERS:
            self.moved = True

    def switch(self, folder, verb, args):
        new_flags = ("-b", "-B") if verb == "checkout" else ("-c", "-C", "--create", "--force-create")
        names = [a for a in args if not a.startswith("-")]
        before = self.moved
        for i, arg in enumerate(args[:-1]):
            if arg in new_flags:
                self.go(folder, args[i + 1])
                # A start point, as in `-b fix origin/feat`, moves HEAD too.
                self.moved = len(names) > 1 or before
                return
        if "-" in args:
            back = self.left or (git(folder, "rev-parse", "--abbrev-ref", "@{-1}") if folder else "")
            self.go(folder, back or DEFAULT_BRANCHES[0])
            return
        if "--" in args or len(names) != 1 or not folder:
            return
        name = names[0]
        is_branch = git(folder, "rev-parse", "--verify", "-q", "refs/heads/" + name) or git(
            folder, "rev-parse", "--verify", "-q", "refs/remotes/origin/" + name)
        if (verb == "switch" or is_branch) and name != self.current_branch(folder):
            self.go(folder, name)
        elif not is_branch and name != "HEAD" and git(folder, "rev-parse", "--verify", "-q", name + "^{commit}"):
            self.go(folder, "")  # a commit, tag or remote branch: detached

    def go(self, folder, branch):
        """The command leaves the current branch for `branch` ("" when detached)."""
        self.left, self.branch, self.moved = self.current_branch(folder), branch, True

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

    def gh(self, args, env_repo=""):
        i = 0
        while i < len(args) and args[i].startswith("-"):
            i += 2 if args[i] in ("-R", "--repo", "--hostname") else 1
        repo = flag_value(args[:i], ("-R", "--repo")) or env_repo or self.gh_repo
        if args[i:i + 1] != ["pr"]:
            return
        pr, i = i, i + 1
        while i < len(args) and args[i].startswith("-"):  # gh pr -R owner/name merge
            i += 2 if args[i] in ("-R", "--repo") else 1
        if i >= len(args):
            return
        verb, rest = args[i], args[i + 1:] + args[pr + 1:i]  # the verb's own flags come first, so they win
        if "--help" in rest or "-h" in rest:
            return
        if verb in ("checkout", "co"):
            self.go(self.folder, "")  # the PR's branch, which is not known here
        if verb == "merge" and "--disable-auto" not in rest:
            self.merges.append((self.folder, self.moved or self.pushed, first_positional(rest),
                                flag_value(rest, ("-R", "--repo")) or repo, rest))
        creates = verb in ("create", "new") and not is_draft(rest)
        if creates or (verb == "ready" and "--undo" not in rest):
            named = flag_value(rest, ("-R", "--repo")) or repo
            selector = first_positional(rest) if verb == "ready" else ""
            self.publishes.append((self.folder, self.moved, None, named_repo(selector, named)))


def flag_value(args, names):
    for i, arg in enumerate(args):
        name, equals, value = arg.partition("=")
        if name in names:
            return value if equals else (args[i + 1] if i + 1 < len(args) else "")
        if len(arg) > 2 and arg[:2] in names and not arg.startswith("--"):
            return arg[2:]
    return ""


def first_positional(args):
    i = 0
    while i < len(args):
        if not args[i].startswith("-"):
            return args[i]
        i += 2 if args[i] in MERGE_VALUE_FLAGS else 1
    return ""


def merge_flag(args, name):
    """A gh pr merge flag's value, "" for a switch, None when absent. The last one wins, as in gh."""
    value, i = None, 0
    while i < len(args):
        flag, equals, given = args[i].partition("=")
        step = 2 if args[i] in MERGE_VALUE_FLAGS else 1
        if flag == name:
            value = given if equals else " ".join(args[i + 1:i + step])
        i += step
    return value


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


def config(root, *args):
    return git(root, "config", "--local", *args)


def default_check(root):
    if os.path.isfile(os.path.join(root, "scripts/check.sh")):
        return ["bash", "scripts/check.sh"], "scripts/check.sh"
    try:
        with open(os.path.join(root, "Makefile"), errors="replace") as handle:
            makefile = handle.read()
    except OSError:
        return None
    for target in ("verify", "check"):
        if re.search(r"^%s:" % target, makefile, re.M):
            return ["make", target], "make " + target
    return None


def owned(root):
    match = GITHUB_ORIGIN.match(git(root, "remote", "get-url", "origin"))
    return bool(match) and match.group(1) in OWNERS


def check_for(root):
    """(command, how it reads) for a gated repo, else None."""
    trust = config(root, "--type=bool", "--get", "agent.trust")
    if trust == "false":
        return None
    verify = config(root, "--get", "agent.verify")
    opted_in = trust == "true" or bool(verify)
    if not opted_in and not owned(root):
        return None
    check = (["bash", "-c", verify], verify) if verify else default_check(root)
    if not check:
        if opted_in:
            raise Block("this repo is opted in but has no check. Add a `make verify` target, or ask "
                        "the user to run: git config agent.verify \"<command>\"")
        print("done-gate: no check in this repo, so nothing was run.", file=sys.stderr)
    return check


def checked_by_ci(root, shown):
    """Whether a pull request workflow runs the same check this gate would."""
    runs_it = re.compile(r"(?<![\w-])%s(?![\w:-])" % re.escape(shown))
    for path in glob.glob(os.path.join(glob.escape(root), ".github/workflows/*.y*ml")):
        with open(path, errors="replace") as handle:
            text = "".join(line for line in handle if not line.lstrip().startswith("#"))
        if ON_PULL_REQUEST.search(text) and runs_it.search(text):
            return True
    return False


def dirty_files(root):
    return "\n".join(git(root, "status", "--porcelain").splitlines()[:5])


def run_check(root, command, shown):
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
                % (shown, why, log.name, tail))


def toplevel(folder):
    if not folder or not os.path.isdir(folder):
        raise Block("cannot tell which folder this publishes from. cd to a literal path.")
    return git(folder, "rev-parse", "--show-toplevel")


def stamp_file(root):
    common = git(root, "rev-parse", "--git-common-dir")  # shared by every worktree
    return os.path.join(root, common, STAMP)


def passed(root, commit, shown):
    try:
        with open(stamp_file(root)) as handle:
            return "%s %s" % (commit, shown) in handle.read().splitlines()
    except OSError:
        return False


def check_checkout(root, command, shown):
    """Runs the check on the commit checked out here, unless it already passed."""
    head = git(root, "rev-parse", "HEAD")
    if dirty_files(root):
        raise Block("commit or remove these first, so the check runs on what you publish:\n" + dirty_files(root))
    if passed(root, head, shown):
        return
    run_check(root, command, shown)
    if dirty_files(root):
        raise Block("the check passed but changed files. Commit them and retry:\n" + dirty_files(root))
    with open(stamp_file(root), "a") as handle:
        handle.write("%s %s\n" % (head, shown))


def gate(folder, moved, source, slug):
    root = toplevel(folder)
    if slug and not (root and of_this_repo(root, slug)):
        raise elsewhere("opens", slug)
    check = check_for(root) if root else None
    if not check or (source is None and checked_by_ci(root, check[1])):
        return
    if moved:
        raise Block("this command changes what is checked out or committed and then publishes, "
                    "so the check would run on the old commit. Run the publish as its own command.")
    head = git(root, "rev-parse", "HEAD")
    if source and git(root, "rev-parse", "--verify", "-q", source + "^{commit}") != head:
        raise Block("this pushes %s, but the check runs on the commit checked out here. "
                    "Check out what you push." % source)
    check_checkout(root, *check)


def gh(root, *args):
    try:
        return subprocess.run(["gh", *args], cwd=root, capture_output=True, text=True, timeout=GH_TIMEOUT)
    except (OSError, subprocess.TimeoutExpired) as error:
        raise Block("cannot ask gh about this pull request (%s)." % error)


def ci_green(root, pull):
    """Every check of the PR is done and none failed, with at least one that passed."""
    done = gh(root, "pr", "checks", pull, "--json", "bucket")
    try:
        buckets = {entry["bucket"] for entry in json.loads(done.stdout)}
    except (ValueError, KeyError, TypeError):
        return False
    # A skipped job may be the one that runs the check, so only all-pass counts.
    return buckets == {"pass"}


def of_this_repo(root, slug):
    """Whether any remote of the clone is owner/name."""
    pattern = re.compile(r"[:/]%s(?:\.git)?/*$" % re.escape(slug), re.I)
    remotes = config(root, "--get-regexp", r"^remote\..*\.url$").splitlines()
    return any(pattern.search(line) for line in remotes)


def elsewhere(does, slug):
    return Block("this %s a pull request of %s from outside its clone. Run it from that repo's clone." % (does, slug))


def named_repo(selector, repo):
    """owner/name the command itself points at, or "" for the current folder's."""
    match = re.match(r"https://[^/]+/([^/]+/[^/]+)/pull/\d+", selector)
    return match.group(1) if match else "/".join(repo.rstrip("/").split("/")[-2:])


def pull_request(root, selector, repo):
    """(head commit, URL, from a fork) of the PR a merge names, checked to be this repo's."""
    args = ["pr", "view", *([selector] if selector else []), "--json", "headRefOid,url,isCrossRepository"]
    done = gh(root, *args, *(["-R", repo] if repo else []))
    try:
        answer = json.loads(done.stdout)
        head, url, fork = answer["headRefOid"], answer["url"], bool(answer["isCrossRepository"])
        slug = re.match(r"https://[^/]+/([^/]+/[^/]+)/pull/\d+", url).group(1)
    except (ValueError, KeyError, TypeError, AttributeError):
        raise Block("cannot read the pull request to merge: %s" % (done.stderr.strip() or done.stdout.strip()))
    if not of_this_repo(root, slug):
        raise elsewhere("merges", slug)
    return head, url, fork


def refuse_unpinned(args):
    if merge_flag(args, "--auto") is not None:
        raise Block("--auto merges later, with whatever has been pushed by then. Wait for the checks, then merge "
                    "with --match-head-commit.")
    if merge_flag(args, "--admin") is not None:
        raise Block("--admin skips the rules set on GitHub. Give the user the full command to run, "
                    "with --match-head-commit.")


def require_pinned(args, head):
    """The merge must name the PR's current head, so a later push cannot slip in."""
    pinned = merge_flag(args, "--match-head-commit")
    if pinned is None:
        raise Block("add --match-head-commit with the full SHA you reviewed and checked. "
                    "The pull request's head is %s. If that is not the commit you reviewed, review it first." % head)
    if pinned != head:
        raise Block("--match-head-commit is %s but the pull request's head is %s. Write the full SHA out, and "
                    "review and check any commit you have not seen." % (pinned or "empty", head))


def gate_merge(folder, moved, selector, repo, args):
    root = toplevel(folder)
    slug = named_repo(selector, repo)
    if slug and not (root and of_this_repo(root, slug)):
        raise elsewhere("merges", slug)  # this folder's trust and check say nothing about that repo
    check = check_for(root) if root else None
    if not check:
        return
    refuse_unpinned(args)
    if moved:
        raise Block("run the merge as its own command, after the commit or push.")
    command, shown = check
    head, url, fork = pull_request(root, selector, repo)
    require_pinned(args, head)
    if passed(root, head, shown) or (checked_by_ci(root, shown) and ci_green(root, url)):
        return
    if fork:
        raise Block("this pull request is from a fork, so its code is not run here without you. "
                    "Ask the user to review and merge it.")
    if head != git(root, "rev-parse", "HEAD"):
        raise Block("no passing `%s` for the pull request's head %s. Check that commit out (a worktree "
                    "is fine) and run the merge from there." % (shown, head[:12]))
    check_checkout(root, command, shown)


def deny(reason):
    """Exit 2 blocks in every agent. Claude and Codex show stderr; Copilot shows the JSON."""
    print(reason, file=sys.stderr)
    print(json.dumps({"permissionDecision": "deny", "permissionDecisionReason": reason}))
    return 2


def main():
    try:
        payload = json.load(sys.stdin)
        command = str((payload.get("tool_input") or {}).get("command") or "")
        if not re.search(r"\bpush\b|\bpr\b|\bconfig\b|agent|\.git/|%s" % STAMP, command, re.I):
            return 0
        walk = Walk(payload.get("cwd") or os.getcwd())
        walk.run(commands_of(command))
        for publish in walk.publishes:
            gate(*publish)
        for merge in walk.merges:
            gate_merge(*merge)
    except Block as reason:
        return deny("done-gate: %s" % reason)
    except Exception as error:  # a broken gate must not let a publish through unnoticed
        return deny("done-gate: could not check this command (%r). Run the publish as a plain command." % error)
    return 0


if __name__ == "__main__":
    sys.exit(main())
