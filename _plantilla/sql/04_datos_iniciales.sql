-- ===== Datos iniciales de una tienda NUEVA (ejecutar al final) =====
-- 1) Fila de configuración (el panel la edita después)
insert into public.settings (id, biz, bank, product_limit, perms) values (1, '{}', '{}', 29, '{}') on conflict (id) do nothing;
-- 2) Código de primer uso: con este código el DUEÑO crea su cuenta la primera vez (pantalla "Primer ingreso").
--    Cambiar por un código propio y anotarlo.
insert into public.setup (code) values ('CAMBIAR-ESTE-CODIGO') on conflict do nothing;
-- 3) Claves del aviso de pedidos en el celular (push). Generar VAPID con:  npx web-push generate-vapid-keys
--    url = https://<proyecto>.supabase.co/functions/v1/notify-order   ·   secret = texto largo al azar
-- insert into public.push_cfg (id, vapid_pub, vapid_priv, secret, url) values (1, '<pub>', '<priv>', '<secreto>', 'https://<proyecto>.supabase.co/functions/v1/notify-order');
-- 4) Después de crear TU cuenta de plataforma (Propietario, invisible para el dueño), darle ese rol:
-- insert into public.platform_admins (user_id) select id from auth.users where email = '<tu email>';
-- 5) Teléfono de soporte técnico que ve el dueño (opcional)
-- insert into public.platform_cfg (key, value) values ('support_tel', '5491140826213');
