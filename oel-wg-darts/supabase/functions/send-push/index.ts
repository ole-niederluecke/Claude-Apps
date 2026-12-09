// Verschickt die Push-Benachrichtigungen aus public.push_outbox (siehe supabase/02_push.sql). Übernommen aus der LA-App.
// Aufgerufen von der Datenbank (pg_net) mit dem Kopf „x-cron-secret“. Ohne passendes Geheimnis passiert nichts.
// Die Schlüssel (VAPID, Geheimnis für den Aufruf) liegen im Supabase Vault und werden über public.push_secrets() gelesen.
// SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY stellt Supabase selbst bereit. Bereitstellen mit verify_jwt = false.
import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const ALLOWED = /^https:\/\/(fcm\.googleapis\.com|android\.googleapis\.com|updates\.push\.services\.mozilla\.com|push\.services\.mozilla\.com|web\.push\.apple\.com|[a-z0-9-]+\.push\.apple\.com|[a-z0-9.-]+\.notify\.windows\.com)\//;

function same(a: string, b: string): boolean {
  if (!a || !b || a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
let keys: Record<string, string> | null = null;

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("forbidden", { status: 403 });
  if (!keys) {
    const { data, error } = await sb.rpc("push_secrets");
    if (error) return new Response("secrets: " + error.message, { status: 500 });
    keys = data as Record<string, string>;
  }
  if (!keys.push_cron_secret || !same(req.headers.get("x-cron-secret") ?? "", keys.push_cron_secret)) return new Response("forbidden", { status: 403 });
  if (!keys.vapid_public_key || !keys.vapid_private_key) return new Response("VAPID-Schlüssel fehlen im Vault", { status: 500 });
  webpush.setVapidDetails(keys.vapid_subject || "mailto:admin@example.org", keys.vapid_public_key, keys.vapid_private_key);

  const { data: rows, error } = await sb.rpc("push_claim", { p_limit: 200 });
  if (error) return new Response("claim: " + error.message, { status: 500 });
  const users = [...new Set((rows ?? []).map((r: { user_id: string }) => r.user_id))];
  const subs: Record<string, { endpoint: string; p256dh: string; auth: string }[]> = {};
  if (users.length) {
    const { data, error: e2 } = await sb.from("push_subscriptions").select("endpoint,user_id,p256dh,auth").in("user_id", users);
    if (e2) return new Response("subs: " + e2.message, { status: 500 });
    for (const s of data ?? []) (subs[s.user_id] ??= []).push(s);
  }

  let sent = 0, failed = 0;
  const gone = new Set<string>(), used = new Set<string>();
  for (const r of rows ?? []) {
    const list = (subs[r.user_id] ?? []).filter((s) => ALLOWED.test(s.endpoint) && !gone.has(s.endpoint));
    if (!list.length) { await sb.rpc("push_done", { p_id: r.id, p_result: "kein Gerät", p_sent: true }); continue; }
    const payload = JSON.stringify({ title: r.title, body: r.body, url: r.url || "./", tag: r.dedupe || r.kind + ":" + r.id });
    let ok = 0, retry = false;
    const errs: string[] = [];
    for (const s of list) {
      try {
        await webpush.sendNotification({ endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } }, payload,
          { TTL: r.kind === "remind" ? 4 * 3600 : 24 * 3600, urgency: r.kind === "test" ? "high" : "normal" });
        ok++; used.add(s.endpoint);
      } catch (e) {
        const code = (e as { statusCode?: number }).statusCode ?? 0;
        if (code === 404 || code === 410) gone.add(s.endpoint);          // Gerät abgemeldet oder App gelöscht
        else if (code === 429 || code >= 500 || code === 0) retry = true;  // später noch einmal versuchen
        errs.push(String(code || (e as Error).message).slice(0, 40));
      }
    }
    const done = ok > 0 || !retry;
    await sb.rpc("push_done", { p_id: r.id, p_result: `ok ${ok}/${list.length}${errs.length ? " · " + errs.join(",") : ""}`, p_sent: done });
    if (ok) sent++; else failed++;
  }
  if (gone.size) await sb.from("push_subscriptions").delete().in("endpoint", [...gone]);
  if (used.size) await sb.from("push_subscriptions").update({ last_used: new Date().toISOString() }).in("endpoint", [...used]);
  return new Response(JSON.stringify({ claimed: (rows ?? []).length, sent, failed, removed: gone.size }), { headers: { "Content-Type": "application/json" } });
});
