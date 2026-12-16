// Offline-Cache für die App-Hülle. Daten (Supabase) werden nie zwischengespeichert.
// Immer zuerst frisch aus dem Netz, offline aus dem Cache. So gibt es nach einem Update nie alte Dateien.
const CACHE = "la-team-20261216-3";
const CORE = ["./", "index.html", "app.js", "xlsx-plan.js", "plan-format.js", "plan-fix.js", "config.js", "vendor/supabase-2.118.0.js", "manifest.webmanifest",
  "logo.png", "icon-192.png", "icon-512.png", "apple-touch-icon.png"];
self.addEventListener("install", e => {
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(CORE.map(u => new Request(u, { cache: "reload" })))).then(() => self.skipWaiting()));
});
self.addEventListener("activate", e => {
  e.waitUntil(caches.keys()
    .then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k))))
    .then(() => self.clients.claim()));
});
self.addEventListener("fetch", e => {
  const req = e.request;
  const url = new URL(req.url);
  if (req.method !== "GET" || url.origin !== self.location.origin) return;
  // Versionsabfrage nie zwischenspeichern (sonst sammelt sich pro Abfrage ein Eintrag im Cache an)
  if (url.pathname.endsWith("/version.json")) return;
  const key = req.mode === "navigate" ? "index.html" : req;
  e.respondWith(fetch(req, { cache: "no-cache" })
    .then(r => { if (r.ok) { const c = r.clone(); caches.open(CACHE).then(x => x.put(key, c)); } return r; })
    .catch(() => caches.match(key)));
});

// Push-Benachrichtigungen (verschickt von der Edge Function send-push)
self.addEventListener("push", e => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch { d = { body: e.data ? e.data.text() : "" }; }
  e.waitUntil(self.registration.showNotification(d.title || "LT DSHS Köln", {
    body: d.body || "", icon: "icon-192.png", badge: "icon-192.png", tag: d.tag || undefined, renotify: !!d.tag, data: { url: d.url || "./" }
  }));
});
self.addEventListener("notificationclick", e => {
  e.notification.close();
  const url = new URL((e.notification.data && e.notification.data.url) || "./", self.registration.scope).href;
  e.waitUntil(self.clients.matchAll({ type: "window", includeUncontrolled: true }).then(list => {
    const c = list.find(w => w.url.startsWith(self.registration.scope));
    if (c) { c.postMessage({ type: "open", url }); return c.focus(); }
    return self.clients.openWindow(url);
  }));
});
