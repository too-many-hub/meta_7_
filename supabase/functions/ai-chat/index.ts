// meta_7_ AI yordamchi (Google Gemini).
// Supabase Dashboard -> Edge Functions -> "ai-chat" -> kodni shu fayldan qo'ying.
// Secret: GEMINI_API_KEY (Google AI Studio -> https://aistudio.google.com/apikey).
// Ixtiyoriy: GEMINI_MODEL (standart: gemini-2.5-flash).
//
// So'rov:  POST /functions/v1/ai-chat  { "messages": [{ "role": "user" | "assistant", "content": "..." }] }
// Javob:   { "reply": "..." }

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

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  try {
    const apiKey = Deno.env.get("GEMINI_API_KEY");
    if (!apiKey) {
      return json({ error: "GEMINI_API_KEY o'rnatilmagan. Supabase Edge Functions -> Secrets ga qo'shing." }, 500);
    }
    const model = Deno.env.get("GEMINI_MODEL") || "gemini-2.5-flash";

    const body = await req.json().catch(() => ({}));
    const raw = Array.isArray(body?.messages) ? body.messages : [];
    const messages = raw
      .filter((m: any) => m && typeof m.content === "string" && m.content.trim().length > 0)
      .slice(-20)
      .map((m: any) => ({
        role: m.role === "assistant" ? "model" : "user",
        parts: [{ text: String(m.content).slice(0, 4000) }],
      }));

    if (messages.length === 0) {
      return json({ error: "Xabar bo'sh." }, 400);
    }

    const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent?key=${encodeURIComponent(apiKey)}`;
    const res = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        system_instruction: { parts: [{ text: SYSTEM_PROMPT }] },
        contents: messages,
        generationConfig: { temperature: 0.6, maxOutputTokens: 1024 },
      }),
    });

    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      const msg = data?.error?.message || `Gemini xatosi (${res.status})`;
      return json({ error: msg }, 502);
    }

    const parts = data?.candidates?.[0]?.content?.parts;
    const reply = Array.isArray(parts)
      ? parts.map((p: any) => p?.text || "").join("").trim()
      : "";

    if (!reply) {
      return json({ error: "AI javob qaytarmadi. Qayta urinib ko'ring." }, 502);
    }
    return json({ reply }, 200);
  } catch (e) {
    return json({ error: "Server xatosi: " + String(e) }, 500);
  }
});

function json(data: unknown, status: number): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
