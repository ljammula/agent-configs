import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtemp, mkdir, symlink } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import test from "node:test";
import publishGate from "../extensions/publish-gate.ts";

const repo = resolve(import.meta.dirname, "../..");

type Handler = (event: unknown, ctx: unknown) => Promise<{ block: boolean; reason: string } | undefined>;

async function gate(home: string) {
	let handler: Handler | undefined;
	publishGate({ on: (_name: string, fn: Handler) => (handler = fn) } as never);
	process.env.HOME = home;
	return (command: string, cwd: string) => handler?.({ toolName: "bash", input: { command } }, { cwd });
}

test("blocks what the shared hooks refuse, passes the rest, and blocks when they are missing", async () => {
	const root = await mkdtemp(join(tmpdir(), "pi-gate-"));
	const home = process.env.HOME;
	try {
		const work = join(root, "work");
		execFileSync("git", ["init", "-q", "-b", "main", work]);
		execFileSync("git", ["-C", work, "-c", "user.name=t", "-c", "user.email=t@t.invalid", "commit", "-q", "--allow-empty", "-m", "init"]);
		execFileSync("git", ["-C", work, "config", "agent.verify", "false"]);
		await mkdir(join(root, "home/.pi/agent/hooks"), { recursive: true });
		for (const name of ["bash-guard.sh", "done-gate.py"]) {
			await symlink(join(repo, "claude/hooks", name), join(root, "home/.pi/agent/hooks", name));
		}
		const call = await gate(join(root, "home"));
		assert.match((await call("git push origin main", work))?.reason ?? "", /done-gate: `false` failed/);
		assert.match((await call('git commit -m "a `b`"', work))?.reason ?? "", /backticks/);
		assert.equal(await call("ls", work), undefined);
		const bare = await gate(join(root, "empty"));
		assert.equal((await bare("ls", work))?.block, true);
	} finally {
		process.env.HOME = home;
	}
});
