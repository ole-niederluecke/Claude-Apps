// Bierathleten Darts Trainer: Konten anlegen und verwalten.
//   register: Benutzername, Passwort und Einladungscode → neues, sofort nutzbares Konto (keine E-Mail nötig).
//             Das allererste Konto wird Admin.
//   reset_password / delete_user: nur für Admins (angemeldet, Token im Authorization-Kopf).
// Bereitstellen mit verify_jwt = false (die Funktion prüft selbst). SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY stellt Supabase bereit.
import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const CORS = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const out = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });
const USER = /^[A-Za-z0-9ÄÖÜäöüß._-]{2,24}$/;

// Benutzername → interne Anmelde-Adresse (gleiche Regel wie in der App)
function loginEmail(name: string): string {
  const hex = [...new TextEncoder().encode(name.trim().toLowerCase())].map((b) => b.toString(16).padStart(2, "0")).join("");
  return `u${hex}@bierathleten-darts.invalid`;
}
function same(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return out({ error: "Nur POST" }, 405);
  let b: Record<string, string>;
  try { b = await req.json(); } catch { return out({ error: "Ungültige Anfrage" }, 400); }

  if (b.action === "register") {
    const name = String(b.username || "").trim(), pw = String(b.password || ""), code = String(b.code || "").trim();
    if (!USER.test(name)) return out({ error: "Der Benutzername braucht 2 bis 24 Zeichen: Buchstaben, Zahlen, Punkt, Strich oder Unterstrich." }, 400);
    if (pw.length < 6 || pw.length > 72) return out({ error: "Das Passwort braucht mindestens 6 Zeichen." }, 400);
    // Bremse gegen Durchprobieren: höchstens 8 falsche Codes pro Adresse und 40 insgesamt in 15 Minuten
    const ip = (req.headers.get("x-forwarded-for") || "").split(",")[0].trim().slice(0, 64) || "?";
    const since = new Date(Date.now() - 15 * 60 * 1000).toISOString();
    const [{ count: mine }, { count: all }] = await Promise.all([
      sb.from("register_attempts").select("ip", { count: "exact", head: true }).eq("ip", ip).gte("at", since),
      sb.from("register_attempts").select("ip", { count: "exact", head: true }).gte("at", since),
    ]);
    if ((mine ?? 0) >= 8 || (all ?? 0) >= 40) return out({ error: "Zu viele Versuche. Bitte in 15 Minuten nochmal probieren." }, 429);
    const { data: st } = await sb.from("app_settings").select("invite_code").eq("id", 1).maybeSingle();
    if (!st || !same(code.toLowerCase(), String(st.invite_code).toLowerCase())) {
      await sb.from("register_attempts").insert({ ip });
      await sleep(1200);
      return out({ error: "Der Einladungscode stimmt nicht." }, 403);
    }
    const { data: taken } = await sb.from("profiles").select("id").ilike("username", name.replace(/[%_\\]/g, "\\$&")).limit(1);
    if (taken && taken.length) return out({ error: "Diesen Benutzernamen gibt es schon." }, 409);
    const { data: u, error } = await sb.auth.admin.createUser({ email: loginEmail(name), password: pw, email_confirm: true, user_metadata: { username: name } });
    if (error || !u.user) return out({ error: error?.message?.includes("already") ? "Diesen Benutzernamen gibt es schon." : "Konto konnte nicht angelegt werden: " + (error?.message || "") }, 400);
    const { count } = await sb.from("profiles").select("id", { count: "exact", head: true });
    const { error: e2 } = await sb.from("profiles").insert({ id: u.user.id, username: name, is_admin: (count ?? 0) === 0 });
    if (e2) { await sb.auth.admin.deleteUser(u.user.id); return out({ error: "Konto konnte nicht angelegt werden: " + e2.message }, 400); }
    return out({ ok: true, email: loginEmail(name) });
  }

  // ab hier nur Admins
  const token = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  const { data: me } = token ? await sb.auth.getUser(token) : { data: { user: null } };
  if (!me?.user) return out({ error: "Bitte anmelden" }, 401);
  const { data: prof } = await sb.from("profiles").select("is_admin, blocked").eq("id", me.user.id).maybeSingle();
  if (!prof || !prof.is_admin || prof.blocked) return out({ error: "Nur für Admins" }, 403);
  const target = String(b.user_id || "");
  if (!/^[0-9a-f-]{36}$/.test(target)) return out({ error: "Konto fehlt" }, 400);
  if (target === me.user.id) return out({ error: "Das eigene Konto lässt sich hier nicht ändern" }, 400);

  if (b.action === "reset_password") {
    const pw = String(b.password || "");
    if (pw.length < 6 || pw.length > 72) return out({ error: "Das Passwort braucht mindestens 6 Zeichen." }, 400);
    const { error } = await sb.auth.admin.updateUserById(target, { password: pw });
    return error ? out({ error: error.message }, 400) : out({ ok: true });
  }
  if (b.action === "delete_user") {
    const { error } = await sb.auth.admin.deleteUser(target);
    return error ? out({ error: error.message }, 400) : out({ ok: true });
  }
  return out({ error: "Unbekannte Aktion" }, 400);
});
