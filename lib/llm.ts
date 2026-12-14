import { createClaudeMessage, extractClaudeText } from "@/lib/claude";
import { recordLinkedInTokenUsage } from "@/lib/linkedin-token-usage";

export async function llmComplete(
  prompt: string,
  opts?: { model?: string; temperature?: number; maxTokens?: number; taskType?: string },
) {
  const model = opts?.model || process.env.ANTHROPIC_MODEL || "claude-sonnet-4-6";
  const startedAt = Date.now();
  const response = await createClaudeMessage({
    model,
    system: "You are a helpful assistant. Return only the requested content.",
    prompt,
    maxTokens: opts?.maxTokens || Number(process.env.ANTHROPIC_MAX_TOKENS || 16000),
  });

  if (response.usage) {
    await recordLinkedInTokenUsage({
      taskType: opts?.taskType || "linkedin_custom_generation",
      model,
      deploymentName: model,
      azureRequestId: response.id ?? null,
      inputTokens: response.usage.input_tokens,
      outputTokens: response.usage.output_tokens,
      completionTokens: response.usage.input_tokens + response.usage.output_tokens,
      responseTimeMs: Date.now() - startedAt,
    });
  }

  return extractClaudeText(response);
}
