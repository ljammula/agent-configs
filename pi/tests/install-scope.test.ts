import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { mkdtemp, mkdir, readlink, symlink } from "node:fs/promises";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { promisify } from "node:util";
import test from "node:test";

const execFileAsync = promisify(execFile);
const repo = resolve(import.meta.dirname, "../..");

test("installer removes managed DayTrix and stack-skill globals, installs portable Pi skills", async () => {
	const home = await mkdtemp(join(tmpdir(), "pi-install-"));
	const skills = join(home, ".pi/agent/skills");
	const extensions = join(home, ".pi/agent/extensions");
	await mkdir(skills, { recursive: true });
	await mkdir(extensions, { recursive: true });
	await symlink(join(repo, "pi/skills/backend-dev"), join(skills, "backend-dev"));
	// Simulates a machine still holding the old-style global stack-skill link
	// (pre stack-skill-overlay.ts); install.sh must clean this up too.
	await symlink(join(repo, "pi/skills/go-service"), join(skills, "go-service"));
	await symlink(join(repo, "pi/extensions/continuation-nudge.ts"), join(extensions, "continuation-nudge.ts"));
	await symlink(join(repo, "pi/extensions/co-change-suggest.ts"), join(extensions, "co-change-suggest.ts"));
	await execFileAsync("bash", [join(repo, "install.sh"), "--force"], { env: { ...process.env, HOME: home } });
	await assert.rejects(readlink(join(skills, "backend-dev")));
	await assert.rejects(readlink(join(skills, "go-service")));
	await assert.rejects(readlink(join(extensions, "continuation-nudge.ts")));
	await assert.rejects(readlink(join(extensions, "co-change-suggest.ts")));
	assert.equal(await readlink(join(skills, "tdd")), join(repo, "pi/skills/tdd"));
	assert.equal(await readlink(join(skills, "done-check")), join(repo, "claude/skills/before-done"));
	await assert.rejects(readlink(join(skills, "before-done")), { code: "ENOENT" });
	assert.equal(await readlink(join(skills, "pre-pr-review")), join(repo, "claude/skills/pre-pr-review"));
	assert.equal(await readlink(join(extensions, "publish-gate.ts")), join(repo, "pi/extensions/publish-gate.ts"));
	assert.equal(await readlink(join(extensions, "quality-gate.ts")), join(repo, "pi/extensions/quality-gate.ts"));
	assert.equal(await readlink(join(extensions, "stack-skill-overlay.ts")), join(repo, "pi/extensions/stack-skill-overlay.ts"));
	// Both detectors ship on-by-default (progress-stall-guard.ts includes its
	// default-on wall-clock backstop; wall-clock-budget-nudge.ts is inert unless
	// a caller sets PI_HARNESS_TIMEOUT_MINUTES) -- neither is disabled.
	assert.equal(await readlink(join(extensions, "progress-stall-guard.ts")), join(repo, "pi/extensions/progress-stall-guard.ts"));
	assert.equal(await readlink(join(extensions, "wall-clock-budget-nudge.ts")), join(repo, "pi/extensions/wall-clock-budget-nudge.ts"));
});

test("ordinary upgrades rename before-done to done-check, move shared skills and drop retired wiring-verify links", async () => {
	const home = await mkdtemp(join(tmpdir(), "pi-install-legacy-"));
	const claudeSkills = join(home, ".claude/skills");
	const codexSkills = join(home, ".codex/skills");
	await mkdir(claudeSkills, { recursive: true });
	await mkdir(codexSkills, { recursive: true });
	await symlink(join(repo, "pi/skills/before-done"), join(claudeSkills, "before-done"));
	await symlink(join(repo, "claude/skills/wiring-verify"), join(claudeSkills, "wiring-verify"));
	await symlink(join(repo, "pi/skills/before-done"), join(codexSkills, "before-done"));
	await symlink(join(repo, "codex/skills/wiring-verify"), join(codexSkills, "wiring-verify"));
	await symlink(join(repo, "codex/skills/pre-pr-review"), join(codexSkills, "pre-pr-review"));
	await execFileAsync("bash", [join(repo, "install.sh")], { env: { ...process.env, HOME: home } });
	for (const skills of [claudeSkills, codexSkills]) {
		assert.equal(await readlink(join(skills, "done-check")), join(repo, "claude/skills/before-done"));
		await assert.rejects(readlink(join(skills, "before-done")), { code: "ENOENT" });
		await assert.rejects(readlink(join(skills, "wiring-verify")), { code: "ENOENT" });
	}
	assert.equal(await readlink(join(codexSkills, "pre-pr-review")), join(repo, "claude/skills/pre-pr-review"));
});

test("upgrading a machine with the current links removes before-done and local-summarize", async () => {
	const home = await mkdtemp(join(tmpdir(), "pi-install-current-"));
	const claudeSkills = join(home, ".claude/skills");
	const codexSkills = join(home, ".codex/skills");
	await mkdir(claudeSkills, { recursive: true });
	await mkdir(codexSkills, { recursive: true });
	await symlink(join(repo, "claude/skills/before-done"), join(claudeSkills, "before-done"));
	await symlink(join(repo, "claude/skills/before-done"), join(codexSkills, "before-done"));
	await symlink(join(repo, "codex/skills/local-summarize"), join(codexSkills, "local-summarize"));
	await execFileAsync("bash", [join(repo, "install.sh")], { env: { ...process.env, HOME: home } });
	for (const skills of [claudeSkills, codexSkills]) {
		assert.equal(await readlink(join(skills, "done-check")), join(repo, "claude/skills/before-done"));
		await assert.rejects(readlink(join(skills, "before-done")), { code: "ENOENT" });
	}
	await assert.rejects(readlink(join(codexSkills, "local-summarize")), { code: "ENOENT" });
	assert.equal(await readlink(join(home, ".claude/hooks/done-gate.py")), join(repo, "claude/hooks/done-gate.py"));
});

test("upgrading removes the links to the retired local-search and local-summarize skills", async () => {
	const home = await mkdtemp(join(tmpdir(), "pi-install-search-"));
	const links = [
		[join(home, ".claude/skills/local-search"), join(repo, "claude/skills/local-search")],
		[join(home, ".codex/skills/local-search"), join(repo, "claude/skills/local-search")],
		[join(home, ".pi/agent/skills/local-search"), join(repo, "pi/skills/local-search")],
		[join(home, ".claude/skills/local-summarize"), join(repo, "claude/skills/local-summarize")],
		[join(home, ".pi/agent/skills/local-summarize"), join(repo, "pi/skills/local-summarize")],
	];
	for (const [link, source] of links) {
		await mkdir(dirname(link), { recursive: true });
		await symlink(source, link);
	}
	await execFileAsync("bash", [join(repo, "install.sh")], { env: { ...process.env, HOME: home } });
	for (const [link] of links) {
		await assert.rejects(readlink(link), { code: "ENOENT" });
	}
});

test("copilot reads the shared instructions and skills from the paths it looks in", async () => {
	const home = await mkdtemp(join(tmpdir(), "pi-install-copilot-"));
	const skills = join(home, ".copilot/skills");
	await mkdir(skills, { recursive: true });
	await symlink(join(repo, "copilot/skills/agent-brief"), join(skills, "agent-brief"));
	await symlink(join(repo, "copilot/CLAUDE.md"), join(home, ".copilot/CLAUDE.md"));
	await symlink(join(repo, "copilot/copilot-instructions.md"), join(home, ".copilot-instructions.md"));
	// No claude on PATH: install.sh's plugin step would write into claude/settings.json.
	await execFileAsync("/bin/bash", [join(repo, "install.sh")], { env: { HOME: home, PATH: "/usr/bin:/bin" } });
	assert.equal(await readlink(join(home, ".copilot/copilot-instructions.md")), join(repo, "copilot/copilot-instructions.md"));
	assert.equal(await readlink(join(skills, "agent-brief")), join(repo, "claude/skills/agent-brief"));
	assert.equal(await readlink(join(skills, "done-check")), join(repo, "claude/skills/before-done"));
	await assert.rejects(readlink(join(home, ".copilot/CLAUDE.md")), { code: "ENOENT" });
	await assert.rejects(readlink(join(home, ".copilot-instructions.md")), { code: "ENOENT" });
});

