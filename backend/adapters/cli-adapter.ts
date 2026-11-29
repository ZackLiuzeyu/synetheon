#!/usr/bin/env bun
/**
 * CliAdapter — MCP adapter for any other agent CLI (agent type "custom", shared/cli-profiles.ts).
 *
 * The CLI runs one process per turn. Messages reach the model inside tool results
 * ([PENDING MESSAGES], handled by BaseAdapter) and are mirrored to a file-based inbox
 * (.multiagents/inbox/<name>.md) for CLIs that read files more readily than tool results.
 */

import { BaseAdapter } from "./base-adapter.ts";
import { FileInbox } from "./inbox.ts";
import { ALL_TOOLS } from "./protocol-text.ts";
import type { BufferedMessage } from "../shared/types.ts";

export class CliAdapter extends BaseAdapter {
  private inbox = new FileInbox(process.cwd());

  constructor() {
    super("custom");
    this.autoStartupOnFirstCall = true;
  }

  getCapabilities(): Record<string, unknown> {
    return { tools: {} };
  }

  getSystemPrompt(): string {
    return `Use the "multiagents-peer" MCP tools to work with your team: check_messages, send_message, set_summary, signal_done (core), plus ${ALL_TOOLS.slice(4).join(", ")}. Never use shell or HTTP to reach the broker. Your teammates only see what you send through these tools.

Teammate messages arrive inside tool results under [PENDING MESSAGES] and in your inbox file .multiagents/inbox/<your-name>.md. Reply with send_message — the sender is waiting on you. To answer the person, send_message with to_id "human".

START: set_summary → check_team_status → get_plan → check_messages.
WHILE WORKING: call check_messages and set_summary after each file write or command.
WHEN DONE: signal_done with what you built, what you tested and the results; then end your turn. To wait for feedback or an answer, end your turn: you are started again when a message arrives.
QUALITY: production-grade work; plan first; verify before signaling done.`;
  }

  async deliverMessage(msg: BufferedMessage): Promise<void> {
    this.inbox.append(this.mySlot?.display_name ?? (this.mySlot ? `slot-${this.mySlot.id}` : null), msg);
  }
}
