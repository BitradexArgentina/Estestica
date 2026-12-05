-- ===== Funciones de la plantilla (ejecutar después de 01 y antes de 03) =====

CREATE OR REPLACE FUNCTION public.ack_notices()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.my_role() not in ('creador','propietario') then return false; end if;
  update public.panel_notices set read_at=now() where read_at is null; return true;
end $function$
;
revoke all on function public.ack_notices() from public; grant execute on function public.ack_notices() to authenticated;
revoke all on function public.ack_notices() from public; grant execute on function public.ack_notices() to service_role;

CREATE OR REPLACE FUNCTION public.adjust_stock(p_items jsonb, p_sign integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare it jsonb; pr public.products%rowtype; col text; tt text; q int; i int; vs jsonb;
begin
 for it in select * from jsonb_array_elements(p_items) loop
  if it->>'id' is null then continue; end if;
  select * into pr from public.products where id=(it->>'id')::uuid for update;
  if not found then continue; end if;
  col:=coalesce(it->>'c',''); tt:=coalesce(it->>'t',''); q:=(it->>'q')::int;
  if jsonb_array_length(pr.variants)>0 then
   vs:=pr.variants;
   for i in 0..jsonb_array_length(vs)-1 loop
    if coalesce(vs->i->>'c','')=col and coalesce(vs->i->>'t','')=tt then
      vs:=jsonb_set(vs,array[i::text,'s'],to_jsonb(greatest((vs->i->>'s')::int+p_sign*q,0)));
    end if;
   end loop;
   update public.products set variants=vs where id=pr.id;
  else
   update public.products set stock=greatest(stock+p_sign*q,0) where id=pr.id;
  end if;
 end loop;
end $function$
;
revoke all on function public.adjust_stock(p_items jsonb, p_sign integer) from public; grant execute on function public.adjust_stock(p_items jsonb, p_sign integer) to service_role;

CREATE OR REPLACE FUNCTION public.assign_order(p_order uuid, p_courier uuid, p_paid boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.couriers%rowtype; ex public.deliveries%rowtype;
begin
 if not public.is_owner() then raise exception 'SIN_PERMISO'; end if;
 if not public.perm_on('repartidores') then raise exception 'FUNCION_DESACTIVADA'; end if;
 if not exists(select 1 from public.orders where id=p_order) then raise exception 'NO_ORDER'; end if;
 select * into ex from public.deliveries where order_id=p_order;
 if p_courier is null then
   if found and ex.status<>'entregado' then delete from public.deliveries where order_id=p_order; end if;
   return true;
 end if;
 select * into c from public.couriers where id=p_courier and active;
 if not found then raise exception 'REPARTIDOR_INVALIDO'; end if;
 insert into public.deliveries(order_id,courier_id,courier_name,status,ship_paid) values(p_order,c.id,c.name,'asignado',coalesce(p_paid,false))
 on conflict(order_id) do update set courier_id=c.id,courier_name=c.name,status='asignado',ship_paid=coalesce(p_paid,false),updated_at=now(),done_at=null;
 insert into public.delivery_events(order_id,courier_id,courier_name,action) values(p_order,c.id,c.name,'assigned');
 return true;
end $function$
;
revoke all on function public.assign_order(p_order uuid, p_courier uuid, p_paid boolean) from public; grant execute on function public.assign_order(p_order uuid, p_courier uuid, p_paid boolean) to authenticated;
revoke all on function public.assign_order(p_order uuid, p_courier uuid, p_paid boolean) from public; grant execute on function public.assign_order(p_order uuid, p_courier uuid, p_paid boolean) to service_role;

CREATE OR REPLACE FUNCTION public.backup_data()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'version',1,'generated_at',now(),
    'products',coalesce((select jsonb_agg(to_jsonb(t)) from public.products t),'[]'),
    'settings',coalesce((select jsonb_agg(to_jsonb(t)) from public.settings t),'[]'),
    'orders',coalesce((select jsonb_agg(to_jsonb(t)) from public.orders t),'[]'),
    'order_events',coalesce((select jsonb_agg(to_jsonb(t)) from public.order_events t),'[]'),
    'couriers',coalesce((select jsonb_agg(to_jsonb(t)) from public.couriers t),'[]'),
    'deliveries',coalesce((select jsonb_agg(to_jsonb(t)) from public.deliveries t),'[]'),
    'delivery_events',coalesce((select jsonb_agg(to_jsonb(t)) from public.delivery_events t),'[]'),
    'panel_notices',coalesce((select jsonb_agg(to_jsonb(t)) from public.panel_notices t),'[]'),
    'admins',coalesce((select jsonb_agg(jsonb_build_object('email',u.email,'rol',o.rol,'since',o.created_at)) from public.owners o join auth.users u on u.id=o.user_id),'[]')
  ) $function$
;
revoke all on function public.backup_data() from public; grant execute on function public.backup_data() to service_role;

CREATE OR REPLACE FUNCTION public.backup_now()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists(select 1 from public.platform_admins where user_id=auth.uid()) then raise exception 'SIN_PERMISO'; end if;
  perform public.take_snapshot('manual');
  return public.backup_data();
end $function$
;
revoke all on function public.backup_now() from public; grant execute on function public.backup_now() to authenticated;
revoke all on function public.backup_now() from public; grant execute on function public.backup_now() to service_role;

CREATE OR REPLACE FUNCTION public.claim_owner(p_code text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 if auth.uid() is null then return false; end if;
 if exists(select 1 from public.owners) then return false; end if;
 if not exists(select 1 from public.setup where code=p_code) then return false; end if;
 insert into public.owners(user_id) values(auth.uid());
 delete from public.setup;
 return true;
end $function$
;
revoke all on function public.claim_owner(p_code text) from public; grant execute on function public.claim_owner(p_code text) to authenticated;
revoke all on function public.claim_owner(p_code text) from public; grant execute on function public.claim_owner(p_code text) to service_role;

CREATE OR REPLACE FUNCTION public.confirm_order_wa(p_no text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  update public.orders set wa_sent_at=now()
   where id=(select id from public.orders where no=p_no and wa_sent_at is null and created_at>now()-interval '2 days' order by created_at desc limit 1);
  return found;
end $function$
;
revoke all on function public.confirm_order_wa(p_no text) from public; grant execute on function public.confirm_order_wa(p_no text) to anon;
revoke all on function public.confirm_order_wa(p_no text) from public; grant execute on function public.confirm_order_wa(p_no text) to authenticated;
revoke all on function public.confirm_order_wa(p_no text) from public; grant execute on function public.confirm_order_wa(p_no text) to public;
revoke all on function public.confirm_order_wa(p_no text) from public; grant execute on function public.confirm_order_wa(p_no text) to service_role;

CREATE OR REPLACE FUNCTION public.courier_action(p_order uuid, p_action text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.couriers%rowtype; d public.deliveries%rowtype; st text;
begin
 if not public.perm_on('repartidores') then raise exception 'FUNCION_DESACTIVADA'; end if;
 select * into c from public.couriers where auth_user=auth.uid() and active;
 if not found then raise exception 'SIN_PERMISO'; end if;
 select * into d from public.deliveries where order_id=p_order and courier_id=c.id for update;
 if not found then raise exception 'SIN_PERMISO'; end if;
 st:=case p_action when 'enroute' then 'en_camino' when 'done' then 'entregado' when 'notfound' then 'no_encontrada' when 'absent' then 'no_atendieron' else null end;
 if st is null then raise exception 'ACCION_INVALIDA'; end if;
 if d.status='entregado' then raise exception 'YA_ENTREGADO'; end if;
 update public.deliveries set status=st,updated_at=now(),done_at=case when st='entregado' then now() else done_at end where order_id=p_order;
 insert into public.delivery_events(order_id,courier_id,courier_name,action) values(p_order,c.id,c.name,p_action);
 if st='en_camino' then update public.orders set status='enviado' where id=p_order;
 elsif st='entregado' then update public.orders set status='completado' where id=p_order; end if;
 return true;
end $function$
;
revoke all on function public.courier_action(p_order uuid, p_action text) from public; grant execute on function public.courier_action(p_order uuid, p_action text) to authenticated;
revoke all on function public.courier_action(p_order uuid, p_action text) from public; grant execute on function public.courier_action(p_order uuid, p_action text) to service_role;

CREATE OR REPLACE FUNCTION public.create_courier(p_name text, p_phone text, p_user text, p_pass text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare uid uuid:=gen_random_uuid(); u text:=lower(trim(coalesce(p_user,''))); em text;
begin
 if public.my_role() not in ('creador','propietario') then raise exception 'SIN_PERMISO'; end if;
 if not public.perm_on('repartidores') then raise exception 'FUNCION_DESACTIVADA'; end if;
 if u !~ '^[a-z0-9._-]{3,30}$' then raise exception 'USUARIO_INVALIDO'; end if;
 if length(coalesce(p_pass,''))<6 or length(p_pass)>72 then raise exception 'CLAVE_CORTA'; end if;
 if length(trim(coalesce(p_name,''))) not between 1 and 80 then raise exception 'NOMBRE_INVALIDO'; end if;
 em:=u||'@repartidor.rogi';
 if exists(select 1 from public.couriers where username=u) or exists(select 1 from auth.users where email=em) then raise exception 'USUARIO_EXISTE'; end if;
 insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,confirmation_token,recovery_token,email_change_token_new,email_change,email_change_token_current,phone_change,phone_change_token,reauthentication_token)
 values('00000000-0000-0000-0000-000000000000',uid,'authenticated','authenticated',em,crypt(p_pass,gen_salt('bf')),now(),'{"provider":"email","providers":["email"]}'::jsonb,'{}'::jsonb,now(),now(),'','','','','','','','');
 insert into auth.identities(id,user_id,identity_data,provider,provider_id,last_sign_in_at,created_at,updated_at)
 values(gen_random_uuid(),uid,jsonb_build_object('sub',uid::text,'email',em,'email_verified',true,'phone_verified',false),'email',uid::text,now(),now(),now());
 insert into public.couriers(auth_user,name,phone,username) values(uid,trim(p_name),nullif(trim(coalesce(p_phone,'')),''),u);
 return true;
end $function$
;
revoke all on function public.create_courier(p_name text, p_phone text, p_user text, p_pass text) from public; grant execute on function public.create_courier(p_name text, p_phone text, p_user text, p_pass text) to authenticated;
revoke all on function public.create_courier(p_name text, p_phone text, p_user text, p_pass text) from public; grant execute on function public.create_courier(p_name text, p_phone text, p_user text, p_pass text) to service_role;

CREATE OR REPLACE FUNCTION public.delete_delivery(p_order uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 if not public.is_owner() then raise exception 'SIN_PERMISO'; end if;
 delete from public.delivery_events where order_id=p_order;
 delete from public.deliveries where order_id=p_order;
 return true;
end $function$
;
revoke all on function public.delete_delivery(p_order uuid) from public; grant execute on function public.delete_delivery(p_order uuid) to authenticated;
revoke all on function public.delete_delivery(p_order uuid) from public; grant execute on function public.delete_delivery(p_order uuid) to service_role;

CREATE OR REPLACE FUNCTION public.delete_order(p_order uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare o public.orders%rowtype;
begin
 if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
 select * into o from public.orders where id=p_order for update;
 if not found then return false; end if;
 if o.stock_applied then perform public.adjust_stock(o.items,1); end if;
 delete from public.orders where id=p_order;
 return true;
end $function$
;
revoke all on function public.delete_order(p_order uuid) from public; grant execute on function public.delete_order(p_order uuid) to authenticated;
revoke all on function public.delete_order(p_order uuid) from public; grant execute on function public.delete_order(p_order uuid) to service_role;

CREATE OR REPLACE FUNCTION public.delivery_log()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 if not public.is_owner() then return jsonb_build_object('deliveries','[]'::jsonb,'events','[]'::jsonb); end if;
 return jsonb_build_object(
  'deliveries',coalesce((select jsonb_agg(jsonb_build_object('order_id',order_id,'courier_id',courier_id,'courier_name',courier_name,'status',status,'ship_paid',ship_paid,'link_token',link_token,'assigned_at',assigned_at,'updated_at',updated_at,'done_at',done_at) order by assigned_at desc) from public.deliveries),'[]'::jsonb),
  'events',coalesce((select jsonb_agg(jsonb_build_object('order_id',order_id,'courier_id',courier_id,'courier_name',courier_name,'action',action,'at',at,'text',note) order by at) from public.delivery_events),'[]'::jsonb));
end $function$
;
revoke all on function public.delivery_log() from public; grant execute on function public.delivery_log() to authenticated;
revoke all on function public.delivery_log() from public; grant execute on function public.delivery_log() to service_role;

CREATE OR REPLACE FUNCTION public.drop_push_sub(p_endpoint text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  delete from public.push_subs where endpoint=p_endpoint and user_id=auth.uid();
  return true;
end $function$
;
revoke all on function public.drop_push_sub(p_endpoint text) from public; grant execute on function public.drop_push_sub(p_endpoint text) to authenticated;
revoke all on function public.drop_push_sub(p_endpoint text) from public; grant execute on function public.drop_push_sub(p_endpoint text) to service_role;

CREATE OR REPLACE FUNCTION public.enforce_product_limit()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if (select count(*) from public.products) >= coalesce((select product_limit from public.settings where id=1),29)
  then raise exception 'LIMITE_PRODUCTOS: se alcanzó el máximo habilitado para esta tienda'; end if;
  return new;
end $function$
;
revoke all on function public.enforce_product_limit() from public; grant execute on function public.enforce_product_limit() to anon;
revoke all on function public.enforce_product_limit() from public; grant execute on function public.enforce_product_limit() to authenticated;
revoke all on function public.enforce_product_limit() from public; grant execute on function public.enforce_product_limit() to public;
revoke all on function public.enforce_product_limit() from public; grant execute on function public.enforce_product_limit() to service_role;

CREATE OR REPLACE FUNCTION public.get_snap(p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists(select 1 from public.platform_admins where user_id=auth.uid()) then raise exception 'SIN_PERMISO'; end if;
  return (select data from public.backup_snaps where id=p_id);
end $function$
;
revoke all on function public.get_snap(p_id bigint) from public; grant execute on function public.get_snap(p_id bigint) to authenticated;
revoke all on function public.get_snap(p_id bigint) from public; grant execute on function public.get_snap(p_id bigint) to service_role;

CREATE OR REPLACE FUNCTION public.get_support()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.is_owner() then return jsonb_build_object('tel',''); end if;
  return jsonb_build_object('tel', coalesce((select value from public.platform_cfg where key='support_tel'),''));
end $function$
;
revoke all on function public.get_support() from public; grant execute on function public.get_support() to authenticated;
revoke all on function public.get_support() from public; grant execute on function public.get_support() to service_role;

CREATE OR REPLACE FUNCTION public.guard_invite_rol()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists(select 1 from public.platform_admins where user_id=auth.uid()) then new.rol:='invitado'; end if;
  return new;
end $function$
;
revoke all on function public.guard_invite_rol() from public; grant execute on function public.guard_invite_rol() to anon;
revoke all on function public.guard_invite_rol() from public; grant execute on function public.guard_invite_rol() to authenticated;
revoke all on function public.guard_invite_rol() from public; grant execute on function public.guard_invite_rol() to public;
revoke all on function public.guard_invite_rol() from public; grant execute on function public.guard_invite_rol() to service_role;

CREATE OR REPLACE FUNCTION public.guard_settings_admin()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if coalesce(current_setting('rogi.adm',true),'')<>'1' then
    new.product_limit:=old.product_limit; new.perms:=old.perms;
  end if;
  return new;
end $function$
;
revoke all on function public.guard_settings_admin() from public; grant execute on function public.guard_settings_admin() to anon;
revoke all on function public.guard_settings_admin() from public; grant execute on function public.guard_settings_admin() to authenticated;
revoke all on function public.guard_settings_admin() from public; grant execute on function public.guard_settings_admin() to public;
revoke all on function public.guard_settings_admin() from public; grant execute on function public.guard_settings_admin() to service_role;

CREATE OR REPLACE FUNCTION public.is_owner()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists(select 1 from public.owners where user_id=auth.uid()) or exists(select 1 from public.platform_admins where user_id=auth.uid()) $function$
;
revoke all on function public.is_owner() from public; grant execute on function public.is_owner() to anon;
revoke all on function public.is_owner() from public; grant execute on function public.is_owner() to authenticated;
revoke all on function public.is_owner() from public; grant execute on function public.is_owner() to public;
revoke all on function public.is_owner() from public; grant execute on function public.is_owner() to service_role;

CREATE OR REPLACE FUNCTION public.join_as_admin()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare em text := lower(auth.jwt()->>'email'); r text;
begin
 if auth.uid() is null or em is null then return false; end if;
 select rol into r from public.admin_invites where email=em;
 if not found then return false; end if;
 insert into public.owners(user_id,rol) values(auth.uid(),coalesce(r,'invitado')) on conflict do nothing;
 delete from public.admin_invites where email=em;
 return true;
end $function$
;
revoke all on function public.join_as_admin() from public; grant execute on function public.join_as_admin() to authenticated;
revoke all on function public.join_as_admin() from public; grant execute on function public.join_as_admin() to service_role;

CREATE OR REPLACE FUNCTION public.list_admins()
 RETURNS TABLE(user_id uuid, email text, role text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select o.user_id, u.email::text,
    case when coalesce(o.rol, case when (select x.user_id from public.owners x order by x.created_at,x.user_id limit 1)=o.user_id then 'dueno' else 'invitado' end)='dueno' then 'propietario' else 'invitado' end
  from public.owners o join auth.users u on u.id=o.user_id
  where public.is_owner()
    and (exists(select 1 from public.platform_admins pa where pa.user_id=auth.uid())
         or not exists(select 1 from public.platform_admins pb where pb.user_id=o.user_id)) $function$
;
revoke all on function public.list_admins() from public; grant execute on function public.list_admins() to authenticated;
revoke all on function public.list_admins() from public; grant execute on function public.list_admins() to service_role;

CREATE OR REPLACE FUNCTION public.list_couriers()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 if not public.is_owner() then raise exception 'SIN_PERMISO'; end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',name,'phone',phone,'user',username,'username',username,'active',active) order by created_at) from public.couriers),'[]'::jsonb);
end $function$
;
revoke all on function public.list_couriers() from public; grant execute on function public.list_couriers() to authenticated;
revoke all on function public.list_couriers() from public; grant execute on function public.list_couriers() to service_role;

CREATE OR REPLACE FUNCTION public.list_snaps()
 RETURNS TABLE(id bigint, taken_at timestamp with time zone, kind text, bytes integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists(select 1 from public.platform_admins where user_id=auth.uid()) then raise exception 'SIN_PERMISO'; end if;
  return query select b.id,b.taken_at,b.kind,pg_column_size(b.data) from public.backup_snaps b order by b.taken_at desc,b.id desc;
end $function$
;
revoke all on function public.list_snaps() from public; grant execute on function public.list_snaps() to authenticated;
revoke all on function public.list_snaps() from public; grant execute on function public.list_snaps() to service_role;

CREATE OR REPLACE FUNCTION public.log_notice(p_order uuid, p_text text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare d public.deliveries%rowtype;
begin
 if not public.is_owner() then raise exception 'SIN_PERMISO'; end if;
 if not public.perm_on('repartidores') then raise exception 'FUNCION_DESACTIVADA'; end if;
 select * into d from public.deliveries where order_id=p_order;
 if not found then raise exception 'SIN_REPARTO'; end if;
 insert into public.delivery_events(order_id,courier_id,courier_name,action,note) values(p_order,d.courier_id,d.courier_name,'notified',left(coalesce(p_text,''),2000));
 return true;
end $function$
;
revoke all on function public.log_notice(p_order uuid, p_text text) from public; grant execute on function public.log_notice(p_order uuid, p_text text) to authenticated;
revoke all on function public.log_notice(p_order uuid, p_text text) from public; grant execute on function public.log_notice(p_order uuid, p_text text) to service_role;

CREATE OR REPLACE FUNCTION public.log_order_event(p_order uuid, p_action text, p_detail text DEFAULT ''::text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.is_owner() then raise exception 'SIN_PERMISO'; end if;
  if p_action not in ('copied','printed','prep_wa','client_msg') then raise exception 'INVALIDO'; end if;
  if not exists(select 1 from public.orders where id=p_order) then return false; end if;
  insert into public.order_events(order_id,action,detail,actor) values(p_order,p_action,left(coalesce(p_detail,''),60),coalesce(auth.jwt()->>'email','Admin'));
  return true;
end $function$
;
revoke all on function public.log_order_event(p_order uuid, p_action text, p_detail text) from public; grant execute on function public.log_order_event(p_order uuid, p_action text, p_detail text) to authenticated;
revoke all on function public.log_order_event(p_order uuid, p_action text, p_detail text) from public; grant execute on function public.log_order_event(p_order uuid, p_action text, p_detail text) to service_role;

CREATE OR REPLACE FUNCTION public.my_deliveries()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.couriers%rowtype;
begin
 if not public.perm_on('repartidores') then raise exception 'FUNCION_DESACTIVADA'; end if;
 select * into c from public.couriers where auth_user=auth.uid() and active;
 if not found then raise exception 'SIN_PERMISO'; end if;
 return jsonb_build_object('name',c.name,'items',coalesce((
  select jsonb_agg(jsonb_build_object(
    'status',d.status,'ship_paid',d.ship_paid,'link_token',d.link_token,'done_at',d.done_at,
    'order',jsonb_build_object('id',o.id,'no',o.no,'status',o.status,'created_at',o.created_at,
       'customer',case when d.ship_paid and jsonb_exists(o.customer,'ship') and jsonb_typeof(o.customer->'ship')='object' then jsonb_set(o.customer,'{ship}',(o.customer->'ship')-'cost') else o.customer end,
       'items',coalesce((select jsonb_agg(i-'p') from jsonb_array_elements(o.items) i),'[]'::jsonb)),
    'events',coalesce((select jsonb_agg(jsonb_build_object('action',e.action,'at',e.at,'courier_name',e.courier_name) order by e.at) from public.delivery_events e where e.order_id=d.order_id and e.courier_id=c.id and e.action<>'notified'),'[]'::jsonb))
   order by d.assigned_at desc)
  from public.deliveries d join public.orders o on o.id=d.order_id
  where d.courier_id=c.id and (d.status<>'entregado' or d.done_at>now()-interval '30 days')),'[]'::jsonb));
end $function$
;
revoke all on function public.my_deliveries() from public; grant execute on function public.my_deliveries() to authenticated;
revoke all on function public.my_deliveries() from public; grant execute on function public.my_deliveries() to service_role;

CREATE OR REPLACE FUNCTION public.my_notices()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.my_role() not in ('creador','propietario') then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id',id,'action',action,'actor',actor,'actor_role',actor_role,'at',at,'read_at',read_at) order by at desc) from (select * from public.panel_notices where at>now()-interval '30 days' order by at desc limit 50) x),'[]'::jsonb);
end $function$
;
revoke all on function public.my_notices() from public; grant execute on function public.my_notices() to authenticated;
revoke all on function public.my_notices() from public; grant execute on function public.my_notices() to service_role;

CREATE OR REPLACE FUNCTION public.my_role()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when exists(select 1 from public.platform_admins where user_id=auth.uid()) then 'creador'
    when exists(select 1 from public.owners where user_id=auth.uid()) then
      case when coalesce((select o.rol from public.owners o where o.user_id=auth.uid()),
             case when (select user_id from public.owners order by created_at,user_id limit 1)=auth.uid() then 'dueno' else 'invitado' end)='dueno'
           then 'propietario' else 'invitado' end
    when exists(select 1 from public.couriers where auth_user=auth.uid() and active) then 'repartidor'
    else null end $function$
;
revoke all on function public.my_role() from public; grant execute on function public.my_role() to anon;
revoke all on function public.my_role() from public; grant execute on function public.my_role() to authenticated;
revoke all on function public.my_role() from public; grant execute on function public.my_role() to public;
revoke all on function public.my_role() from public; grant execute on function public.my_role() to service_role;

CREATE OR REPLACE FUNCTION public.order_log()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.is_owner() then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('order_id',order_id,'action',action,'detail',detail,'actor',actor,'at',at) order by at) from (select * from public.order_events where at>now()-interval '40 days' order by at desc limit 2000) x),'[]'::jsonb);
end $function$
;
revoke all on function public.order_log() from public; grant execute on function public.order_log() to authenticated;
revoke all on function public.order_log() from public; grant execute on function public.order_log() to service_role;

CREATE OR REPLACE FUNCTION public.perm_on(k text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v boolean;
begin
  v:=coalesce((select perms->>k from public.settings where id=1),'')<>'false';
  if not v then return false; end if;
  if k in ('repartidores','horario','contador') then return public.perm_on('envios');
  elsif k='mp' then return public.perm_on('pagos');
  elsif k='mensajes' then return public.perm_on('negocio'); end if;
  return true;
end $function$
;
revoke all on function public.perm_on(k text) from public; grant execute on function public.perm_on(k text) to anon;
revoke all on function public.perm_on(k text) from public; grant execute on function public.perm_on(k text) to authenticated;
revoke all on function public.perm_on(k text) from public; grant execute on function public.perm_on(k text) to public;
revoke all on function public.perm_on(k text) from public; grant execute on function public.perm_on(k text) to service_role;

CREATE OR REPLACE FUNCTION public.place_order(p_no text, p_pay text, p_customer jsonb, p_items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare it jsonb; pr public.products%rowtype; q int; col text; tt text; total numeric:=0; lines jsonb:='[]'::jsonb; have int; need int; mn numeric; v_no text;
begin
 if p_pay not in ('mp','transfer') then raise exception 'PEDIDO_INVALIDO'; end if;
 if p_pay='mp' and not public.perm_on('mp') then raise exception 'PEDIDO_INVALIDO'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>50 then raise exception 'PEDIDO_INVALIDO'; end if;
 if jsonb_typeof(p_customer)<>'object' or length(p_customer::text)>4000 then raise exception 'PEDIDO_INVALIDO'; end if;
 if not public.store_open() then raise exception 'TIENDA_CERRADA'; end if;
 if coalesce(p_customer->>'entrega','')='envio' and (not public.perm_on('envios') or coalesce((select biz->'ship'->>'delivery' from public.settings where id=1),'')='false') then raise exception 'ENVIOS_DESACTIVADOS'; end if;
 for it in select * from jsonb_array_elements(p_items) loop
  q:=(it->>'q')::int; col:=coalesce(it->>'c',''); tt:=coalesce(it->>'t','');
  if q is null or q<1 or q>100 then raise exception 'PEDIDO_INVALIDO'; end if;
  select * into pr from public.products where id=(it->>'id')::uuid and active;
  if not found then raise exception 'PRODUCTO_NO_DISPONIBLE'; end if;
  have:=null;
  if jsonb_array_length(pr.variants)>0 then
   select (x->>'s')::int into have from jsonb_array_elements(pr.variants) x where coalesce(x->>'c','')=col and coalesce(x->>'t','')=tt limit 1;
  else have:=pr.stock; end if;
  select coalesce(sum((y->>'q')::int),0) into need from jsonb_array_elements(p_items) y where y->>'id'=it->>'id' and coalesce(y->>'c','')=col and coalesce(y->>'t','')=tt;
  if have is null or have<need then raise exception 'SIN_STOCK: %',pr.name||case when col<>'' then ' ('||col||case when tt<>'' then ' · '||tt else '' end||')' else '' end; end if;
  total:=total+pr.price*q;
  lines:=lines||jsonb_build_array(jsonb_build_object('id',pr.id,'n',pr.name,'c',col,'t',tt,'q',q,'p',pr.price));
 end loop;
 select nullif(regexp_replace(coalesce(biz->>'minShip',''),'\D','','g'),'')::numeric into mn from public.settings where id=1;
 if coalesce(p_customer->>'entrega','')='envio' and coalesce(mn,0)>0 and total<mn then raise exception 'MINIMO_ENVIO'; end if;
 v_no:=nextval('public.orders_no_seq')::text;
 insert into public.orders(no,total,pay,customer,items) values(v_no,total,p_pay,p_customer,lines);
 return jsonb_build_object('ok',true,'total',total,'no',v_no);
end $function$
;
revoke all on function public.place_order(p_no text, p_pay text, p_customer jsonb, p_items jsonb) from public; grant execute on function public.place_order(p_no text, p_pay text, p_customer jsonb, p_items jsonb) to anon;
revoke all on function public.place_order(p_no text, p_pay text, p_customer jsonb, p_items jsonb) from public; grant execute on function public.place_order(p_no text, p_pay text, p_customer jsonb, p_items jsonb) to authenticated;
revoke all on function public.place_order(p_no text, p_pay text, p_customer jsonb, p_items jsonb) from public; grant execute on function public.place_order(p_no text, p_pay text, p_customer jsonb, p_items jsonb) to public;
revoke all on function public.place_order(p_no text, p_pay text, p_customer jsonb, p_items jsonb) from public; grant execute on function public.place_order(p_no text, p_pay text, p_customer jsonb, p_items jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.recent_purchases()
 RETURNS TABLE(n text, l text, p text, i text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
 select split_part(trim(o.customer->>'n'),' ',1), trim(o.customer->>'lo'), o.items->0->>'n',
  (select m->>'src' from public.products pr, jsonb_array_elements(pr.media) m where pr.id::text=o.items->0->>'id' and m->>'t'='i' limit 1)
 from public.orders o
 where o.pay_status='pagado' and coalesce(trim(o.customer->>'n'),'')<>'' and coalesce(trim(o.customer->>'lo'),'')<>''
 order by o.created_at desc limit 20 $function$
;
revoke all on function public.recent_purchases() from public; grant execute on function public.recent_purchases() to anon;
revoke all on function public.recent_purchases() from public; grant execute on function public.recent_purchases() to authenticated;
revoke all on function public.recent_purchases() from public; grant execute on function public.recent_purchases() to public;
revoke all on function public.recent_purchases() from public; grant execute on function public.recent_purchases() to service_role;

CREATE OR REPLACE FUNCTION public.remove_admin(p_user uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare me text := public.my_role();
begin
  if me not in ('creador','propietario') then return false; end if;
  if p_user=auth.uid() then return false; end if;
  if exists(select 1 from public.platform_admins where user_id=p_user) then return false; end if;
  if me='propietario' and coalesce((select o.rol from public.owners o where o.user_id=p_user),'invitado')='dueno' then return false; end if;
  if me='propietario' and (select user_id from public.owners order by created_at,user_id limit 1)=p_user then return false; end if;
  delete from public.owners where user_id=p_user;
  return true;
end $function$
;
revoke all on function public.remove_admin(p_user uuid) from public; grant execute on function public.remove_admin(p_user uuid) to authenticated;
revoke all on function public.remove_admin(p_user uuid) from public; grant execute on function public.remove_admin(p_user uuid) to service_role;

CREATE OR REPLACE FUNCTION public.revoke_courier(p_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare a uuid;
begin
 if public.my_role() not in ('creador','propietario') then raise exception 'SIN_PERMISO'; end if;
 select auth_user into a from public.couriers where id=p_id;
 delete from public.deliveries where courier_id=p_id and status<>'entregado';
 delete from public.couriers where id=p_id;
 if a is not null then delete from auth.users where id=a; end if;
 return true;
end $function$
;
revoke all on function public.revoke_courier(p_id uuid) from public; grant execute on function public.revoke_courier(p_id uuid) to authenticated;
revoke all on function public.revoke_courier(p_id uuid) from public; grant execute on function public.revoke_courier(p_id uuid) to service_role;

CREATE OR REPLACE FUNCTION public.save_push_sub(p_endpoint text, p_p256dh text, p_auth text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if coalesce(length(p_endpoint),0)<20 or length(p_endpoint)>1000 or coalesce(p_p256dh,'')='' or coalesce(p_auth,'')='' then raise exception 'DATOS_INVALIDOS'; end if;
  insert into public.push_subs(user_id,endpoint,p256dh,auth) values(auth.uid(),p_endpoint,p_p256dh,p_auth)
  on conflict (endpoint) do update set user_id=excluded.user_id,p256dh=excluded.p256dh,auth=excluded.auth;
  return true;
end $function$
;
revoke all on function public.save_push_sub(p_endpoint text, p_p256dh text, p_auth text) from public; grant execute on function public.save_push_sub(p_endpoint text, p_p256dh text, p_auth text) to authenticated;
revoke all on function public.save_push_sub(p_endpoint text, p_p256dh text, p_auth text) from public; grant execute on function public.save_push_sub(p_endpoint text, p_p256dh text, p_auth text) to service_role;

CREATE OR REPLACE FUNCTION public.set_admin_role(p_user uuid, p_rol text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists(select 1 from public.platform_admins where user_id=auth.uid()) then raise exception 'SIN_PERMISO'; end if;
  if p_rol not in ('dueno','invitado') then raise exception 'INVALIDO'; end if;
  if not exists(select 1 from public.owners where user_id=p_user) then return false; end if;
  update public.owners set rol=p_rol where user_id=p_user;
  return true;
end $function$
;
revoke all on function public.set_admin_role(p_user uuid, p_rol text) from public; grant execute on function public.set_admin_role(p_user uuid, p_rol text) to authenticated;
revoke all on function public.set_admin_role(p_user uuid, p_rol text) from public; grant execute on function public.set_admin_role(p_user uuid, p_rol text) to service_role;

CREATE OR REPLACE FUNCTION public.set_courier(p_id uuid, p_active boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 if public.my_role() not in ('creador','propietario') then raise exception 'SIN_PERMISO'; end if;
 update public.couriers set active=coalesce(p_active,false) where id=p_id;
 return true;
end $function$
;
revoke all on function public.set_courier(p_id uuid, p_active boolean) from public; grant execute on function public.set_courier(p_id uuid, p_active boolean) to authenticated;
revoke all on function public.set_courier(p_id uuid, p_active boolean) from public; grant execute on function public.set_courier(p_id uuid, p_active boolean) to service_role;

CREATE OR REPLACE FUNCTION public.set_invite_role(p_email text, p_rol text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists(select 1 from public.platform_admins where user_id=auth.uid()) then raise exception 'SIN_PERMISO'; end if;
  if p_rol not in ('dueno','invitado') then raise exception 'INVALIDO'; end if;
  update public.admin_invites set rol=p_rol where email=lower(p_email);
  return true;
end $function$
;
revoke all on function public.set_invite_role(p_email text, p_rol text) from public; grant execute on function public.set_invite_role(p_email text, p_rol text) to authenticated;
revoke all on function public.set_invite_role(p_email text, p_rol text) from public; grant execute on function public.set_invite_role(p_email text, p_rol text) to service_role;

CREATE OR REPLACE FUNCTION public.set_pay_status(p_order uuid, p_status text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare o public.orders%rowtype; it jsonb; pr public.products%rowtype; col text; tt text; have int; need int;
begin
 if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
 if p_status not in ('pendiente','pagado','no_pago') then raise exception 'ESTADO_INVALIDO'; end if;
 select * into o from public.orders where id=p_order for update;
 if not found then raise exception 'NO_ORDER'; end if;
 if p_status='pagado' and not o.stock_applied then
  for it in select * from jsonb_array_elements(o.items) loop
   if it->>'id' is null then continue; end if;
   select * into pr from public.products where id=(it->>'id')::uuid for update;
   if not found then continue; end if;
   col:=coalesce(it->>'c',''); tt:=coalesce(it->>'t',''); have:=null;
   if jsonb_array_length(pr.variants)>0 then
    select (x->>'s')::int into have from jsonb_array_elements(pr.variants) x where coalesce(x->>'c','')=col and coalesce(x->>'t','')=tt limit 1;
   else have:=pr.stock; end if;
   select coalesce(sum((y->>'q')::int),0) into need from jsonb_array_elements(o.items) y where y->>'id'=it->>'id' and coalesce(y->>'c','')=col and coalesce(y->>'t','')=tt;
   if have is null or have<need then raise exception 'SIN_STOCK: %',(it->>'n')||case when col<>'' then ' ('||col||case when tt<>'' then ' · '||tt else '' end||')' else '' end; end if;
  end loop;
  perform public.adjust_stock(o.items,-1);
  update public.orders set stock_applied=true,pay_status='pagado' where id=p_order;
 elsif p_status<>'pagado' and o.stock_applied then
  perform public.adjust_stock(o.items,1);
  update public.orders set stock_applied=false,pay_status=p_status where id=p_order;
 else
  update public.orders set pay_status=p_status where id=p_order;
 end if;
 return true;
end $function$
;
revoke all on function public.set_pay_status(p_order uuid, p_status text) from public; grant execute on function public.set_pay_status(p_order uuid, p_status text) to authenticated;
revoke all on function public.set_pay_status(p_order uuid, p_status text) from public; grant execute on function public.set_pay_status(p_order uuid, p_status text) to service_role;

CREATE OR REPLACE FUNCTION public.set_perms(p_perms jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare k text; v jsonb; clean jsonb:='{}'::jsonb;
begin
  if not exists(select 1 from public.platform_admins where user_id=auth.uid()) then raise exception 'SIN_PERMISO'; end if;
  if jsonb_typeof(p_perms)<>'object' then raise exception 'INVALIDO'; end if;
  for k,v in select * from jsonb_each(p_perms) loop
    if k in ('pedidos','stats','envios','repartidores','horario','contador','pagos','mp','negocio','mensajes','talles','diseno','admins','seguridad','soporte','seguimiento','legales','exportar','stockbajo','guia','postcompra','carrusel','banner','frases','cupos','productos_borrar','pedidos_borrar') and v='false'::jsonb then
      clean:=clean||jsonb_build_object(k,false); end if;
  end loop;
  perform set_config('rogi.adm','1',true);
  update public.settings set perms=clean where id=1;
  return true;
end $function$
;
revoke all on function public.set_perms(p_perms jsonb) from public; grant execute on function public.set_perms(p_perms jsonb) to authenticated;
revoke all on function public.set_perms(p_perms jsonb) from public; grant execute on function public.set_perms(p_perms jsonb) to service_role;

CREATE OR REPLACE FUNCTION public.set_product_limit(p_limit integer)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists(select 1 from public.platform_admins where user_id=auth.uid()) then raise exception 'SIN_PERMISO'; end if;
  if p_limit is null or p_limit<1 or p_limit>200 then raise exception 'LIMITE_INVALIDO: entre 1 y 200'; end if;
  perform set_config('rogi.adm','1',true);
  update public.settings set product_limit=p_limit where id=1;
  return true;
end $function$
;
revoke all on function public.set_product_limit(p_limit integer) from public; grant execute on function public.set_product_limit(p_limit integer) to authenticated;
revoke all on function public.set_product_limit(p_limit integer) from public; grant execute on function public.set_product_limit(p_limit integer) to service_role;

CREATE OR REPLACE FUNCTION public.set_ship_pay(p_order uuid, p_paid boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 if not public.is_owner() then raise exception 'SIN_PERMISO'; end if;
 update public.deliveries set ship_paid=coalesce(p_paid,false) where order_id=p_order;
 return true;
end $function$
;
revoke all on function public.set_ship_pay(p_order uuid, p_paid boolean) from public; grant execute on function public.set_ship_pay(p_order uuid, p_paid boolean) to authenticated;
revoke all on function public.set_ship_pay(p_order uuid, p_paid boolean) from public; grant execute on function public.set_ship_pay(p_order uuid, p_paid boolean) to service_role;

CREATE OR REPLACE FUNCTION public.set_store_mode(p_mode text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r text:=public.my_role(); em text:=coalesce(auth.jwt()->>'email','');
begin
  if r is null or r='repartidor' then raise exception 'SIN_PERMISO'; end if;
  if p_mode not in ('open','closed','auto') then raise exception 'INVALIDO'; end if;
  update public.settings set updated_at=now(), biz=jsonb_set(jsonb_set(jsonb_set(coalesce(biz,'{}'::jsonb),'{ship}',coalesce(biz->'ship','{}'::jsonb),true),'{ship,store}',coalesce(biz->'ship'->'store','{}'::jsonb),true),'{ship,store,mode}',to_jsonb(p_mode),true) where id=1;
  if r='invitado' then insert into public.panel_notices(action,actor,actor_role) values(p_mode,em,'Invitado'); end if;
  return true;
end $function$
;
revoke all on function public.set_store_mode(p_mode text) from public; grant execute on function public.set_store_mode(p_mode text) to authenticated;
revoke all on function public.set_store_mode(p_mode text) from public; grant execute on function public.set_store_mode(p_mode text) to service_role;

CREATE OR REPLACE FUNCTION public.set_support(p_tel text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists(select 1 from public.platform_admins where user_id=auth.uid()) then raise exception 'SIN_PERMISO'; end if;
  p_tel:=left(regexp_replace(coalesce(p_tel,''),'[^0-9+ ()-]','','g'),30);
  insert into public.platform_cfg(key,value) values('support_tel',p_tel) on conflict (key) do update set value=excluded.value;
  return true;
end $function$
;
revoke all on function public.set_support(p_tel text) from public; grant execute on function public.set_support(p_tel text) to authenticated;
revoke all on function public.set_support(p_tel text) from public; grant execute on function public.set_support(p_tel text) to service_role;

CREATE OR REPLACE FUNCTION public.store_open()
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s jsonb; m text; n timestamp:=now() at time zone 'America/Argentina/Buenos_Aires'; d jsonb;
begin
  if not public.perm_on('horario') then return true; end if;
  s:=(select biz->'ship'->'store' from public.settings where id=1);
  if s is null then return true; end if;
  m:=coalesce(s->>'mode','auto');
  if m='open' then return true; elsif m='closed' then return false; end if;
  d:=s->'days'->(extract(dow from n)::int)::text;
  if d is null then d:=s->'days'->(extract(dow from n)::int); end if;
  if d is null or coalesce(d->>'on','false')<>'true' then return false; end if;
  return n::time>=(d->>'from')::time and n::time<(d->>'to')::time;
end $function$
;
revoke all on function public.store_open() from public; grant execute on function public.store_open() to anon;
revoke all on function public.store_open() from public; grant execute on function public.store_open() to authenticated;
revoke all on function public.store_open() from public; grant execute on function public.store_open() to public;
revoke all on function public.store_open() from public; grant execute on function public.store_open() to service_role;

CREATE OR REPLACE FUNCTION public.sync_stock()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
 if jsonb_array_length(new.variants)>0 then
  new.stock:=coalesce((select sum(greatest((v->>'s')::int,0)) from jsonb_array_elements(new.variants) v),0);
 end if;
 return new;
end $function$
;
revoke all on function public.sync_stock() from public; grant execute on function public.sync_stock() to anon;
revoke all on function public.sync_stock() from public; grant execute on function public.sync_stock() to authenticated;
revoke all on function public.sync_stock() from public; grant execute on function public.sync_stock() to public;
revoke all on function public.sync_stock() from public; grant execute on function public.sync_stock() to service_role;

CREATE OR REPLACE FUNCTION public.sys_health()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare lb timestamptz; ka timestamptz; kas text; dbs bigint;
begin
  if not exists(select 1 from public.platform_admins where user_id=auth.uid()) then raise exception 'SIN_PERMISO'; end if;
  select max(taken_at) into lb from public.backup_snaps;
  begin
    select d.start_time, d.status into ka, kas from cron.job_run_details d join cron.job j on j.jobid=d.jobid where j.jobname='keepalive' order by d.start_time desc limit 1;
  exception when others then ka:=null; kas:=null; end;
  select pg_database_size(current_database()) into dbs;
  return jsonb_build_object('ok',true,'last_backup',lb,'keepalive_at',ka,'keepalive_status',kas,'db_bytes',dbs,'db_limit_bytes',524288000,
    'products',(select count(*) from public.products),'orders',(select count(*) from public.orders),'push_devices',(select count(*) from public.push_subs));
end $function$
;
revoke all on function public.sys_health() from public; grant execute on function public.sys_health() to authenticated;
revoke all on function public.sys_health() from public; grant execute on function public.sys_health() to service_role;

CREATE OR REPLACE FUNCTION public.take_snapshot(p_kind text DEFAULT 'auto'::text)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare i bigint;
begin
  insert into public.backup_snaps(kind,data) values(p_kind,public.backup_data()) returning id into i;
  delete from public.backup_snaps where id not in (select id from public.backup_snaps order by taken_at desc,id desc limit 14);
  return i;
end $function$
;
revoke all on function public.take_snapshot(p_kind text) from public; grant execute on function public.take_snapshot(p_kind text) to service_role;

CREATE OR REPLACE FUNCTION public.test_push()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare c record;
begin
  if auth.uid() is null or not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  select * into c from public.push_cfg where id=1;
  perform net.http_post(url:=c.url,
    headers:=jsonb_build_object('Content-Type','application/json','x-push-secret',c.secret),
    body:=jsonb_build_object('test',true,'user',auth.uid()));
  return (select count(*)>0 from public.push_subs where user_id=auth.uid());
end $function$
;
revoke all on function public.test_push() from public; grant execute on function public.test_push() to authenticated;
revoke all on function public.test_push() from public; grant execute on function public.test_push() to service_role;

CREATE OR REPLACE FUNCTION public.track_order(p_no text, p_tel4 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s record; r jsonb;
begin
  select perms, biz into s from public.settings where id=1;
  if coalesce(s.perms->>'seguimiento','')='false' or coalesce(s.biz->>'trackOn','')='false' then return null; end if;
  if coalesce(length(p_no),0)=0 or length(p_no)>12 or p_tel4 !~ '^[0-9]{4}$' then return null; end if;
  select jsonb_build_object('no',o.no,'status',o.status,'pay_status',o.pay_status,'created_at',o.created_at,'entrega',o.customer->>'entrega','ship',(select d.status from public.deliveries d where d.order_id=o.id limit 1)) into r
  from public.orders o where o.no=p_no and right(regexp_replace(coalesce(o.customer->>'te',''),'\D','','g'),4)=p_tel4 limit 1;
  return r;
end $function$
;
revoke all on function public.track_order(p_no text, p_tel4 text) from public; grant execute on function public.track_order(p_no text, p_tel4 text) to anon;
revoke all on function public.track_order(p_no text, p_tel4 text) from public; grant execute on function public.track_order(p_no text, p_tel4 text) to authenticated;
revoke all on function public.track_order(p_no text, p_tel4 text) from public; grant execute on function public.track_order(p_no text, p_tel4 text) to service_role;

CREATE OR REPLACE FUNCTION public.trg_order_events()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare em text:=coalesce(auth.jwt()->>'email','Sistema');
begin
  if new.status is distinct from old.status then insert into public.order_events(order_id,action,actor) values(new.id,'status:'||coalesce(new.status,''),em); end if;
  if new.pay_status is distinct from old.pay_status then insert into public.order_events(order_id,action,actor) values(new.id,'pay:'||coalesce(new.pay_status,''),em); end if;
  return new;
exception when others then return new;
end $function$
;
revoke all on function public.trg_order_events() from public; grant execute on function public.trg_order_events() to service_role;

CREATE OR REPLACE FUNCTION public.trg_push_notice()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare c record;
begin
  select * into c from public.push_cfg where id=1;
  if found then
    perform net.http_post(url:=c.url, headers:=jsonb_build_object('Content-Type','application/json','x-push-secret',c.secret),
      body:=jsonb_build_object('kind','store','action',new.action,'actor',new.actor,'role',new.actor_role));
  end if;
  return new;
exception when others then return new;
end $function$
;
revoke all on function public.trg_push_notice() from public; grant execute on function public.trg_push_notice() to service_role;

CREATE OR REPLACE FUNCTION public.trg_push_order()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare c record;
begin
  if old.wa_sent_at is null and new.wa_sent_at is not null then
    select * into c from public.push_cfg where id=1;
    if found then
      perform net.http_post(
        url:=c.url,
        headers:=jsonb_build_object('Content-Type','application/json','x-push-secret',c.secret),
        body:=jsonb_build_object('no',new.no,'total',new.total,'name',trim(coalesce(new.customer->>'n','')||' '||coalesce(new.customer->>'a','')))
      );
    end if;
  end if;
  return new;
exception when others then
  return new;
end $function$
;
revoke all on function public.trg_push_order() from public; grant execute on function public.trg_push_order() to service_role;
