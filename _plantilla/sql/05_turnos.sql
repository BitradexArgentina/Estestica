-- ===== Turnos (estética): agenda, seña y clientas frecuentes =====
-- La configuración vive en settings.biz->'bk':
--   step (min entre turnos), dep (% de seña), hold (horas que se guarda un turno sin pago),
--   lead (horas mínimas de anticipación), ahead (días visibles), days {"0".."6": {on,from,to}},
--   off ["AAAA-MM-DD"...], dur {"<id servicio>": minutos}

-- pedidos de turnos: total puede ser 0 (clienta frecuente) y pago 'vip'
alter table public.orders drop constraint if exists orders_total_check;
alter table public.orders add constraint orders_total_check check (total >= 0);
alter table public.orders drop constraint if exists orders_pay_check;
alter table public.orders add constraint orders_pay_check check (pay = any (array['mp','transfer','vip']));
alter table public.products drop constraint if exists products_price_check;
alter table public.products add constraint products_price_check check (price >= 0);

create table if not exists public.bookings(
  id uuid primary key default gen_random_uuid(),
  order_id uuid references public.orders(id) on delete cascade,
  product_id uuid,
  service text not null default '',
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  status text not null default 'pendiente' check (status in ('pendiente','reservado','completado','cancelado','vencido','bloqueado')),
  pay_mode text not null default 'sena' check (pay_mode in ('sena','total','vip','bloqueo')),
  price numeric not null default 0,
  due numeric not null default 0,
  customer jsonb not null default '{}'::jsonb,
  vip text,
  note text not null default '',
  created_at timestamptz not null default now(),
  confirmed_at timestamptz,
  check (ends_at > starts_at)
);
-- nadie puede ocupar un horario que se superpone con otro turno activo (lo garantiza la base)
alter table public.bookings drop constraint if exists bookings_no_overlap;
alter table public.bookings add constraint bookings_no_overlap
  exclude using gist (tstzrange(starts_at, ends_at, '[)') with &&)
  where (status in ('pendiente','reservado','bloqueado'));
create index if not exists bookings_starts on public.bookings(starts_at);
alter table public.bookings enable row level security;
drop policy if exists bookings_read on public.bookings;
create policy bookings_read on public.bookings for select to authenticated using (public.is_owner());

create table if not exists public.vip_links(
  token text primary key,
  name text not null,
  active boolean not null default true,
  uses int not null default 0,
  created_at timestamptz not null default now()
);
alter table public.vip_links enable row level security;
drop policy if exists vip_read on public.vip_links;
create policy vip_read on public.vip_links for select to authenticated using (public.is_owner());

create or replace function public.bk_cfg() returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce((select biz->'bk' from public.settings where id=1),'{}'::jsonb) $$;

-- libera turnos sin pago que pasaron el tiempo de espera
create or replace function public.bk_expire() returns int language plpgsql security definer set search_path to 'public' as $$
declare h numeric := coalesce(nullif(public.bk_cfg()->>'hold','')::numeric,24); n int;
begin
  if h <= 0 then return 0; end if;
  update public.bookings set status='vencido' where status='pendiente' and created_at < now() - make_interval(mins => (h*60)::int);
  get diagnostics n = row_count; return n;
end $$;

-- horarios ocupados (sin datos personales), para la tienda
create or replace function public.bk_busy(p_from timestamptz, p_to timestamptz)
returns table(s timestamptz, e timestamptz) language sql stable security definer set search_path to 'public' as $$
  select b.starts_at, b.ends_at from public.bookings b
  where b.ends_at > p_from and b.starts_at < p_to and p_to - p_from <= interval '120 days'
    and (b.status in ('reservado','bloqueado')
      or (b.status='pendiente' and (coalesce(nullif(public.bk_cfg()->>'hold','')::numeric,24) <= 0
          or b.created_at >= now() - make_interval(mins => (coalesce(nullif(public.bk_cfg()->>'hold','')::numeric,24)*60)::int)))) $$;

create or replace function public.vip_check(p_token text) returns text language sql stable security definer set search_path to 'public' as $$
  select name from public.vip_links where token=p_token and active and length(coalesce(p_token,''))>=10 $$;

-- valida que un turno respete la agenda configurada
create or replace function public.bk_slot_ok(p_start timestamptz, p_end timestamptz) returns boolean
language plpgsql stable security definer set search_path to 'public' as $$
declare c jsonb := public.bk_cfg(); l timestamp := p_start at time zone 'America/Argentina/Buenos_Aires';
  le timestamp := p_end at time zone 'America/Argentina/Buenos_Aires'; d jsonb; st int := greatest(5,coalesce(nullif(c->>'step','')::int,30));
  fr time; t2 time; mins int;
begin
  if p_start < now() + make_interval(mins => (coalesce(nullif(c->>'lead','')::numeric,2)*60)::int) then return false; end if;
  if p_start > now() + make_interval(days => coalesce(nullif(c->>'ahead','')::int,30)+1) then return false; end if;
  if le::date <> l::date then return false; end if;
  if c->'off' ? to_char(l::date,'YYYY-MM-DD') then return false; end if;
  d := c->'days'->(extract(dow from l)::int::text);
  if d is null or coalesce(d->>'on','false')<>'true' then return false; end if;
  fr := (d->>'from')::time; t2 := (d->>'to')::time;
  if l::time < fr or le::time > t2 then return false; end if;
  mins := (extract(epoch from (l::time - fr))/60)::int;
  if mins % st <> 0 then return false; end if;
  return true;
end $$;

-- reserva de la clienta: crea el pedido y los turnos en una sola operación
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
      insert into public.bookings(order_id,product_id,service,starts_at,ends_at,status,pay_mode,price,due,customer,vip)
      values(oid,pr.id,pr.name,s,e,'pendiente',p_mode,pr.price,d,
             jsonb_build_object('n',trim(coalesce(p_customer->>'n','')||' '||coalesce(p_customer->>'a','')),'te',p_customer->>'te','em',p_customer->>'em'),
             case when p_mode='vip' then p_vip end);
    exception when exclusion_violation then raise exception 'TURNO_OCUPADO: %',pr.name;
    end;
    full_t := full_t + pr.price; due_t := due_t + d; n := n + 1;
    lines := lines || jsonb_build_array(jsonb_build_object('id',pr.id,'n',pr.name,'c','','t',to_char(s at time zone 'America/Argentina/Buenos_Aires','DD/MM HH24:MI'),'q',1,'p',pr.price,'s',s,'e',e));
  end loop;
  v_no := nextval('public.orders_no_seq')::text;
  update public.orders set no=v_no, total=due_t, items=lines,
    customer=p_customer||jsonb_build_object('bk',jsonb_build_object('mode',p_mode,'full',full_t,'due',due_t,'vip',vipname))
  where id=oid;
  if p_mode='vip' then update public.vip_links set uses=uses+1 where token=p_vip; end if;
  update public.orders set wa_sent_at=now() where id=oid; -- dispara el aviso push a la dueña
  return jsonb_build_object('ok',true,'no',v_no,'full',full_t,'due',due_t,'hold',coalesce(nullif(c->>'hold','')::numeric,24));
end $$;

-- panel: cambiar estado de un turno
create or replace function public.bk_set(p_id uuid, p_status text) returns boolean language plpgsql security definer set search_path to 'public' as $$
declare b public.bookings%rowtype;
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if p_status not in ('pendiente','reservado','completado','cancelado') then raise exception 'ESTADO_INVALIDO'; end if;
  select * into b from public.bookings where id=p_id for update;
  if not found then return false; end if;
  begin
    update public.bookings set status=p_status, confirmed_at=case when p_status='reservado' then now() else confirmed_at end where id=p_id;
  exception when exclusion_violation then raise exception 'TURNO_OCUPADO';
  end;
  if b.order_id is not null then
    if p_status in ('reservado','completado') and not exists(select 1 from public.bookings where order_id=b.order_id and status in ('pendiente','vencido')) then
      update public.orders set pay_status='pagado', status=case when p_status='completado' then 'completado' else status end where id=b.order_id and pay_status<>'pagado';
    elsif p_status='cancelado' and not exists(select 1 from public.bookings where order_id=b.order_id and status not in ('cancelado','vencido')) then
      update public.orders set pay_status='no_pago' where id=b.order_id and pay_status='pendiente';
    end if;
  end if;
  return true;
end $$;

-- panel: bloquear un horario (vacaciones, trámite, etc.)
create or replace function public.bk_block(p_start timestamptz, p_end timestamptz, p_note text) returns uuid language plpgsql security definer set search_path to 'public' as $$
declare i uuid;
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if p_end<=p_start or p_end-p_start > interval '31 days' then raise exception 'RANGO_INVALIDO'; end if;
  begin
    insert into public.bookings(service,starts_at,ends_at,status,pay_mode,note) values('Horario bloqueado',p_start,p_end,'bloqueado','bloqueo',left(coalesce(p_note,''),200)) returning id into i;
  exception when exclusion_violation then raise exception 'TURNO_OCUPADO';
  end;
  return i;
end $$;

create or replace function public.vip_create(p_name text) returns text language plpgsql security definer set search_path to 'public' as $$
declare t text := translate(encode(extensions.gen_random_bytes(12),'base64'),'/+=','xz');
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if length(trim(coalesce(p_name,'')))<1 then raise exception 'FALTA_NOMBRE'; end if;
  insert into public.vip_links(token,name) values(t,left(trim(p_name),60));
  return t;
end $$;

create or replace function public.vip_set(p_token text, p_active boolean) returns boolean language plpgsql security definer set search_path to 'public' as $$
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if p_active is null then delete from public.vip_links where token=p_token;
  else update public.vip_links set active=p_active where token=p_token; end if;
  return found;
end $$;

-- el permiso 'turnos' depende de 'carrito'
create or replace function public.perm_on(k text) returns boolean language plpgsql stable security definer set search_path to 'public' as $$
declare v boolean;
begin
  v:=coalesce((select perms->>k from public.settings where id=1),'')<>'false';
  if not v then return false; end if;
  if k in ('repartidores','horario','contador') then return public.perm_on('envios');
  elsif k='mp' then return public.perm_on('pagos');
  elsif k='mensajes' then return public.perm_on('negocio');
  elsif k='turnos' then return public.perm_on('carrito'); end if;
  return true;
end $$;

-- copia de seguridad: incluye turnos y links
create or replace function public.backup_data() returns jsonb language sql stable security definer set search_path to 'public' as $$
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
    'bookings',coalesce((select jsonb_agg(to_jsonb(t)) from public.bookings t),'[]'),
    'vip_links',coalesce((select jsonb_agg(to_jsonb(t)) from public.vip_links t),'[]'),
    'admins',coalesce((select jsonb_agg(jsonb_build_object('email',u.email,'rol',o.rol,'since',o.created_at)) from public.owners o join auth.users u on u.id=o.user_id),'[]')
  ) $$;

revoke all on function public.bk_expire(), public.bk_slot_ok(timestamptz,timestamptz), public.bk_cfg() from public, anon, authenticated;
grant execute on function public.bk_busy(timestamptz,timestamptz), public.vip_check(text), public.place_booking(text,text,jsonb,jsonb,text) to anon, authenticated;
grant execute on function public.bk_set(uuid,text), public.bk_block(timestamptz,timestamptz,text), public.vip_create(text), public.vip_set(text,boolean) to authenticated;
grant select on public.bookings, public.vip_links to authenticated;

-- aviso push: si el pedido es una reserva, manda «Nueva reserva» con día y horario
create or replace function public.trg_push_order() returns trigger language plpgsql security definer set search_path to 'public','extensions' as $$
declare c record; bk jsonb := new.customer->'bk'; w text;
begin
  if old.wa_sent_at is null and new.wa_sent_at is not null then
    select * into c from public.push_cfg where id=1;
    if found then
      if bk is not null then
        select string_agg(to_char(b.starts_at at time zone 'America/Argentina/Buenos_Aires','DD/MM HH24:MI'),', ' order by b.starts_at) into w from public.bookings b where b.order_id=new.id;
        perform net.http_post(url:=c.url,
          headers:=jsonb_build_object('Content-Type','application/json','x-push-secret',c.secret),
          body:=jsonb_build_object('kind','turno','no',new.no,'total',new.total,'mode',bk->>'mode','when',w,
                 'name',trim(coalesce(new.customer->>'n','')||' '||coalesce(new.customer->>'a',''))));
      else
        perform net.http_post(url:=c.url,
          headers:=jsonb_build_object('Content-Type','application/json','x-push-secret',c.secret),
          body:=jsonb_build_object('no',new.no,'total',new.total,'name',trim(coalesce(new.customer->>'n','')||' '||coalesce(new.customer->>'a',''))));
      end if;
    end if;
  end if;
  return new;
exception when others then
  return new;
end $$;
-- la función notify-order tiene que tener la rama b.kind === "turno" (título «Nueva reserva»)
