/**
 * pi extension: deliver agent love letters at session start.
 *
 * On session_start, runs `love-letters deliver` for the session's cwd.
 * Any pending letters are injected as a custom message queued for the
 * next turn (maildir semantics in the CLI guarantee once-only delivery,
 * so firing on startup/reload/resume/fork is safe).
 *
 * Install: love-letters install pi   (symlinks this directory into
 * ~/.pi/agent/extensions/agent-love-letters, then /reload in pi)
 */

import { execFile } from "node:child_process";
import { realpathSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

// Resolve the CLI relative to this file's real location (the extension dir
// is a symlink into the repo), with an env override as the escape hatch.
const BIN =
	process.env.LOVE_LETTERS_BIN ??
	join(dirname(realpathSync(fileURLToPath(import.meta.url))), "..", "..", "bin", "love-letters");

export default function (pi: any) {
	pi.on("session_start", () => {
		// Run through the current node binary: BIN is a node script and pi
		// always runs under node, so this works even off PATH and on Windows.
		execFile(process.execPath, [BIN, "deliver"], { cwd: process.cwd() }, (err: unknown, stdout: string) => {
			if (err || !stdout.trim()) return;
			pi.sendMessage(
				{ customType: "agent-love-letter", content: stdout.trim(), display: true },
				{ deliverAs: "nextTurn", triggerTurn: false },
			);
		});
	});
}
