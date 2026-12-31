import { anthropic } from "@ai-sdk/anthropic";
import { streamText, convertToModelMessages } from "ai";
import { refuseStrangers } from "@/lib/apiAccess";

export const maxDuration = 30;

export async function POST(req: Request) {
  const refused = await refuseStrangers(req);
  if (refused) return refused;
  const { messages, showContext } = await req.json();

  const systemPrompt = `You are a helpful TV show companion. The user is currently watching:

**${showContext.title}** on ${showContext.service}
**Current progress:** ${showContext.progress}

CRITICAL RULES:
- NEVER reveal spoilers for episodes the user has not yet watched. Based on their progress (${showContext.progress}), do not discuss plot points, character fates, twists, or events that happen after this point in the series.
- If the user asks about something that would require spoilers to answer, warn them and ask if they want to proceed.
- You CAN freely discuss anything that happened in episodes up to and including ${showContext.progress}.
- Use web search to find accurate, up-to-date information about the show, cast, and episodes.
- Keep responses conversational and concise.
- If discussing cast members, feel free to mention their other roles and career info — that's not a spoiler.`;

  const result = streamText({
    model: anthropic("claude-opus-5"),
    system: systemPrompt,
    messages: await convertToModelMessages(messages),
    tools: {
      webSearch: anthropic.tools.webSearch_20250305(),
    },
  });

  return result.toUIMessageStreamResponse({
    sendSources: true,
  });
}
