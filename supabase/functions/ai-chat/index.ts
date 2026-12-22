// meta_7_ AI yordamchi (Google Gemini + OpenAI zaxira).
//
// Supabase Dashboard -> Edge Functions -> "ai-chat" -> kodni shu fayldan qo'ying.
// Secrets (kamida bittasi kerak):
//   GEMINI_API_KEY  — Google AI Studio -> https://aistudio.google.com/apikey
//   OPENAI_API_KEY  — OpenAI -> https://platform.openai.com/api-keys
// Ixtiyoriy: GEMINI_MODEL, OPENAI_MODEL (standart: gpt-4o-mini).
// Gemini modellari tartib bilan sinaladi: gemini-3.5-flash-lite, gemini-2.5-flash-lite, gemini-2.0-flash.
// Agar ularning bari ishlamasa, Google'dagi mavjud modellar ro'yxatidan mosini tanlaydi.
// Versiya: v3 (2026-12-22) — javobda "v": 3 qaytadi; eski kodda bu maydon yo'q.
// Hisobot rejimi: { "mode": "report", "messages": [{ "role": "user", "content": "..." }] }
//   — bot 07:00-09:00 kelganlar ro'yxatiga qisqa AI xulosa yozadi.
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
  "Har javobni salomlashuvdan boshla emas; to'g'ridan-to'g'ri savolga javob ber.",
  "Xatoni tushuntirganda: avval xato qayerda ekanini ayt, keyin to'g'ri yechimni qadam-baqadam ko'rsat, oxirida qisqa qoida ber.",
  "Matematikada hisob-kitobni aniq bajar, javobni tekshir.",
  "Agar savol darsga aloqador bo'lmasa yoki aniq emas bo'lsa, muloyimlik bilan aniqlashtirib so'ra.",
  "Hech qachon boshqa o'quvchining ma'lumotini so'rama va berma. Reklama yoki havolalarni taklif qilma.",
  "Javoblar juda uzun bo'lmasin: odatda 150-250 so'z yetarli. Kerak bo'lsa ro'yxat va formulalardan foydalan.",
].join(" ");

const REPORT_PROMPT = [
  "Sen meta_7_ o'quv markazining yordamchisisan. Senga ertalab 07:00-09:00 orasida kelgan o'quvchilar ro'yxati beriladi.",
  "O'zbek tilida (lotin yozuvida), qisqa va aniq 2-3 gapdan iborat xulosa yoz.",
  "Faqat ro'yxatdagi ma'lumotga tayan: jami nechta o'quvchi kelgani, qaysi guruhlarda ko'proq ekani yoki nechida kelgani haqida ayt.",
  "Ro'yxatda yo'q ma'lumotni o'ylab topma. Ismlarni takrorlab uzun ro'yxat yozma. HTML ishlatma.",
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

    const isReport = body?.mode === "report";
    const systemPrompt = isReport ? REPORT_PROMPT : SYSTEM_PROMPT;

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
        const reply = await askGemini(geminiKey, messages, systemPrompt);
        if (reply) return json({ reply, provider: "gemini", v: 3 }, 200);
        errors.push("Gemini bo'sh javob qaytardi");
      } catch (e) {
        errors.push("Gemini: " + String((e as Error)?.message ?? e));
      }
    }

    if (openaiKey) {
      try {
        const reply = await askOpenai(openaiKey, messages, systemPrompt);
        if (reply) return json({ reply, provider: "openai", v: 3 }, 200);
        errors.push("OpenAI bo'sh javob qaytardi");
      } catch (e) {
        errors.push("OpenAI: " + String((e as Error)?.message ?? e));
      }
    }

    return json(
      { error: "AI javob bermadi (v3). " + errors.join(" | ").slice(0, 400) },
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

async function askGemini(apiKey: string, messages: Msg[], systemPrompt: string): Promise<string> {
  let lastError: unknown = null;
  const tried = new Set<string>();
  const attempt = async (model: string): Promise<string> => {
    tried.add(model);
    try {
      return await askGeminiModel(apiKey, messages, model, systemPrompt);
    } catch (e) {
      lastError = e;
      const msg = String((e as Error)?.message ?? e).toLowerCase();
      // Model mavjud emas / eskirgan / bu turdagi so'rovni qo'llamasa,
      // keyingi modelni sinaymiz. Kalit xatosi bo'lsa darhol to'xtaymiz.
      const modelIssue = msg.includes("not found") || msg.includes("not available") ||
        msg.includes("no longer") || msg.includes("deprecated") ||
        msg.includes("unknown name") || msg.includes("not supported") ||
        msg.includes("does not support");
      if (!modelIssue) throw e;
      return "";
    }
  };
  for (const model of geminiModels()) {
    if (tried.has(model)) continue;
    const reply = await attempt(model);
    if (reply) return reply;
  }
  // Zaxira: Google'dan hozir mavjud modellarni so'rab, mosini sinaymiz.
  // Shu tariqa kelajakda model nomi o'zgarsa ham ilova ishlashda davom etadi.
  let discovered: string[] = [];
  try {
    discovered = await listGeminiModels(apiKey);
  } catch (_) {
    // Ro'yxatni ololmasak, oxirgi xatoni qaytaramiz.
  }
  for (const model of discovered) {
    if (tried.has(model)) continue;
    const reply = await attempt(model);
    if (reply) return reply;
  }
  throw lastError ?? new Error("Gemini modeli ishlamadi");
}

/// Google'dagi mavjud generateContent modellaridan eng mos 3 tasini tanlaydi.
async function listGeminiModels(apiKey: string): Promise<string[]> {
  const res = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models?key=${encodeURIComponent(apiKey)}`,
  );
  if (!res.ok) throw new Error(`modellar ro'yxati xatosi (${res.status})`);
  const data = await res.json().catch(() => ({}));
  const models: any[] = Array.isArray(data?.models) ? data.models : [];
  const names = models
    .filter((m) => Array.isArray(m?.supportedGenerationMethods) && m.supportedGenerationMethods.includes("generateContent"))
    .map((m) => String(m?.name ?? "").replace(/^models\//, ""))
    .filter((n) => n.length > 0 && !n.includes("embedding") && !n.includes("image") && !n.includes("tts"));
  names.sort((a, b) => modelScore(b) - modelScore(a));
  return names.slice(0, 3);
}

function modelScore(name: string): number {
  let s = 0;
  if (name.includes("3.5-flash-lite")) s += 100;
  if (name.includes("flash-latest")) s += 95;
  if (name.includes("flash-lite")) s += 80;
  if (name.includes("flash")) s += 60;
  if (name.includes("3")) s += 30;
  if (name.includes("2.5")) s += 20;
  return s;
}

async function askGeminiModel(apiKey: string, messages: Msg[], model: string, systemPrompt: string): Promise<string> {
  const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent?key=${encodeURIComponent(apiKey)}`;
  const res = await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      system_instruction: { parts: [{ text: systemPrompt }] },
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

async function askOpenai(apiKey: string, messages: Msg[], systemPrompt: string): Promise<string> {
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
      messages: [{ role: "system", content: systemPrompt }, ...messages],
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
