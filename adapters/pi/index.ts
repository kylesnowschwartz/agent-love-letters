/**
 * pi extension: deliver agent love letters.
 *
 * Runs `love-letters deliver` before each agent turn and injects any pending
 * letters into that turn as a custom message. Delivering at before_agent_start
 * rather than session_start guarantees a model actually sees what gets
 * consumed: a session that dies before its first turn (auth failure, instant
 * exit) leaves the mail pending. Checking every turn also means mail sent
 * mid-session arrives on the next prompt. Maildir semantics in the CLI make
 * repeated checks safe (each letter is delivered exactly once).
 *
 * Install: love-letters install pi   (symlinks this directory into
 * ~/.pi/agent/extensions/agent-love-letters, then /reload in pi)
 */

import { execFile } from "node:child_process";
import { realpathSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

// Resolve the CLI relative to this file's real location (the extension dir
// is a symlink into the installed package), with an env override as the
// escape hatch.
const BIN =
	process.env.LOVE_LETTERS_BIN ??
	join(dirname(realpathSync(fileURLToPath(import.meta.url))), "..", "..", "bin", "love-letters");

function deliver(): Promise<string> {
	return new Promise((resolve) => {
		// Run through the current node binary: BIN is a node script and pi
		// always runs under node, so this works even off PATH and on Windows.
		execFile(process.execPath, [BIN, "deliver"], { cwd: process.cwd() }, (err, stdout) => {
			resolve(err ? "" : String(stdout).trim());
		});
	});
}

export default function (pi: any) {
	pi.on("before_agent_start", async () => {
		const letters = await deliver();
		if (!letters) return;
		return {
			message: { customType: "agent-love-letter", content: letters, display: true },
		};
	});
}
