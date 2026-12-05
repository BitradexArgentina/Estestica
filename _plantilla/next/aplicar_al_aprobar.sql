-- Aplicar en Supabase (estetica-tienda) cuando se apruebe la demo v3
-- bk_block: permite reservarle un turno a una clienta (servicio + datos) además de bloquear un horario
drop function if exists public.bk_block(timestamptz,timestamptz,text);
create or replace function public.bk_block(p_start timestamptz, p_end timestamptz, p_note text, p_product uuid default null, p_cust jsonb default null)
returns uuid language plpgsql security definer set search_path to 'public' as $$
declare i uuid; pr public.products%rowtype;
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if p_end<=p_start or p_end-p_start > interval '31 days' then raise exception 'RANGO_INVALIDO'; end if;
  if p_product is not null then select * into pr from public.products where id=p_product; end if;
  begin
    insert into public.bookings(product_id,service,starts_at,ends_at,status,pay_mode,price,customer,note)
    values(pr.id,coalesce(pr.name,'Horario bloqueado'),p_start,p_end,'bloqueado','bloqueo',coalesce(pr.price,0),
           case when jsonb_typeof(p_cust)='object' then jsonb_build_object('n',left(coalesce(p_cust->>'n',''),60),'te',left(coalesce(p_cust->>'te',''),20)) else '{}'::jsonb end,
           left(coalesce(p_note,''),200)) returning id into i;
  exception when exclusion_violation then raise exception 'TURNO_OCUPADO';
  end;
  return i;
end $$;
revoke all on function public.bk_block(timestamptz,timestamptz,text,uuid,jsonb) from public, anon;
grant execute on function public.bk_block(timestamptz,timestamptz,text,uuid,jsonb) to authenticated;


-- ===== v4: profesional por servicio (turnos independientes por profesional) =====
alter table public.products add column if not exists pro text not null default '';
alter table public.bookings add column if not exists pro text not null default '';
create or replace function public.bk_pk(t text) returns text language sql immutable as $$ select lower(regexp_replace(btrim(coalesce(t,'')),'\s+',' ','g')) $$;
-- clave de profesional: la de cada servicio al reservar; '*' = bloqueo de todo el studio
update public.bookings b set pro=public.bk_pk(p.pro) from public.products p where p.id=b.product_id and b.pro='';
alter table public.bookings drop constraint if exists bookings_no_overlap;
create or replace function public.bk_no_overlap() returns trigger language plpgsql as $$
begin
  if NEW.status in ('pendiente','reservado','bloqueado') then
    perform pg_advisory_xact_lock(7011);
    if exists(select 1 from public.bookings b where b.id<>NEW.id and b.status in ('pendiente','reservado','bloqueado')
        and tstzrange(b.starts_at,b.ends_at,'[)') && tstzrange(NEW.starts_at,NEW.ends_at,'[)')
        and (b.pro=NEW.pro or b.pro='*' or NEW.pro='*')) then
      raise exception 'turno ocupado' using errcode='23P01';
    end if;
  end if;
  return NEW;
end $$;
drop trigger if exists bookings_no_overlap_t on public.bookings;
create trigger bookings_no_overlap_t before insert or update of starts_at,ends_at,status,pro on public.bookings for each row execute function public.bk_no_overlap();
drop function if exists public.bk_busy(timestamptz,timestamptz);
create or replace function public.bk_busy(p_from timestamptz, p_to timestamptz)
returns table(s timestamptz, e timestamptz, pro text) language sql stable security definer set search_path to 'public' as $$
  select b.starts_at, b.ends_at, b.pro from public.bookings b
  where b.ends_at > p_from and b.starts_at < p_to and p_to - p_from <= interval '120 days'
    and (b.status in ('reservado','bloqueado')
      or (b.status='pendiente' and (coalesce(nullif(public.bk_cfg()->>'hold','')::numeric,24) <= 0
          or b.created_at >= now() - make_interval(mins => (coalesce(nullif(public.bk_cfg()->>'hold','')::numeric,24)*60)::int)))) $$;
grant execute on function public.bk_busy(timestamptz,timestamptz) to anon, authenticated;
drop function if exists public.bk_block(timestamptz,timestamptz,text,uuid,jsonb);
create or replace function public.bk_block(p_start timestamptz, p_end timestamptz, p_note text, p_product uuid default null, p_cust jsonb default null, p_pro text default '*')
returns uuid language plpgsql security definer set search_path to 'public' as $$
declare i uuid; pr public.products%rowtype; k text;
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if p_end<=p_start or p_end-p_start > interval '31 days' then raise exception 'RANGO_INVALIDO'; end if;
  if p_product is not null then select * into pr from public.products where id=p_product; end if;
  k := case when pr.id is not null then public.bk_pk(pr.pro) else coalesce(nullif(public.bk_pk(p_pro),''),'*') end;
  begin
    insert into public.bookings(product_id,service,starts_at,ends_at,status,pay_mode,price,customer,note,pro)
    values(pr.id,coalesce(pr.name,'Horario bloqueado'),p_start,p_end,'bloqueado','bloqueo',coalesce(pr.price,0),
           case when jsonb_typeof(p_cust)='object' then jsonb_build_object('n',left(coalesce(p_cust->>'n',''),60),'te',left(coalesce(p_cust->>'te',''),20)) else '{}'::jsonb end,
           left(coalesce(p_note,''),200),k) returning id into i;
  exception when exclusion_violation then raise exception 'TURNO_OCUPADO';
  end;
  return i;
end $$;
revoke all on function public.bk_block(timestamptz,timestamptz,text,uuid,jsonb,text) from public, anon;
grant execute on function public.bk_block(timestamptz,timestamptz,text,uuid,jsonb,text) to authenticated;
-- place_booking: guarda la profesional de cada servicio (se aplica con el mismo cuerpo vigente, agregando pro)
create or replace function public.place_booking(p_pay text, p_mode text, p_customer jsonb, p_items jsonb, p_vip text default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c jsonb := public.bk_cfg(); it jsonb; pr public.products%rowtype; s timestamptz; e timestamptz; dur int;
  pct numeric := least(100,greatest(0,coalesce(nullif(c->>'dep','')::numeric,30))); full_t numeric := 0; due_t numeric := 0; d numeric;
  lines jsonb := '[]'::jsonb; v_no text; oid uuid; vipname text; n int := 0;
begin
  if not public.perm_on('turnos') then raise exception 'TURNOS_DESACTIVADOS'; end if;
  if p_mode not in ('sena','total','vip') then raise exception 'ELEGI_PAGO'; end if;
  if p_mode='vip' then
    select name into vipname from public.vip_links where token=p_vip and active;
    if vipname is null then raise exception 'LINK_INVALIDO'; end if;
  end if;
  if p_mode<>'vip' and p_pay not in ('mp','transfer') then raise exception 'PEDIDO_INVALIDO'; end if;
  if p_pay='mp' and not public.perm_on('mp') then raise exception 'PEDIDO_INVALIDO'; end if;
  if p_mode='sena' and pct<=0 then raise exception 'ELEGI_PAGO'; end if;
  if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>10 then raise exception 'PEDIDO_INVALIDO'; end if;
  if jsonb_typeof(p_customer)<>'object' or length(p_customer::text)>4000 then raise exception 'PEDIDO_INVALIDO'; end if;
  if coalesce(p_customer->>'n','')='' or coalesce(p_customer->>'te','')='' then raise exception 'PEDIDO_INVALIDO'; end if;
  perform public.bk_expire();
  insert into public.orders(no,total,pay,customer,items) values('t'||left(replace(gen_random_uuid()::text,'-',''),12),0,case when p_mode='vip' then 'vip' else p_pay end,p_customer,'[]') returning id into oid;
  for it in select * from jsonb_array_elements(p_items) loop
    select * into pr from public.products where id=(it->>'id')::uuid and active;
    if not found then raise exception 'PRODUCTO_NO_DISPONIBLE'; end if;
    if pr.price<=0 then raise exception 'SIN_PRECIO: %',pr.name; end if;
    dur := greatest(5,coalesce(nullif(c->'dur'->>(pr.id::text),'')::int,60));
    s := (it->>'s')::timestamptz; e := s + make_interval(mins => dur);
    if not public.bk_slot_ok(s,e) then raise exception 'TURNO_NO_DISPONIBLE: %',pr.name; end if;
    d := case p_mode when 'total' then pr.price when 'sena' then ceil(pr.price*pct/100) else 0 end;
    begin
      insert into public.bookings(order_id,product_id,service,starts_at,ends_at,status,pay_mode,price,due,customer,vip,pro)
      values(oid,pr.id,pr.name,s,e,'pendiente',p_mode,pr.price,d,
             jsonb_build_object('n',trim(coalesce(p_customer->>'n','')||' '||coalesce(p_customer->>'a','')),'te',p_customer->>'te','em',p_customer->>'em'),
             case when p_mode='vip' then p_vip end, public.bk_pk(pr.pro));
    exception when exclusion_violation then raise exception 'TURNO_OCUPADO: %',pr.name;
    end;
    full_t := full_t + pr.price; due_t := due_t + d; n := n + 1;
    lines := lines || jsonb_build_array(jsonb_build_object('id',pr.id,'n',pr.name,'pro',pr.pro,'c','','t',to_char(s at time zone 'America/Argentina/Buenos_Aires','DD/MM HH24:MI'),'q',1,'p',pr.price,'s',s,'e',e));
  end loop;
  v_no := nextval('public.orders_no_seq')::text;
  update public.orders set no=v_no, total=due_t, items=lines,
    customer=p_customer||jsonb_build_object('bk',jsonb_build_object('mode',p_mode,'full',full_t,'due',due_t,'vip',vipname))
  where id=oid;
  if p_mode='vip' then update public.vip_links set uses=uses+1 where token=p_vip; end if;
  update public.orders set wa_sent_at=now() where id=oid;
  return jsonb_build_object('ok',true,'no',v_no,'full',full_t,'due',due_t,'hold',coalesce(nullif(c->>'hold','')::numeric,24));
end $$;

-- ===== v5: horario propio de cada profesional (settings.biz.bk.pro[clave] = {own:true, days:{...}}) =====
create or replace function public.bk_slot_ok(p_start timestamptz, p_end timestamptz, p_pro text default '') returns boolean
language plpgsql stable security definer set search_path to 'public' as $$
declare c jsonb := public.bk_cfg(); l timestamp := p_start at time zone 'America/Argentina/Buenos_Aires';
  le timestamp := p_end at time zone 'America/Argentina/Buenos_Aires'; d jsonb; days jsonb; px jsonb;
  st int := greatest(5,coalesce(nullif(c->>'step','')::int,30)); fr time; t2 time; mins int;
begin
  if p_start < now() + make_interval(mins => (coalesce(nullif(c->>'lead','')::numeric,2)*60)::int) then return false; end if;
  if p_start > now() + make_interval(days => coalesce(nullif(c->>'ahead','')::int,30)+1) then return false; end if;
  if le::date <> l::date then return false; end if;
  if c->'off' ? to_char(l::date,'YYYY-MM-DD') then return false; end if;
  days := c->'days';
  px := c->'pro'->coalesce(p_pro,'');
  if coalesce(p_pro,'') not in ('','*') and px is not null and coalesce(px->>'own','false')='true' and px->'days' is not null then days := px->'days'; end if;
  d := days->(extract(dow from l)::int::text);
  if d is null or coalesce(d->>'on','false')<>'true' then return false; end if;
  fr := (d->>'from')::time; t2 := (d->>'to')::time;
  if l::time < fr or le::time > t2 then return false; end if;
  mins := (extract(epoch from (l::time - fr))/60)::int;
  if mins % st <> 0 then return false; end if;
  return true;
end $$;
revoke all on function public.bk_slot_ok(timestamptz,timestamptz,text) from public, anon, authenticated;
drop function if exists public.bk_slot_ok(timestamptz,timestamptz);
-- en place_booking (versión v4 de arriba) cambiar la validación por la que mira la profesional:
--   if not public.bk_slot_ok(s,e,public.bk_pk(pr.pro)) then raise exception 'TURNO_NO_DISPONIBLE: %',pr.name; end if;

-- permisos del studio al aprobar: mensajes de pedidos y compra mínima apagados
begin; select set_config('rogi.adm','1',true);
update public.settings set perms = coalesce(perms,'{}'::jsonb) || '{"mensajes":false}'::jsonb where id=1;
commit;

-- ===== v6: cobro del resto en el studio =====
alter table public.bookings add column if not exists rest jsonb;
create or replace function public.bk_rest(p_id uuid, p_method text, p_amount numeric) returns boolean language plpgsql security definer set search_path to 'public' as $$
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if p_method not in ('efectivo','transferencia','mp','tarjeta') or p_amount is null or p_amount<0 then raise exception 'DATOS_INVALIDOS'; end if;
  update public.bookings set rest=jsonb_build_object('m',p_method,'a',p_amount,'at',now()) where id=p_id;
  return found;
end $$;
revoke all on function public.bk_rest(uuid,text,numeric) from public, anon;
grant execute on function public.bk_rest(uuid,text,numeric) to authenticated;

-- ===== v7: lista de espera, ficha de clientas, Academia =====
create table if not exists public.waitlist(id uuid primary key default gen_random_uuid(), name text not null, tel text not null, product_id uuid, service text not null default '', day date, slot text not null default 'cualquiera', status text not null default 'espera' check (status in ('espera','avisada','cerrada')), created_at timestamptz not null default now());
alter table public.waitlist enable row level security;
drop policy if exists wl_read on public.waitlist; create policy wl_read on public.waitlist for select to authenticated using (public.is_owner());
create table if not exists public.clients(tel text primary key, name text not null default '', data jsonb not null default '{}'::jsonb, photos jsonb not null default '[]'::jsonb, updated_at timestamptz not null default now());
alter table public.clients enable row level security;
drop policy if exists cli_read on public.clients; create policy cli_read on public.clients for select to authenticated using (public.is_owner());
create table if not exists public.aca_insc(id uuid primary key default gen_random_uuid(), course text not null, name text not null, tel text not null, email text not null default '', mode text not null check (mode in ('sena','total','aviso')), due numeric not null default 0, status text not null default 'pendiente' check (status in ('pendiente','confirmada','cancelada')), created_at timestamptz not null default now());
alter table public.aca_insc enable row level security;
drop policy if exists aca_read on public.aca_insc; create policy aca_read on public.aca_insc for select to authenticated using (public.is_owner());
grant select on public.waitlist, public.clients, public.aca_insc to authenticated;

create or replace function public.wl_add(p_name text, p_tel text, p_product uuid, p_day date, p_slot text) returns boolean language plpgsql security definer set search_path to 'public' as $$
declare pr public.products%rowtype;
begin
  if length(trim(coalesce(p_name,'')))<2 or length(regexp_replace(coalesce(p_tel,''),'\D','','g'))<8 then raise exception 'DATOS_INVALIDOS'; end if;
  if (select count(*) from public.waitlist where created_at>now()-interval '1 hour')>60 then raise exception 'DEMASIADOS'; end if;
  select * into pr from public.products where id=p_product;
  insert into public.waitlist(name,tel,product_id,service,day,slot) values(left(trim(p_name),60),left(p_tel,20),pr.id,coalesce(pr.name,''),p_day,case when p_slot in ('mañana','tarde','noche') then p_slot else 'cualquiera' end);
  return true;
end $$;
create or replace function public.wl_set(p_id uuid, p_status text) returns boolean language plpgsql security definer set search_path to 'public' as $$
begin if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if; update public.waitlist set status=p_status where id=p_id; return found; end $$;
create or replace function public.cli_save(p_tel text, p_name text, p_data jsonb, p_photos jsonb) returns boolean language plpgsql security definer set search_path to 'public' as $$
begin if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  insert into public.clients(tel,name,data,photos,updated_at) values(left(p_tel,20),left(coalesce(p_name,''),60),coalesce(p_data,'{}'),coalesce(p_photos,'[]'),now())
  on conflict (tel) do update set name=excluded.name,data=excluded.data,photos=excluded.photos,updated_at=now();
  return true; end $$;
create or replace function public.aca_join(p_course text, p_name text, p_tel text, p_email text, p_mode text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c jsonb; n int; due numeric;
begin
  select x into c from public.settings s, jsonb_array_elements(coalesce(s.biz->'aca'->'items','[]')) x where s.id=1 and x->>'id'=p_course;
  if c is null then raise exception 'CURSO_INEXISTENTE'; end if;
  if p_mode not in ('sena','total','aviso') or length(trim(coalesce(p_name,'')))<2 or length(regexp_replace(coalesce(p_tel,''),'\D','','g'))<8 then raise exception 'DATOS_INVALIDOS'; end if;
  if p_mode<>'aviso' then
    if coalesce(c->>'s','')<>'abierto' then raise exception 'NO_ABIERTO'; end if;
    perform pg_advisory_xact_lock(7012);
    select count(*) into n from public.aca_insc where course=p_course and mode<>'aviso' and status<>'cancelada';
    if coalesce(nullif(c->>'cup','')::int,0)>0 and n>=(c->>'cup')::int then raise exception 'SIN_CUPO'; end if;
  end if;
  due := case p_mode when 'total' then coalesce(nullif(c->>'pr','')::numeric,0) when 'sena' then ceil(coalesce(nullif(c->>'pr','')::numeric,0)*coalesce(nullif(c->>'dep','')::numeric,0)/100) else 0 end;
  insert into public.aca_insc(course,name,tel,email,mode,due) values(p_course,left(trim(p_name),60),left(p_tel,20),left(coalesce(p_email,''),80),p_mode,due);
  return jsonb_build_object('ok',true,'due',due);
end $$;
create or replace function public.aca_set(p_id uuid, p_status text) returns boolean language plpgsql security definer set search_path to 'public' as $$
begin if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if; update public.aca_insc set status=p_status where id=p_id; return found; end $$;
revoke all on function public.wl_set(uuid,text), public.cli_save(text,text,jsonb,jsonb), public.aca_set(uuid,text) from public, anon;
grant execute on function public.wl_add(text,text,uuid,date,text), public.aca_join(text,text,text,text,text) to anon, authenticated;
grant execute on function public.wl_set(uuid,text), public.cli_save(text,text,jsonb,jsonb), public.aca_set(uuid,text) to authenticated;
-- backup_data: sumar waitlist, clients y aca_insc (mismo formato que bookings)
