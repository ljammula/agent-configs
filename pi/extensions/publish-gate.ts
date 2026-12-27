/**
 * Runs the shared shell hooks (bash-guard.sh, done-gate.py) before pi's bash
 * tool, with the same input Claude Code, Codex and Copilot give them. Blocks on
 * any non-zero exit, so a missing or broken hook does not pass silently.
 */
import { spawn } from "node:child_process";
import { homedir } from "node:os";
import { join } from "node:path";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

function hooks(): [string, string][] {
	const dir = join(homedir(), ".pi/agent/hooks");
	return [
		["bash", join(dir, "bash-guard.sh")],
		["/usr/bin/python3", join(dir, "done-gate.py")],
	];
}

/** The reason to block, or undefined when the hook passes. */
function run(program: string, script: string, input: string, signal?: AbortSignal): Promise<string | undefined> {
	return new Promise((done) => {
		let stderr = "";
		const child = spawn(program, [script], { signal, stdio: ["pipe", "ignore", "pipe"] });
		child.stderr.on("data", (chunk) => {
			stderr += chunk;
		});
		child.stdin.on("error", () => {});
		child.on("error", (error) => done(`${script} did not run: ${error.message}`));
		child.on("close", (code) => done(code === 0 ? undefined : stderr.trim() || `${script} failed (${code})`));
		child.stdin.end(input);
	});
}

export default function publishGate(pi: ExtensionAPI) {
	pi.on("tool_call", async (event, ctx) => {
		if (event.toolName !== "bash") return;
		const input = JSON.stringify({
			tool_name: "Bash",
			tool_input: { command: (event.input as { command?: string }).command ?? "" },
			cwd: ctx.cwd,
		});
		for (const [program, script] of hooks()) {
			const reason = await run(program, script, input, ctx.signal);
			if (reason) return { block: true, reason };
		}
	});
}
