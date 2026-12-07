import webpush from "npm:web-push@3.6.7";
import { createClient } from "jsr:@supabase/supabase-js@2";

Deno.serve(async (req: Request) => {
  try {
    const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const { data: cfg } = await sb.from("push_cfg").select("*").eq("id", 1).single();
    if (!cfg || req.headers.get("x-push-secret") !== cfg.secret) return new Response("no", { status: 401 });
    const b = await req.json();
    const fmt = (n: unknown) => new Intl.NumberFormat("es-AR", { style: "currency", currency: "ARS", maximumFractionDigits: 0 }).format(Number(n || 0));
    let payload: string;
    let userIds: string[] | null = null;
    if (b.test) {
      payload = JSON.stringify({ title: "🔔 Aviso de prueba", body: "Asi te va a llegar cuando entre una reserva nueva.", url: "/#admin" });
    } else if (b.kind === "store") {
      const t: Record<string, string> = { closed: "🔒 Tienda cerrada", open: "🔓 Tienda abierta", auto: "🕒 Tienda en horario automático" };
      const ac: Record<string, string> = { closed: "cerró la tienda", open: "abrió la tienda", auto: "volvió la tienda al horario automático" };
      const when = new Date().toLocaleString("es-AR", { timeZone: "America/Argentina/Buenos_Aires", day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit" });
      payload = JSON.stringify({
        title: t[b.action] || "Cambio en la tienda",
        body: String(b.actor || "Un invitado") + " (" + String(b.role || "Invitado") + ") " + (ac[b.action] || "modificó la tienda") + " · " + when,
        url: "/#admin", tag: "tienda", vibrate: [600, 200, 150, 200, 600],
      });
      const ids = new Set<string>();
      const { data: ow } = await sb.from("owners").select("user_id,created_at").order("created_at", { ascending: true }).limit(1);
      (ow || []).forEach((x: any) => ids.add(x.user_id));
      const { data: pa } = await sb.from("platform_admins").select("user_id");
      (pa || []).forEach((x: any) => ids.add(x.user_id));
      userIds = [...ids];
    } else if (b.kind === "turno") {
      const pago = b.mode === "vip" ? "Clienta frecuente (sin seña)" : b.mode === "gift" ? "Pagado con gift card 🎁" : (b.mode === "total" ? "Pago total " : "Seña ") + fmt(b.total);
      payload = JSON.stringify({
        title: "💜 Nueva reserva " + (b.no ? "#" + b.no : ""),
        body: [(b.name || "Una clienta"), b.when || "", pago].filter(Boolean).join(" · "),
        url: "/#admin", tag: "turno-" + (b.no || ""),
      });
    } else if (b.kind === "sobre") {
      payload = JSON.stringify({
        title: "⚡ Pedido de sobreturno",
        body: [(b.name || "Una clienta"), b.service || "", b.when || ""].filter(Boolean).join(" · ") + " · aceptalo o rechazalo en el panel",
        url: "/#admin", tag: "sobre-" + (b.when || ""), vibrate: [300, 120, 300, 120, 300],
      });
    } else if (b.kind === "cxl") {
      payload = JSON.stringify({
        title: "🙋 Turno cancelado por la clienta",
        body: [(b.name || "Una clienta"), b.service || "", b.when || ""].filter(Boolean).join(" · ") + " · el horario quedó libre",
        url: "/#admin", tag: "cxl-" + (b.when || ""), vibrate: [400, 150, 400],
      });
    } else if (b.kind === "move") {
      payload = JSON.stringify({
        title: "🔁 Turno cambiado por la clienta",
        body: [(b.name || "Una clienta"), b.service || "", "ahora el " + (b.when || "")].filter(Boolean).join(" · "),
        url: "/#admin", tag: "move-" + (b.when || ""), vibrate: [400, 150, 400],
      });
    } else if (b.kind === "aca") {
      payload = JSON.stringify({
        title: b.mode === "aviso" ? "🎓 Quiere aviso de un curso" : "🎓 Nueva inscripción a la Academia",
        body: [(b.name || "Una alumna"), b.course || ""].filter(Boolean).join(" · "),
        url: "/#admin", tag: "aca",
      });
    } else if (b.kind === "wl") {
      payload = JSON.stringify({
        title: "⏳ Nueva en lista de espera",
        body: [(b.name || "Una clienta"), b.service || ""].filter(Boolean).join(" · "),
        url: "/#admin", tag: "wl",
      });
    } else if (b.kind === "gift") {
      payload = JSON.stringify({
        title: "🎁 Nueva gift card",
        body: (b.de || "Alguien") + " → " + (b.para || "") + " · " + fmt(b.total),
        url: "/#admin", tag: "gift",
      });
    } else {
      payload = JSON.stringify({
        title: "🔔 Nuevo pedido " + (b.no ? "#" + b.no : ""),
        body: ((b.name || "Un cliente") + " · " + fmt(b.total)).trim(),
        url: "/#admin",
      });
    }
    webpush.setVapidDetails("mailto:admin@estetica.onrender.com", cfg.vapid_pub, cfg.vapid_priv);
    let q = sb.from("push_subs").select("*");
    if (b.test && b.user) q = q.eq("user_id", b.user);
    if (userIds) q = q.in("user_id", userIds.length ? userIds : ["00000000-0000-0000-0000-000000000000"]);
    const { data: subs } = await q;
    let sent = 0, gone = 0; const errs: string[] = [];
    await Promise.all((subs || []).map(async (s: any) => {
      try {
        await webpush.sendNotification({ endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } }, payload, { TTL: 86400, urgency: "high" });
        sent++;
      } catch (e: any) {
        errs.push(String(e && (e.statusCode || e.message)));
        if (e && (e.statusCode === 404 || e.statusCode === 410)) { gone++; await sb.from("push_subs").delete().eq("id", s.id); }
      }
    }));
    return new Response(JSON.stringify({ ok: true, sent, gone, errs }), { headers: { "Content-Type": "application/json" } });
  } catch (e) {
    return new Response(JSON.stringify({ ok: false, error: String(e) }), { status: 500 });
  }
});
