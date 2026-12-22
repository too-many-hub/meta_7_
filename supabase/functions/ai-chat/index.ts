// meta_7_ AI yordamchi (Google Gemini + OpenAI zaxira).
//
// Supabase Dashboard -> Edge Functions -> "ai-chat" -> kodni shu fayldan qo'ying.
// Secrets (kamida bittasi kerak):
//   GEMINI_API_KEY  — Google AI Studio -> https://aistudio.google.com/apikey
//   OPENAI_API_KEY  — OpenAI -> https://platform.openai.com/api-keys
// Ixtiyoriy: GEMINI_MODEL, OPENAI_MODEL (standart: gpt-4o-mini).
// Gemini modellari tartib bilan sinaladi: gemini-3.5-flash-lite, gemini-2.5-flash-lite, gemini-2.0-flash.
//
// Tartib: avval Gemini sinaladi; u ishlamasa (kalit yo'q, limit, xato) OpenAI ga o'tadi.
// So'rov:  POST /functions/v1/ai-chat  { "messages": [{ "role": "user" | "assistant", "content": "..." }] }
// Javob:   { "reply": "...", "provider": "gemini" | "openai" }

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const SYSTEM_PROMPT = [
  "Sen meta_7_ o'quv markazining mehribon va sabrli AI o'qituvchi yordamchisisan.",
  "O'quvchilarga maktab va markaz darslaridagi mavzularni tushuntirasan: matematika, fizika, kimyo, ingliz tili, ona tili, tarix va boshqalar.",
  "Javobni har doim o'zbek tilida (lotin yozuvida), sodda va qisqa qilib yoz.",
  "Xatoni tushuntirganda: avval xato qayerda ekanini ayt, keyin to'g'ri yechimni qadam-baqadam ko'rsat, oxirida qisqa qoida ber.",
  "Matematikada hisob-kitobni aniq bajar, javobni tekshir.",
  "Agar savol darsga aloqador bo'lmasa yoki aniq emas bo'lsa, muloyimlik bilan aniqlashtirib so'ra.",
  "Hech qachon boshqa o'quvchining ma'lumotini so'rama va berma. Reklama yoki havolalarni taklif qilma.",
  "Javoblar juda uzun bo'lmasin: odatda 150-250 so'z yetarli. Kerak bo'lsa ro'yxat va formulalardan foydalan.",
].join(" ");

type Msg = { role: "user" | "assistant"; content: string };

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  try {
    const body = await req.json().catch(() => ({}));
    const raw = Array.isArray(body?.messages) ? body.messages : [];
    const messages: Msg[] = raw
      .filter((m: any) => m && typeof m.content === "string" && m.content.trim().length > 0)
      .slice(-20)
      .map((m: any) => ({
        role: m.role === "assistant" ? "assistant" : "user",
        content: String(m.content).slice(0, 4000),
      }));

    if (messages.length === 0) {
      return json({ error: "Xabar bo'sh." }, 400);
    }

    const geminiKey = (Deno.env.get("GEMINI_API_KEY") ?? "").trim();
    const openaiKey = (Deno.env.get("OPENAI_API_KEY") ?? "").trim();
    if (!geminiKey && !openaiKey) {
      return json(
        { error: "AI kaliti o'rnatilmagan. Supabase Edge Functions -> Secrets ga GEMINI_API_KEY yoki OPENAI_API_KEY qo'shing." },
        500,
      );
    }

    const errors: string[] = [];

    if (geminiKey) {
      try {
        const reply = await askGemini(geminiKey, messages);
        if (reply) return json({ reply, provider: "gemini" }, 200);
        errors.push("Gemini bo'sh javob qaytardi");
      } catch (e) {
        errors.push("Gemini: " + String((e as Error)?.message ?? e));
      }
    }

    if (openaiKey) {
      try {
        const reply = await askOpenai(openaiKey, messages);
        if (reply) return json({ reply, provider: "openai" }, 200);
        errors.push("OpenAI bo'sh javob qaytardi");
      } catch (e) {
        errors.push("OpenAI: " + String((e as Error)?.message ?? e));
      }
    }

    return json(
      { error: "AI javob bermadi. " + errors.join(" | ").slice(0, 400) },
      502,
    );
  } catch (e) {
    return json({ error: "Server xatosi: " + String(e) }, 500);
  }
});

function geminiModels(): string[] {
  const preferred = (Deno.env.get("GEMINI_MODEL") ?? "").trim();
  const list = [
    preferred,
    "gemini-3.5-flash-lite",
    "gemini-2.5-flash-lite",
    "gemini-2.0-flash",
  ].filter((m) => m.length > 0);
  return [...new Set(list)];
}

async function askGemini(apiKey: string, messages: Msg[]): Promise<string> {
  let lastError: unknown = null;
  for (const model of geminiModels()) {
    try {
      return await askGeminiModel(apiKey, messages, model);
    } catch (e) {
      lastError = e;
      const msg = String((e as Error)?.message ?? e).toLowerCase();
      // Model mavjud emas / eskirgan bo'lsa, keyingi modelni sinaymiz.
      const retry = msg.includes("not found") || msg.includes("not available") || msg.includes("no longer") || msg.includes("deprecated") || msg.includes("unknown name");
      if (!retry) throw e;
    }
  }
  throw lastError ?? new Error("Gemini modeli ishlamadi");
}

async function askGeminiModel(apiKey: string, messages: Msg[], model: string): Promise<string> {
  const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent?key=${encodeURIComponent(apiKey)}`;
  const res = await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      system_instruction: { parts: [{ text: SYSTEM_PROMPT }] },
      contents: messages.map((m) => ({
        role: m.role === "assistant" ? "model" : "user",
        parts: [{ text: m.content }],
      })),
      generationConfig: { temperature: 0.6, maxOutputTokens: 1024 },
    }),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(data?.error?.message || `xato (${res.status})`);
  }
  const parts = data?.candidates?.[0]?.content?.parts;
  return Array.isArray(parts) ? parts.map((p: any) => p?.text || "").join("").trim() : "";
}

async function askOpenai(apiKey: string, messages: Msg[]): Promise<string> {
  const model = (Deno.env.get("OPENAI_MODEL") ?? "").trim() || "gpt-4o-mini";
  const res = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${apiKey}`,
    },
    body: JSON.stringify({
      model,
      temperature: 0.6,
      max_tokens: 1024,
      messages: [{ role: "system", content: SYSTEM_PROMPT }, ...messages],
    }),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(data?.error?.message || `xato (${res.status})`);
  }
  return String(data?.choices?.[0]?.message?.content ?? "").trim();
}

function json(data: unknown, status: number): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
