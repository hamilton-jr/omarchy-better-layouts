// Better Layouts: reports Pi's state for its window's AI agent badge.
// install-agent-hooks.py links this file into ~/.pi/agent/extensions/.
import { spawn } from "node:child_process";

const reporter = `${process.env.HOME}/.config/omarchy/plugins/hamilton-jr.better-layouts/hooks/agent-status.py`;
function report(state: string) {
  const child = spawn(reporter, ["Pi", state, String(process.pid)], { stdio: "ignore", detached: true });
  child.unref();
}

export default function (pi: any) {
  pi.on("agent_start", () => report("working"));
  pi.on("agent_settled", () => report("done"));
  pi.on("session_shutdown", () => report("end"));
}
