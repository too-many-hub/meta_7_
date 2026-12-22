// meta_7_ xodimlar (direktor / o'qituvchi) hisoblarini boshqarish.
//
// Supabase Dashboard -> Edge Functions -> "admin-users" -> kodni shu fayldan qo'ying.
// Qo'shimcha secret kerak emas: SUPABASE_URL, SUPABASE_ANON_KEY va
// SUPABASE_SERVICE_ROLE_KEY Edge Functions muhitida avtomatik mavjud.
// Service_role kaliti faqat shu serverda ishlatiladi, ilovaga qo'yilmaydi.
//
// So'rov (foydalanuvchi tokeni bilan): POST /functions/v1/admin-users
//   { "action": "create", "full_name", "email", "phone", "password", "role": "teacher"|"admin", "center_id" }
//   { "action": "reset_password", "user_id", "password" }
//   { "action": "delete", "user_id" }
// Javob: { "ok": true } yoki { "ok": false, "error": "..." } (status 200).

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const ANON_KEY =
  Deno.env.get("SUPABASE_ANON_KEY") ??
  Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
  Deno.env.get("SB_PUBLISHABLE_KEY") ??
  "";
const SERVICE_KEY =
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? Deno.env.get("SB_SECRET_KEY") ?? "";

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  try {
    if (!SERVICE_KEY) {
      return json({ ok: false, error: "Server sozlamasi yetishmaydi (service_role kaliti)." });
    }

    const authHeader = req.headers.get("Authorization") ?? "";
    const token = authHeader.replace(/^Bearer\s+/i, "").trim();
    if (!token) {
      return json({ ok: false, error: "Avval tizimga kiring." });
    }

    // 1. Chaqiruvchini aniqlash (uning o'z tokeni bilan).
    const callerClient = createClient(SUPABASE_URL, ANON_KEY, {
      global: { headers: { Authorization: `Bearer ${token}` } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: userData, error: userErr } = await callerClient.auth.getUser(token);
    const caller = userData?.user;
    if (userErr || !caller) {
      return json({ ok: false, error: "Sessiya eskirgan. Qayta kiring." });
    }

    // 2. Chaqiruvchining roli va markazi (service_role bilan, RLS chetlab o'tiladi).
    const admin = createClient(SUPABASE_URL, SERVICE_KEY, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: me, error: meErr } = await admin
      .from("profiles")
      .select("id, role, center_id, is_active")
      .eq("id", caller.id)
      .maybeSingle();
    if (meErr || !me) {
      return json({ ok: false, error: "Profil topilmadi." });
    }
    const myRole = String(me.role);
    if (myRole !== "owner" && myRole !== "admin") {
      return json({ ok: false, error: "Bu amal uchun ruxsat yo'q." });
    }
    if (me.is_active === false) {
      return json({ ok: false, error: "Hisobingiz vaqtincha o'chirilgan." });
    }

    const body = await req.json().catch(() => ({}));
    const action = String(body?.action ?? "");

    if (action === "create") {
      const fullName = String(body?.full_name ?? "").trim();
      const email = String(body?.email ?? "").trim().toLowerCase();
      const phoneRaw = body?.phone == null ? "" : String(body.phone).trim();
      const password = String(body?.password ?? "");
      const role = String(body?.role ?? "teacher");

      if (fullName.length < 2) return json({ ok: false, error: "Xodim ismini kiriting." });
      if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
        return json({ ok: false, error: "Email noto'g'ri." });
      }
      if (password.length < 6) {
        return json({ ok: false, error: "Parol kamida 6 belgidan iborat bo'lsin." });
      }
      if (role !== "teacher" && role !== "admin") {
        return json({ ok: false, error: "Lavozim noto'g'ri." });
      }
      // Direktor (admin) faqat o'qituvchi qo'shadi; direktor lavozimini faqat ega beradi.
      if (myRole === "admin" && role !== "teacher") {
        return json({ ok: false, error: "Direktor faqat o'qituvchi qo'sha oladi." });
      }

      // Markaz: direktor uchun faqat o'z markazi; ega uchun tanlangan yoki o'z markazi.
      let centerId: string | null = null;
      if (myRole === "admin") {
        centerId = me.center_id;
        if (!centerId) {
          return json({ ok: false, error: "Sizga markaz biriktirilmagan." });
        }
      } else {
        centerId = body?.center_id ? String(body.center_id) : me.center_id;
        if (!centerId) {
          return json({ ok: false, error: "Avval markaz yarating." });
        }
        const { data: center } = await admin
          .from("centers")
          .select("id")
          .eq("id", centerId)
          .maybeSingle();
        if (!center) return json({ ok: false, error: "Markaz topilmadi." });
      }

      const created = await admin.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        user_metadata: { full_name: fullName, phone: phoneRaw || null },
      });
      if (created.error || !created.data?.user) {
        const msg = String(created.error?.message ?? "");
        if (/already|registered|exists/i.test(msg)) {
          return json({ ok: false, error: "Bu email allaqachon ro'yxatdan o'tgan." });
        }
        return json({ ok: false, error: "Hisob yaratilmadi: " + msg });
      }
      const newId = created.data.user.id;

      // Trigger profilni "student" rolida yaratadi; endi to'g'ri rol va markazni beramiz.
      const upd = await admin
        .from("profiles")
        .update({
          role,
          center_id: centerId,
          full_name: fullName,
          phone: phoneRaw || null,
          is_active: true,
        })
        .eq("id", newId);
      if (upd.error) {
        await admin.auth.admin.deleteUser(newId).catch(() => {});
        return json({ ok: false, error: "Profil saqlanmadi: " + upd.error.message });
      }
      return json({ ok: true, user_id: newId });
    }

    if (action === "reset_password") {
      const userId = String(body?.user_id ?? "");
      const password = String(body?.password ?? "");
      if (!userId) return json({ ok: false, error: "Xodim tanlanmagan." });
      if (password.length < 6) {
        return json({ ok: false, error: "Parol kamida 6 belgidan iborat bo'lsin." });
      }
      const target = await getTarget(admin, userId);
      if (!target) return json({ ok: false, error: "Xodim topilmadi." });
      const denied = canManage(me, target, caller.id);
      if (denied) return json({ ok: false, error: denied });
      const upd = await admin.auth.admin.updateUserById(userId, { password });
      if (upd.error) return json({ ok: false, error: "Parol yangilanmadi: " + upd.error.message });
      return json({ ok: true });
    }

    if (action === "delete") {
      const userId = String(body?.user_id ?? "");
      if (!userId) return json({ ok: false, error: "Xodim tanlanmagan." });
      if (userId === caller.id) {
        return json({ ok: false, error: "O'zingizni o'chira olmaysiz." });
      }
      const target = await getTarget(admin, userId);
      if (!target) return json({ ok: false, error: "Xodim topilmadi." });
      const denied = canManage(me, target, caller.id);
      if (denied) return json({ ok: false, error: denied });
      if (target.role === "owner") {
        return json({ ok: false, error: "Markaz egasini o'chirib bo'lmaydi." });
      }
      const del = await admin.auth.admin.deleteUser(userId);
      if (del.error) return json({ ok: false, error: "O'chirilmadi: " + del.error.message });
      return json({ ok: true });
    }

    return json({ ok: false, error: "Noma'lum amal." });
  } catch (e) {
    return json({ ok: false, error: "Server xatosi: " + String(e) });
  }
});

async function getTarget(admin: any, userId: string) {
  const { data } = await admin
    .from("profiles")
    .select("id, role, center_id")
    .eq("id", userId)
    .maybeSingle();
  return data;
}

// Direktor faqat o'z markazidagi o'qituvchini boshqaradi; ega hammasini (egadan tashqari).
function canManage(
  me: { id: string; role: string; center_id: string | null },
  target: { id: string; role: string; center_id: string | null },
  callerId: string,
): string | null {
  if (target.id === callerId) return "Bu amalni o'zingizga qo'llay olmaysiz.";
  if (me.role === "owner") return null;
  if (me.role === "admin") {
    if (target.center_id !== me.center_id) {
      return "Boshqa markaz xodimini o'zgartira olmaysiz.";
    }
    if (target.role !== "teacher") {
      return "Direktor faqat o'qituvchilarni boshqara oladi.";
    }
    return null;
  }
  return "Bu amal uchun ruxsat yo'q.";
}

function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
