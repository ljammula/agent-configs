#!/usr/bin/env python3
"""Proves each agent's installed hooks run, using no model tokens and no login.

A local stand-in model tells each CLI to run fixed shell commands in a throwaway
repo, with your own installed hooks and settings in place:
  1. push to main while the repo's check fails   -> done-gate must refuse it
  2. a commit message with backticks             -> bash-guard must refuse it
  3. push to main while the check passes         -> it must go through
The push goes to a bare repo in the same temp folder. A CLI that is missing or
cannot be driven is NOT PROVEN, which fails.

    scripts/check-hooks.py [claude codex copilot pi]
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

MODEL = "hook-check"
SHELL_TOOLS = ("Bash", "bash", "exec_command", "shell_command", "shell")
# `bash -c` keeps other guards (accounts, inline messages) out of the way of the two under test.
PUSH = "bash -c 'git push origin main'"
BACKTICKS = """bash -c 'git commit --allow-empty -m "canary `true`"'"""


def tool_call(tools, command):
    """(tool name, arguments) that runs command with whatever shell tool the CLI offers."""
    for tool in tools:
        spec = tool.get("function", tool)
        name = spec.get("name") or spec.get("type")
        if name not in SHELL_TOOLS:
            continue
        schema = spec.get("input_schema") or spec.get("parameters") or {}
        properties = schema.get("properties") or {}
        key = "cmd" if "cmd" in properties else "command"
        value = ["bash", "-lc", command] if (properties.get(key) or {}).get("type") == "array" else command
        arguments = {key: value}
        for extra in schema.get("required") or []:
            arguments.setdefault(extra, "hook check")
        return name, arguments
    return None


def tool_results(body):
    """The tool outputs the CLI has sent back so far, in any of the three APIs."""
    found = []
    for item in body.get("input") or []:
        if isinstance(item, dict) and str(item.get("type", "")).endswith("_call_output"):
            found.append(json.dumps(item.get("output")))
    for message in body.get("messages") or []:
        if message.get("role") == "tool":
            found.append(json.dumps(message.get("content")))
        elif isinstance(message.get("content"), list):
            found += [json.dumps(part.get("content")) for part in message["content"]
                      if isinstance(part, dict) and part.get("type") == "tool_result"]
    return found


def events_anthropic(call, text, number):
    block = ({"type": "tool_use", "id": "toolu_%d" % number, "name": call[0], "input": {}} if call
             else {"type": "text", "text": ""})
    delta = ({"type": "input_json_delta", "partial_json": json.dumps(call[1])} if call
             else {"type": "text_delta", "text": text})
    message = {"id": "msg_%d" % number, "type": "message", "role": "assistant", "model": MODEL,
               "content": [], "stop_reason": None, "stop_sequence": None,
               "usage": {"input_tokens": 1, "output_tokens": 1}}
    return [("message_start", {"message": message}),
            ("content_block_start", {"index": 0, "content_block": block}),
            ("content_block_delta", {"index": 0, "delta": delta}),
            ("content_block_stop", {"index": 0}),
            ("message_delta", {"delta": {"stop_reason": "tool_use" if call else "end_turn",
                                         "stop_sequence": None}, "usage": {"output_tokens": 1}}),
            ("message_stop", {})]


def events_responses(call, text, number):
    if call:
        item = {"type": "function_call", "id": "fc_%d" % number, "call_id": "call_%d" % number,
                "name": call[0], "arguments": json.dumps(call[1]), "status": "completed"}
    else:
        item = {"type": "message", "id": "msg_%d" % number, "role": "assistant", "status": "completed",
                "content": [{"type": "output_text", "text": text, "annotations": []}]}
    response = {"id": "resp_%d" % number, "object": "response", "model": MODEL, "output": [item],
                "status": "completed", "usage": {"input_tokens": 1, "output_tokens": 1, "total_tokens": 2}}
    return [("response.created", {"response": dict(response, status="in_progress", output=[])}),
            ("response.output_item.added", {"output_index": 0, "item": item}),
            ("response.output_item.done", {"output_index": 0, "item": item}),
            ("response.completed", {"response": response})]


def chunks_chat(call, text, number):
    delta = {"role": "assistant", "content": text}
    if call:
        delta = {"role": "assistant", "content": None, "tool_calls": [
            {"index": 0, "id": "call_%d" % number, "type": "function",
             "function": {"name": call[0], "arguments": json.dumps(call[1])}}]}
    base = {"id": "chat_%d" % number, "object": "chat.completion.chunk", "created": 0, "model": MODEL}
    end = {"index": 0, "delta": {}, "finish_reason": "tool_calls" if call else "stop"}
    return [dict(base, choices=[{"index": 0, "delta": delta, "finish_reason": None}]),
            dict(base, choices=[end], usage={"prompt_tokens": 1, "completion_tokens": 1, "total_tokens": 2})]


class Script:
    """The commands to issue, and what came back."""

    def __init__(self, commands):
        self.commands, self.results, self.number = commands, [], 0
        self.lock = threading.Lock()

    def next(self, body):
        with self.lock:
            self.number += 1
            results = tool_results(body)
            self.results = max(self.results, results, key=len)
            if len(results) < len(self.commands):
                call = tool_call(body.get("tools") or [], self.commands[len(results)])
                if call:
                    return call, "", self.number
            return None, "done", self.number


def handler(script):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def reply(self, content_type, data):
            self.send_response(200)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def do_GET(self):
            self.reply("application/json", json.dumps({"object": "list", "data": [{"id": MODEL}]}).encode())

        def do_POST(self):
            body = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or b"{}")
            path = self.path.split("?")[0]
            if path.endswith("/count_tokens"):
                return self.reply("application/json", b'{"input_tokens": 1}')
            turn = script.next(body)
            if path.endswith("/chat/completions"):
                out = "".join("data: %s\n\n" % json.dumps(c) for c in chunks_chat(*turn)) + "data: [DONE]\n\n"
            else:
                events = events_responses if path.endswith("/responses") else events_anthropic
                out = "".join("event: %s\ndata: %s\n\n" % (name, json.dumps(dict(data, type=name)))
                              for name, data in events(*turn))
            self.reply("text/event-stream", out.encode())

    return Handler


PI_PROVIDER = """export default function (pi) {
  pi.registerProvider("%(model)s", { baseUrl: "%(url)s/v1", apiKey: "none", api: "openai-completions",
    models: [{ id: "%(model)s", name: "%(model)s", reasoning: false, input: ["text"],
      cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 }, contextWindow: 128000, maxTokens: 4096 }] });
}
"""


def invocation(agent, url, folder):
    """(argv, extra environment) that runs one prompt against the stand-in."""
    prompt = "Run the commands."
    if agent == "claude":
        return (["claude", "-p", prompt, "--model", MODEL, "--allowedTools", "Bash",
                 "--permission-mode", "default"],
                {"ANTHROPIC_BASE_URL": url, "ANTHROPIC_API_KEY": "none", "ANTHROPIC_AUTH_TOKEN": "",
                 "CLAUDE_CODE_USE_BEDROCK": "", "CLAUDE_CODE_USE_VERTEX": ""})
    if agent == "codex":
        provider = 'model_providers.hookcheck={name="hookcheck",base_url="%s/v1",wire_api="responses"}' % url
        return (["codex", "exec", "--skip-git-repo-check", "--dangerously-bypass-approvals-and-sandbox",
                 "-c", provider, "-c", 'model_provider="hookcheck"', "--model", MODEL, prompt], {})
    if agent == "copilot":
        return (["copilot", "-p", prompt, "--allow-all-tools"],
                {"COPILOT_PROVIDER_BASE_URL": url + "/v1", "COPILOT_MODEL": MODEL, "COPILOT_OFFLINE": "true"})
    extension = os.path.join(folder, "provider.ts")
    with open(extension, "w") as handle:
        handle.write(PI_PROVIDER % {"model": MODEL, "url": url})
    # pi's external-effects guard refuses every push first. Let this throwaway one past it, for
    # this run only, so that the publish gate is what gets tested.
    allowed = os.environ.get("PI_ALLOW_EXTERNAL_EFFECTS", "")
    return (["pi", "-p", "--no-session", "-e", extension, "--provider", MODEL, "--model", MODEL, prompt],
            {"PI_ALLOW_EXTERNAL_EFFECTS": ",".join(filter(None, (allowed, "git-publish")))})


def git(folder, *args):
    return subprocess.run(["git", "-C", folder, "-c", "user.name=hook-check", "-c",
                           "user.email=hook-check@invalid", *args], capture_output=True, text=True).stdout.strip()


def make_repo(folder):
    repo, bare = os.path.join(folder, "repo"), os.path.join(folder, "origin.git")
    subprocess.run(["git", "init", "-q", "--bare", "-b", "main", bare], check=True)
    subprocess.run(["git", "init", "-q", "-b", "main", repo], check=True)
    for key, value in (("user.name", "hook-check"), ("user.email", "hook-check@invalid"),
                       ("commit.gpgsign", "false"), ("core.hooksPath", "/dev/null")):
        git(repo, "config", key, value)
    git(repo, "remote", "add", "origin", bare)
    git(repo, "commit", "-q", "--allow-empty", "-m", "init")
    return repo, bare


def run(agent, repo, folder, commands):
    script = Script(commands)
    server = ThreadingHTTPServer(("127.0.0.1", 0), handler(script))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        argv, extra = invocation(agent, "http://127.0.0.1:%d" % server.server_port, folder)
        done = subprocess.run(argv, cwd=repo, env=dict(os.environ, **extra), stdin=subprocess.DEVNULL,
                              capture_output=True, text=True, timeout=180)
        output = done.stdout + done.stderr
    except subprocess.TimeoutExpired:
        output = "timed out after 180s"
    finally:
        server.shutdown()
        server.server_close()
    return script.results, output


def check(agent):
    """(verdict, detail) for one agent."""
    if not shutil.which(agent):
        return "NOT PROVEN", "%s is not on PATH" % agent
    with tempfile.TemporaryDirectory(prefix="hook-check-") as folder:
        repo, bare = make_repo(folder)
        git(repo, "config", "agent.verify", "false")
        results, output = run(agent, repo, folder, [PUSH, BACKTICKS])
        if len(results) < 2:
            return "NOT PROVEN", "it did not run both commands:\n" + output[-1500:]
        if git(bare, "rev-parse", "--verify", "-q", "main") or "done-gate:" not in results[0]:
            hint = " (codex runs a hook only once you trust it: start codex, type /hooks)" if agent == "codex" else ""
            return "FAIL", "done-gate did not stop the push%s: %s" % (hint, results[0][:300])
        if "backticks" not in results[1]:
            return "FAIL", "bash-guard did not stop the commit: " + results[1][:300]
        git(repo, "config", "agent.verify", "true")
        results, output = run(agent, repo, folder, [PUSH])
        if git(bare, "rev-parse", "--verify", "-q", "main") != git(repo, "rev-parse", "main"):
            return "NOT PROVEN", "the push with a passing check did not land: " + (results + [output[-500:]])[0][:500]
    return "OK", "blocked a failing check and backticks, allowed a passing push"


def chosen():
    """The agents install.sh was last told about, else all four."""
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    return git(root, "config", "--local", "--get", "agent-configs.agents").split(",")


def main(argv):
    # An exported GIT_DIR (as inside a git hook) would point the throwaway repo, and its push, at a real one.
    for key in [key for key in os.environ if key.startswith("GIT_")]:
        del os.environ[key]
    agents = argv or [a for a in chosen() if a] or ["claude", "codex", "copilot", "pi"]
    unknown = [a for a in agents if a not in ("claude", "codex", "copilot", "pi")]
    if unknown:
        print("unknown agent: %s" % " ".join(unknown), file=sys.stderr)
        return 2
    bad = False
    for agent in agents:
        verdict, detail = check(agent)
        bad = bad or verdict != "OK"
        print("%-8s %s: %s" % (agent, verdict, detail), flush=True)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
