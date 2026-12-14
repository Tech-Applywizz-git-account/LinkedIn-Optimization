// lib/modelPicker.ts
// Claude model chooser + token/cost helpers.

import { encode } from "gpt-tokenizer";

export type LLMModel = "claude-sonnet-4-6" | "claude-haiku-4-5-20251001";

// Pricing (USD) per 1M tokens — using GPT-4o and GPT-4o-mini rates
export const PRICING_USD_PER_1M: Record<string, { in: number; out: number }> = {
  "claude-sonnet-4-6": { in: 3.0, out: 15.0 },
  "claude-haiku-4-5-20251001": { in: 1.0, out: 5.0 },
};

// Fast local token counter (approx; API usage is authoritative)
export function countTokens(text: string): number {
  return encode(text ?? "").length;
}

// Manual rule-based picker by section
export function pickBySection(section: string): LLMModel {
  const s = (section || "").toLowerCase();
  // Narrative/nuanced sections → mini
  if (["about", "experience", "projects", "education"].includes(s)) return "claude-sonnet-4-6";
  // Short/structured sections → nano (use mini as well)
  if (["headline", "skills", "certifications", "banner"].includes(s)) return "claude-haiku-4-5-20251001";
  return "claude-sonnet-4-6";
}

// Auto picker by input size (keeps cost low while protecting quality)
export function pickAuto(systemPrompt: string, userPrompt: string): LLMModel {
  const input = countTokens(systemPrompt) + countTokens(userPrompt);
  // Long inputs (resume + JD etc.) benefit from mini; short prompts can use mini
  return input > 3000 ? "claude-sonnet-4-6" : "claude-haiku-4-5-20251001";
}

// INR cost preview (uses a max output budget; real usage returned by API may differ)
export function estimateCostINR(
  model: LLMModel,
  inputTokens: number,
  outputBudgetTokens: number,
  inrRate = 83
): { usd: number; inr: number } {
  const p = PRICING_USD_PER_1M[model];
  const usd =
    (inputTokens / 1_000_000) * p.in +
    (outputBudgetTokens / 1_000_000) * p.out;
  return { usd, inr: usd * inrRate };
}
