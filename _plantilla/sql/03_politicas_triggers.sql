-- ===== Ejecutar DESPUÉS de 02_funciones.sql =====
create policy inv_all on public.admin_invites as PERMISSIVE for ALL to authenticated using (is_owner()) with check (is_owner());
create policy orders_del on public.orders as PERMISSIVE for DELETE to authenticated using (is_owner());
create policy orders_read on public.orders as PERMISSIVE for SELECT to authenticated using (is_owner());
create policy orders_upd on public.orders as PERMISSIVE for UPDATE to authenticated using (is_owner()) with check (is_owner());
create policy owners_self on public.owners as PERMISSIVE for SELECT to authenticated using (user_id = auth.uid());
create policy products_del on public.products as PERMISSIVE for DELETE to authenticated using (is_owner());
create policy products_ins on public.products as PERMISSIVE for INSERT to authenticated with check (is_owner());
create policy products_read on public.products as PERMISSIVE for SELECT to anon,authenticated using (active OR is_owner());
create policy products_upd on public.products as PERMISSIVE for UPDATE to authenticated using (is_owner()) with check (is_owner());
create policy settings_read on public.settings as PERMISSIVE for SELECT to anon,authenticated using (true);
create policy settings_upd on public.settings as PERMISSIVE for UPDATE to authenticated using (is_owner()) with check (is_owner());

CREATE TRIGGER order_events_on_update AFTER UPDATE OF status, pay_status ON public.orders FOR EACH ROW EXECUTE FUNCTION trg_order_events();
CREATE TRIGGER products_limit BEFORE INSERT ON public.products FOR EACH ROW EXECUTE FUNCTION enforce_product_limit();
CREATE TRIGGER products_sync_stock BEFORE INSERT OR UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION sync_stock();
CREATE TRIGGER push_on_notice AFTER INSERT ON public.panel_notices FOR EACH ROW EXECUTE FUNCTION trg_push_notice();
CREATE TRIGGER push_on_order_sent AFTER UPDATE OF wa_sent_at ON public.orders FOR EACH ROW EXECUTE FUNCTION trg_push_order();
CREATE TRIGGER settings_guard_admin BEFORE UPDATE ON public.settings FOR EACH ROW EXECUTE FUNCTION guard_settings_admin();
CREATE TRIGGER trg_guard_invite_rol BEFORE INSERT OR UPDATE ON public.admin_invites FOR EACH ROW EXECUTE FUNCTION guard_invite_rol();

-- Storage (fotos y videos)
insert into storage.buckets (id,name,public) values ('media','media',true) on conflict do nothing;
create policy media_del on storage.objects as PERMISSIVE for DELETE to authenticated using (bucket_id = 'media' AND is_owner());
create policy media_ins on storage.objects as PERMISSIVE for INSERT to authenticated with check (bucket_id = 'media' AND is_owner());
create policy media_upd on storage.objects as PERMISSIVE for UPDATE to authenticated using (bucket_id = 'media' AND is_owner());

-- Tareas programadas (copia de seguridad diaria y "mantener despierto" el proyecto gratis)
select cron.schedule('backup-diario','30 6 * * *','select public.take_snapshot(''auto'')');
-- REEMPLAZAR __SUPABASE_URL__ y __ANON_KEY__ por los del proyecto nuevo antes de ejecutar:
select cron.schedule('keepalive','17 12 * * *', $$ select net.http_get(url := '__SUPABASE_URL__/rest/v1/settings?select=id&limit=1', headers := jsonb_build_object('apikey','__ANON_KEY__','Authorization','Bearer __ANON_KEY__')) $$);
