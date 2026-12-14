export type ClaudeUsage = {
  input_tokens: number;
  output_tokens: number;
};

export type ClaudeResponse = {
  content?: Array<{ type?: string; text?: string }>;
  usage?: ClaudeUsage;
  id?: string;
};

const CLAUDE_API_URL = "https://api.anthropic.com/v1/messages";

function currentModel(configured?: string) {
  return configured === "claude-sonnet-4-5-20250929"
    ? "claude-sonnet-4-6"
    : configured || "claude-sonnet-4-6";
}

export function getClaudeConfig() {
  // The standard variable is preferred. The literal-key fallback supports the
  // current .env entry until it is renamed to ANTHROPIC_API_KEY.
  const apiKey = process.env.ANTHROPIC_API_KEY || process.env["Api key"];
  if (!apiKey) throw new Error("Missing ANTHROPIC_API_KEY");

  return {
    apiKey,
    model: currentModel(process.env.ANTHROPIC_MODEL),
    maxTokens: Number(process.env.ANTHROPIC_MAX_TOKENS || 16000),
  };
}

export async function createClaudeMessage(input: {
  system: string;
  prompt: string;
  model?: string;
  maxTokens?: number;
}): Promise<ClaudeResponse> {
  const config = getClaudeConfig();
  const response = await fetch(CLAUDE_API_URL, {
    method: "POST",
    headers: {
      "x-api-key": config.apiKey,
      "anthropic-version": "2023-06-01",
      "content-type": "application/json",
    },
    body: JSON.stringify({
      model: input.model || config.model,
      max_tokens: input.maxTokens || config.maxTokens,
      system: input.system,
      messages: [{ role: "user", content: input.prompt }],
    }),
  });

  const data = (await response.json()) as ClaudeResponse & { error?: { message?: string } };
  if (!response.ok) {
    throw new Error(data.error?.message || `Claude API request failed (${response.status})`);
  }
  return data;
}

export function extractClaudeText(response: ClaudeResponse): string {
  return (response.content || [])
    .filter((block) => block.type === "text" && typeof block.text === "string")
    .map((block) => block.text)
    .join("")
    .trim();
}
