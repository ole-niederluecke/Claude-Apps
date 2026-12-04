// Verbindung zu eurem Supabase-Projekt (Project Settings → API).
// Die URL und der "anon"/"publishable" Schlüssel sind öffentlich und dürfen hier stehen:
// Die Daten schützen die Regeln aus supabase/01_grundlage.sql, nicht dieser Schlüssel.
// NIEMALS den "service_role"/"secret" Schlüssel hier eintragen.
window.LA_CONFIG = {
  supabaseUrl: "https://mhhjqfkpdytivpmpulqn.supabase.co",
  supabaseKey: "sb_publishable_qFUVivOqJn5KKud4TpJnaw_Vze41Lz7",
  // Öffentlicher Schlüssel für Push-Benachrichtigungen (VAPID). Der private Teil liegt nur als Secret bei der Edge Function.
  pushKey: "BCiZdDPbLZyI0XQi0_YuT-Sq4ymeB5yleMmnNVthLRMb1q0i1pVbi9VNF90Iwi8VnIQfCtmWmsIMeeTJje3GIvU"
};
