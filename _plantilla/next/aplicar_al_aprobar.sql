-- PENDIENTE (demo v9.49) — protección de agenda (límite de reservas sin pagar) + academia: montos acotados (sin DROP):
create or replace function public.bk_lim(p_customer jsonb, p_n int) returns void language plpgsql security definer set search_path to 'public' as $f$
declare c jsonb := public.bk_cfg(); t10 text; po int; pt int; ph int;
begin
  t10 := right(regexp_replace(coalesce(p_customer->>'te',''),'\D','','g'),10);
  if length(t10)<6 then raise exception 'PEDIDO_INVALIDO'; end if;
  perform pg_advisory_xact_lock(7013);
  select count(distinct b.order_id), count(*) into po, pt from public.bookings b
   where b.status='pendiente' and b.pay_mode in ('sena','total') and b.created_at > now()-interval '3 days'
     and right(regexp_replace(coalesce(b.customer->>'te',''),'\D','','g'),10)=t10 and public.bk_live(b);
  if po >= coalesce(nullif(c->>'maxp','')::int,2) or pt + coalesce(p_n,1) > coalesce(nullif(c->>'maxt','')::int,4) then raise exception 'LIMITE_PENDIENTES'; end if;
  select count(*) into ph from public.bookings b where b.pay_mode in ('sena','total') and b.created_at > now()-interval '1 hour';
  if ph + coalesce(p_n,1) > coalesce(nullif(c->>'maxh','')::int,30) then raise exception 'DEMASIADOS'; end if;
end $f$;
revoke all on function public.bk_lim(jsonb,int) from public, anon, authenticated;
create or replace function public.aca_amt(v jsonb, mx numeric) returns jsonb language sql immutable as $f$
  select case when mx is null or mx<=0 then v when jsonb_typeof(v)='number' then to_jsonb(least(greatest((v#>>'{}')::numeric,0),mx))
              when (v#>>'{}') ~ '^[0-9]+(\.[0-9]+)?$' then to_jsonb(least((v#>>'{}')::numeric,mx)) else to_jsonb(0) end $f$;
do $do$ declare d text;
begin
  d := pg_get_functiondef('public.place_booking(text,text,jsonb,jsonb,text,text,text)'::regprocedure);
  if position('bk_lim' in d)=0 then
    d := replace(d, 'perform public.bk_expire();', 'if p_mode in (''sena'',''total'') then perform public.bk_lim(p_customer, jsonb_array_length(p_items)); end if;
  perform public.bk_expire();');
    execute d;
  end if;
  d := pg_get_functiondef('public.academia_sync(uuid,text,jsonb)'::regprocedure);
  if position('aca_amt' in d)=0 then
    d := replace(d, 'end loop;', 'end loop;
  if cs ? ''amt'' then cs := cs || jsonb_build_object(''amt'', public.aca_amt(cs->''amt'', nullif(cur.data->>''price'','''')::numeric)); end if;
  if cs ? ''pamt'' then cs := cs || jsonb_build_object(''pamt'', public.aca_amt(cs->''pamt'', nullif(cur.data->>''price'','''')::numeric)); end if;');
    execute d;
  end if;
end $do$;
-- FIN PENDIENTE v9.49

-- APLICADO EN LA REAL el 2026-12-07 23:00 (migración studio_v940_v948_aprobado_0712)
-- (era PENDIENTE demo v9.48) — gift cards: quién descontó + saldo y movimientos para quien la recibe (sin DROP):
create or replace function public.gc_use(p_code text, p_amount numeric, p_note text default ''::text)
 returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare g public.gift_cards%rowtype; n numeric := round(coalesce(p_amount,0)); w text;
begin if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  select * into g from public.gift_cards where code=upper(trim(p_code)) for update;
  if not found then raise exception 'NO_EXISTE'; end if;
  if g.status<>'activa' then raise exception 'NO_ACTIVA'; end if;
  if g.expires_at is not null and g.expires_at<now() then raise exception 'VENCIDA'; end if;
  if n<=0 or n>g.balance then raise exception 'SALDO_INSUFICIENTE'; end if;
  select nullif(btrim(name),'') into w from public.panel_who where user_id=auth.uid();
  update public.gift_cards set balance=balance-n, uses=uses||jsonb_build_array(jsonb_build_object('a',n,'note',left(coalesce(p_note,''),80),'at',now(),'who',coalesce(w,'El studio'))) where id=g.id returning * into g;
  return jsonb_build_object('balance',g.balance); end $function$;
create or replace function public.gc_movs(p_code text)
 returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select jsonb_build_object('code',g.code,'kind',g.kind,'svc',g.svc,'amount',g.amount,'balance',g.balance,'para',g.para,'expires_at',g.expires_at,
    'status',case when g.status='activa' and g.expires_at is not null and g.expires_at<now() then 'vencida' else g.status end,
    'uses',coalesce((select jsonb_agg(jsonb_build_object('a',(u->>'a')::numeric,'at',u->'at','note',coalesce(u->>'note',''),'no',u->'no',
        'who',coalesce(nullif(u->>'who',''),case when u ? 'no' then 'Reserva online' when (u->>'a')::numeric<0 then 'Devolución automática' else 'El studio' end))
        order by u->>'at') from jsonb_array_elements(coalesce(g.uses,'[]'::jsonb)) u),'[]'::jsonb))
  from public.gift_cards g where g.code=upper(trim(p_code)) and g.status<>'pendiente' $function$;
revoke all on function public.gc_movs(text) from public;
grant execute on function public.gc_movs(text) to anon, authenticated;
-- FIN PENDIENTE v9.48

-- APLICADO EN LA REAL el 2026-12-07 23:00 (misma migración)
-- (era PENDIENTE demo v9.40) (sin DROP):
-- mensajes de WhatsApp ya enviados a cada clienta (para avisar antes de repetir uno)
create table if not exists public.wa_log(k text primary key, at timestamptz not null default now(), who text);
alter table public.wa_log enable row level security;
revoke all on public.wa_log from public, anon, authenticated;
create or replace function public.wa_mark(p_k text) returns boolean language plpgsql security definer set search_path to 'public' as $f$
declare w text;
begin
  if auth.uid() is null or not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if coalesce(p_k,'') !~ '^[0-9]{8,15}\.[0-9a-z]{1,10}$' then return false; end if;
  select name into w from public.panel_who where user_id=auth.uid();
  insert into public.wa_log(k,at,who) values(p_k,now(),w) on conflict (k) do update set at=now(), who=excluded.who;
  return true;
end $f$;
create or replace function public.wa_list(p_days int default 45) returns table(k text, at timestamptz, who text) language plpgsql stable security definer set search_path to 'public' as $f$
begin
  if auth.uid() is null or not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  return query select l.k, l.at, l.who from public.wa_log l where l.at > now()-make_interval(days=>least(greatest(coalesce(p_days,45),1),60));
end $f$;
revoke all on function public.wa_mark(text), public.wa_list(int) from public, anon;
grant execute on function public.wa_mark(text), public.wa_list(int) to authenticated;
-- FIN PENDIENTE v9.40

-- APLICADO EN LA REAL el 2026-12-07 09:10 (migración studio_v931_v939_aprobado_0712 + notify-order v5). Todo el bloque de abajo ya está aplicado.
-- (era PENDIENTE demo v9.31 + v9.32 + v9.33 + v9.37)
-- ===== v9.37: tarjeta «Turno confirmado» en el link del turno (bk_my devuelve los datos de la tarjeta) =====
create or replace function public.bk_my(p_tok text)
 returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select jsonb_build_object('service',b.service,'product_id',b.product_id,'starts_at',b.starts_at,'ends_at',b.ends_at,'status',b.status,'pro',coalesce(p.pro,''),
    'pay_mode',b.pay_mode,'due',b.due,'price',b.price,'moved',b.moved_at is not null,'moves',b.moves,'self',case when public.perm_on('turnos') then public.bk_self() else '{"on":false}'::jsonb end,
    'cn',trim(coalesce(b.customer->>'n','')||' '||coalesce(b.customer->>'a','')),'te',coalesce(b.customer->>'te',''),'no',coalesce(o.no::text,''),'opay',coalesce(o.pay,''),'rest',b.rest,'gca',coalesce(b.gca,0),
    'fid',case when public.perm_on('fid') and coalesce((st.biz->'mods'->>'fid')::boolean,false) then jsonb_build_object(
        'n',coalesce(nullif(st.biz->'bk'->'fid'->>'n','')::int,5),'txt',coalesce(st.biz->'bk'->'fid'->>'txt','20% de descuento en este turno'),
        'c',(select count(*) from public.bookings x where right(regexp_replace(coalesce(x.customer->>'te',''),'\D','','g'),10)=right(regexp_replace(coalesce(b.customer->>'te',''),'\D','','g'),10)
              and x.id<>b.id and (x.status='completado' or (x.status='reservado' and x.ends_at<=now())))) end)
  from public.bookings b left join public.products p on p.id=b.product_id left join public.orders o on o.id=b.order_id cross join lateral (select biz from public.settings where id=1) st
  where b.mtok=upper(trim(p_tok)) and length(trim(p_tok))>=8 $function$;

-- ===== v9.31: anticipación por servicio + aviso de gift card al enviar el comprobante =====
create or replace function public.bk_leadp(p uuid) returns numeric language sql stable security definer set search_path to 'public' as $f$
  select case when (public.bk_cfg()->'leadp'->>(p::text)) ~ '^\d+(\.\d+)?$' then (public.bk_cfg()->'leadp'->>(p::text))::numeric end $f$;
revoke all on function public.bk_leadp(uuid) from public, anon, authenticated;
create or replace function public.bk_slot_ok5(p_start timestamptz, p_end timestamptz, p_pro text, p_lead numeric, p_step int)
 returns boolean language plpgsql stable security definer set search_path to 'public' as $function$
declare c jsonb := public.bk_cfg(); l timestamp := p_start at time zone 'America/Argentina/Buenos_Aires';
  le timestamp := p_end at time zone 'America/Argentina/Buenos_Aires'; d jsonb; days jsonb; px jsonb;
  st int := greatest(5,coalesce(p_step,nullif(c->>'step','')::int,30)); fr time; t2 time; mins int;
begin
  if p_start < now() + make_interval(mins => (coalesce(p_lead, nullif(c->>'lead','')::numeric, 2)*60)::int) then return false; end if;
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
end $function$;
revoke all on function public.bk_slot_ok5(timestamptz,timestamptz,text,numeric,int) from public, anon, authenticated;
-- la versión de 3 datos sigue existiendo y usa la nueva (sin borrar nada)
create or replace function public.bk_slot_ok(p_start timestamptz, p_end timestamptz, p_pro text default '') returns boolean language sql stable security definer set search_path to 'public' as $f$ select public.bk_slot_ok5(p_start,p_end,p_pro,null,null) $f$;
create or replace function public.bk_stepp(p uuid) returns int language sql stable security definer set search_path to 'public' as $f$
  select case when (public.bk_cfg()->'stepp'->>(p::text)) ~ '^\d+$' and (public.bk_cfg()->'stepp'->>(p::text))::int>=5 then (public.bk_cfg()->'stepp'->>(p::text))::int end $f$;
revoke all on function public.bk_stepp(uuid) from public, anon, authenticated;
do $t$
declare d text; n text;
begin
  d := pg_get_functiondef('public.place_booking'::regproc);
  n := replace(d, 'public.bk_slot_ok(s,e,public.bk_pk(pr.pro))', 'public.bk_slot_ok5(s,e,public.bk_pk(pr.pro),public.bk_leadp(pr.id),public.bk_stepp(pr.id))');
  if n = d then raise exception 'NO_ENCONTRADO place_booking'; end if; execute n;
  d := pg_get_functiondef('public.bk_move_my'::regproc);
  n := replace(d, 'public.bk_slot_ok(p_start,e,b.pro)', 'public.bk_slot_ok5(p_start,e,b.pro,public.bk_leadp(b.product_id),public.bk_stepp(b.product_id))');
  if n = d then raise exception 'NO_ENCONTRADO bk_move_my'; end if; execute n;
end $t$;
-- gift cards: el aviso a la dueña sale cuando la clienta toca «Enviar comprobante por WhatsApp»
alter table public.gift_cards add column if not exists wa_at timestamptz;
update public.gift_cards set wa_at=created_at where wa_at is null;
create or replace function public.gc_wa(p_code text) returns boolean language plpgsql security definer set search_path to 'public' as $f$
begin
  update public.gift_cards set wa_at=now() where code=upper(trim(coalesce(p_code,''))) and wa_at is null and status='pendiente' and created_at > now()-interval '2 days';
  return found;
end $f$;
grant execute on function public.gc_wa(text) to anon, authenticated;
create or replace function public.trg_push_gift() returns trigger language plpgsql security definer set search_path to 'public', 'extensions' as $f$
declare c record;
begin
  if old.wa_at is null and new.wa_at is not null and new.status='pendiente' then
    select * into c from public.push_cfg where id=1;
    if found then
      perform net.http_post(url:=c.url, headers:=jsonb_build_object('Content-Type','application/json','x-push-secret',c.secret),
        body:=jsonb_build_object('kind','gift','de',new.de,'para',new.para,'total',coalesce(new.charge,new.amount)));
    end if;
  end if;
  return new;
exception when others then return new;
end $f$;
revoke all on function public.trg_push_gift() from public, anon, authenticated;
do $t$ begin if exists(select 1 from pg_trigger where tgname='push_new_gift' and tgrelid='public.gift_cards'::regclass) then execute 'alter table public.gift_cards disable trigger push_new_gift'; end if; end $t$;
create or replace trigger push_gift_wa after update of wa_at on public.gift_cards for each row execute function public.trg_push_gift();
-- (las gift cards que la dueña crea en el panel nacen activas y no avisan, igual que antes)
-- turnos guardados cuando su servicio todavía no tenía profesional: pasan a la profesional actual del servicio (si no, ocupan la agenda de todas)
update public.bookings b set pro=public.bk_pk(p.pro) from public.products p where b.product_id=p.id and coalesce(b.pro,'')='' and btrim(coalesce(p.pro,''))<>'' and b.status in ('pendiente','reservado','bloqueado') and b.ends_at>now();
-- claves de Pagos y Cobros del día (las crea y cambia solo la dueña; las verifica cualquier admin del panel)
create table if not exists public.panel_pins(kind text primary key check (kind in ('pagos','cobros')), hash text not null, fails int not null default 0, locked_until timestamptz, updated_at timestamptz not null default now());
alter table public.panel_pins enable row level security;
revoke all on public.panel_pins from public, anon, authenticated;
create or replace function public.pin_has(p_kind text) returns boolean language sql stable security definer set search_path to 'public' as $f$
  select public.is_owner() and exists(select 1 from public.panel_pins where kind=p_kind) $f$;
create or replace function public.pin_set(p_kind text, p_pin text) returns boolean language plpgsql security definer set search_path to 'public','extensions' as $f$
begin
  if public.my_role() not in ('propietario','creador') then raise exception 'NO_AUTORIZADO'; end if;
  if p_kind not in ('pagos','cobros') or coalesce(p_pin,'') !~ '^\d{4,8}$' then raise exception 'DATOS_INVALIDOS'; end if;
  insert into public.panel_pins(kind,hash) values(p_kind, extensions.crypt(p_pin, extensions.gen_salt('bf')))
  on conflict (kind) do update set hash=excluded.hash, fails=0, locked_until=null, updated_at=now();
  return true;
end $f$;
create or replace function public.pin_check(p_kind text, p_pin text) returns boolean language plpgsql security definer set search_path to 'public','extensions' as $f$
declare r public.panel_pins%rowtype;
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  select * into r from public.panel_pins where kind=p_kind for update;
  if not found then return false; end if;
  if r.locked_until is not null and r.locked_until>now() then raise exception 'BLOQUEADO'; end if;
  if r.hash = extensions.crypt(coalesce(p_pin,''), r.hash) then update public.panel_pins set fails=0, locked_until=null where kind=p_kind; return true; end if;
  update public.panel_pins set fails=fails+1, locked_until=case when fails+1>=5 then now()+interval '5 minutes' end where kind=p_kind;
  return false;
end $f$;
revoke all on function public.pin_has(text), public.pin_set(text,text), public.pin_check(text,text) from public, anon;
grant execute on function public.pin_has(text), public.pin_set(text,text), public.pin_check(text,text) to authenticated;
-- ===== v9.33: quién está a cargo, registro de movimientos, sobreturnos =====
create table if not exists public.panel_who(user_id uuid primary key, name text not null, at timestamptz not null default now());
alter table public.panel_who enable row level security;
revoke all on public.panel_who from public, anon, authenticated;
create or replace function public.panel_who_set(p_name text) returns boolean language plpgsql security definer set search_path to 'public' as $f$
begin
  if auth.uid() is null or not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  insert into public.panel_who(user_id,name,at) values(auth.uid(), left(btrim(coalesce(p_name,'')),40), now())
  on conflict (user_id) do update set name=excluded.name, at=now();
  return true;
end $f$;
revoke all on function public.panel_who_set(text) from public, anon;
grant execute on function public.panel_who_set(text) to authenticated;
create table if not exists public.audit_log(id bigserial primary key, at timestamptz not null default now(), user_id uuid, email text, who text, area text not null, action text not null, detail text);
create index if not exists audit_log_area_at on public.audit_log(area, at desc);
alter table public.audit_log enable row level security;
revoke all on public.audit_log from public, anon, authenticated;
revoke all on sequence public.audit_log_id_seq from public, anon, authenticated;
create or replace function public.audit_add(p_area text, p_action text, p_detail text) returns void language plpgsql security definer set search_path to 'public' as $f$
declare u uuid := auth.uid(); em text; w text;
begin
  if u is not null then select email into em from auth.users where id=u; select name into w from public.panel_who where user_id=u; end if;
  insert into public.audit_log(user_id,email,who,area,action,detail) values(u, em, coalesce(w, em, 'Sistema'), p_area, p_action, left(coalesce(p_detail,''),600));
end $f$;
revoke all on function public.audit_add(text,text,text) from public, anon, authenticated;
create or replace function public.audit_list(p_area text, p_limit int default 150) returns table(at timestamptz, who text, email text, action text, detail_txt text) language plpgsql stable security definer set search_path to 'public' as $f$
begin
  if public.my_role() not in ('propietario','creador') then raise exception 'NO_AUTORIZADO'; end if;
  return query select a.at, a.who, a.email, a.action, a.detail from public.audit_log a where a.area=p_area order by a.at desc limit least(greatest(coalesce(p_limit,150),1),500);
end $f$;
revoke all on function public.audit_list(text,int) from public, anon;
grant execute on function public.audit_list(text,int) to authenticated;
-- caja / turnos: se registra solo lo que hace alguien del panel
create or replace function public.trg_audit_bk() returns trigger language plpgsql security definer set search_path to 'public' as $f$
declare d text; m text;
begin
  if auth.uid() is null or not public.is_owner() then return new; end if;
  d := coalesce(new.customer->>'n','Sin nombre')||' · '||new.service||' · '||to_char(new.starts_at at time zone 'America/Argentina/Buenos_Aires','DD/MM HH24:MI');
  if new.rest is distinct from old.rest then
    if new.rest is null then perform public.audit_add('cobros','Deshizo «abonado»',d);
    else m := coalesce(new.rest->>'m','');
      perform public.audit_add('cobros','Marcó abonado',d||' · '||initcap(m)||' $'||to_char(coalesce((new.rest->>'a')::numeric,0),'FM999G999G999'));
    end if;
  end if;
  if new.anote is distinct from old.anote then perform public.audit_add('cobros',case when new.anote is null then 'Borró una nota' else 'Escribió una nota' end,d||case when new.anote is not null then ' · «'||left(new.anote,120)||'»' else '' end); end if;
  if new.status is distinct from old.status then
    perform public.audit_add('cobros',case new.status when 'reservado' then 'Confirmó el pago / reservó' when 'cancelado' then 'Canceló el turno' when 'completado' then 'Marcó como realizado' when 'ausente' then 'Marcó que no vino' when 'pendiente' then 'Volvió a pendiente' else 'Cambió el estado a '||new.status end, d);
  end if;
  return new;
exception when others then return new;
end $f$;
revoke all on function public.trg_audit_bk() from public, anon, authenticated;
create or replace trigger audit_bk after update of rest, anote, status on public.bookings for each row execute function public.trg_audit_bk();
-- medios de pago
create or replace function public.trg_audit_pay() returns trigger language plpgsql security definer set search_path to 'public' as $f$
declare k text; o text; n text; L text := '';
  lb jsonb := '{"alias":"Alias","cbu":"CBU","cvu":"CVU","titular":"Titular","banco":"Banco","mplink":"Link de Mercado Pago","cuit":"CUIT"}';
begin
  if auth.uid() is null then return new; end if;
  for k in select distinct x from (select jsonb_object_keys(coalesce(old.bank,'{}')) x union select jsonb_object_keys(coalesce(new.bank,'{}'))) q loop
    o := coalesce(old.bank->>k,''); n := coalesce(new.bank->>k,'');
    if o is distinct from n then L := L||case when L='' then '' else ' · ' end||coalesce(lb->>k,k)||': «'||left(o,60)||'» → «'||left(n,60)||'»'; end if;
  end loop;
  if L<>'' then perform public.audit_add('pagos','Cambió los datos para cobrar',L); end if;
  if (old.biz->'bk'->>'dep') is distinct from (new.biz->'bk'->>'dep') then perform public.audit_add('pagos','Cambió la seña',coalesce(old.biz->'bk'->>'dep','—')||'% → '||coalesce(new.biz->'bk'->>'dep','—')||'%'); end if;
  if (old.biz->'pay') is distinct from (new.biz->'pay') then perform public.audit_add('pagos','Cambió los medios de pago',left(coalesce(new.biz->>'pay',''),300)); end if;
  return new;
exception when others then return new;
end $f$;
revoke all on function public.trg_audit_pay() from public, anon, authenticated;
create or replace trigger audit_pay after update of bank, biz on public.settings for each row execute function public.trg_audit_pay();
-- sobreturnos: turnos extra que no ocupan la agenda
alter table public.bookings add column if not exists sobre boolean not null default false;
create or replace function public.bk_live(b public.bookings) returns boolean language sql stable set search_path to 'public' as $f$
  select not coalesce(b.sobre,false) and (b.status in ('reservado','bloqueado') or (b.status='pendiente' and (b.pay_mode in ('gift','vip')
    or coalesce(nullif(public.bk_cfg()->>'hold','')::numeric,24) <= 0
    or b.created_at >= now() - make_interval(mins => (coalesce(nullif(public.bk_cfg()->>'hold','')::numeric,24)*60)::int)))) $f$;
do $t$
declare d text; n text;
begin
  d := pg_get_functiondef('public.bk_guard'::regproc);
  n := replace(d, E'  np := new.pro;\n', E'  np := new.pro;\n  if coalesce(new.sobre,false) then return new; end if;\n');
  if n = d then raise exception 'NO_ENCONTRADO bk_guard'; end if; execute n;
  d := pg_get_functiondef('public.bk_expire'::regproc);
  n := replace(d, 'pay_mode not in (''gift'',''vip'')', 'pay_mode not in (''gift'',''vip'',''sobre'')');
  if n = d then raise exception 'NO_ENCONTRADO bk_expire'; end if; execute n;
end $t$;
create or replace function public.bk_sobre_ok(pr public.products, p_start timestamptz, p_end timestamptz) returns boolean language plpgsql stable security definer set search_path to 'public' as $f$
declare c jsonb := public.bk_cfg(); s jsonb := coalesce(public.bk_cfg()->'sobre','{}'); l timestamp := p_start at time zone 'America/Argentina/Buenos_Aires'; le timestamp := p_end at time zone 'America/Argentina/Buenos_Aires';
  days jsonb := c->'days'; px jsonb := c->'pro'->public.bk_pk(pr.pro); d jsonb; fr time; t2 time;
begin
  if le::date<>l::date or c->'off' ? to_char(l::date,'YYYY-MM-DD') then return false; end if;
  if px is not null and coalesce(px->>'own','false')='true' and px->'days' is not null then days := px->'days'; end if;
  d := days->(extract(dow from l)::int::text);
  if d is null or coalesce(d->>'on','false')<>'true' then return false; end if;
  fr := coalesce(nullif(s->>'from','')::time,(d->>'from')::time); t2 := coalesce(nullif(s->>'to','')::time,(d->>'to')::time);
  return l::time >= fr and le::time <= t2;
end $f$;
revoke all on function public.bk_sobre_ok(public.products,timestamptz,timestamptz) from public, anon, authenticated;
create or replace function public.bk_sobre_req(p_product uuid, p_start timestamptz, p_customer jsonb) returns jsonb language plpgsql security definer set search_path to 'public','extensions' as $f$
declare c jsonb := public.bk_cfg(); s jsonb := coalesce(public.bk_cfg()->'sobre','{}'); pr public.products%rowtype; e timestamptz; dur int; n int; i uuid; tel text; nm text; cf record;
begin
  if not public.perm_on('turnos') or coalesce((s->>'on')::boolean,false)=false or coalesce((s->>'pub')::boolean,true)=false then raise exception 'SOBRE_OFF'; end if;
  nm := left(btrim(coalesce(p_customer->>'n','')),60); tel := regexp_replace(coalesce(p_customer->>'te',''),'\D','','g');
  if length(nm)<3 or length(tel)<8 then raise exception 'DATOS_INVALIDOS'; end if;
  select * into pr from public.products where id=p_product and active; if not found or pr.price<=0 then raise exception 'PRODUCTO_NO_DISPONIBLE'; end if;
  dur := greatest(5,coalesce(nullif(c->'dur'->>(pr.id::text),'')::int,60)); e := p_start+make_interval(mins=>dur);
  if p_start < now()+make_interval(mins=>(coalesce(public.bk_leadp(pr.id),nullif(c->>'lead','')::numeric,2)*60)::int) or p_start > now()+make_interval(days=>coalesce(nullif(c->>'ahead','')::int,30)+1) then raise exception 'SOBRE_FUERA'; end if;
  if not public.bk_sobre_ok(pr,p_start,e) then raise exception 'SOBRE_FUERA'; end if;
  perform pg_advisory_xact_lock(7012);
  select count(*) into n from public.bookings b where b.sobre and b.status in ('pendiente','reservado') and b.pro=public.bk_pk(pr.pro) and (b.starts_at at time zone 'America/Argentina/Buenos_Aires')::date=(p_start at time zone 'America/Argentina/Buenos_Aires')::date;
  if n >= greatest(1,coalesce(nullif(s->>'max','')::int,2)) then raise exception 'SOBRE_LLENO'; end if;
  if exists(select 1 from public.bookings b where b.sobre and b.status='pendiente' and regexp_replace(coalesce(b.customer->>'te',''),'\D','','g')=tel and (b.starts_at at time zone 'America/Argentina/Buenos_Aires')::date=(p_start at time zone 'America/Argentina/Buenos_Aires')::date) then raise exception 'SOBRE_REPETIDO'; end if;
  insert into public.bookings(product_id,service,starts_at,ends_at,status,pay_mode,price,due,customer,pro,sobre)
  values(pr.id,pr.name,p_start,e,'pendiente','sobre',pr.price+greatest(0,coalesce(nullif(s->>'fee','')::numeric,0)),0,jsonb_build_object('n',nm,'te',left(coalesce(p_customer->>'te',''),20)),public.bk_pk(pr.pro),true) returning id into i;
  begin select * into cf from public.push_cfg where id=1;
    if found then perform net.http_post(url:=cf.url, headers:=jsonb_build_object('Content-Type','application/json','x-push-secret',cf.secret),
      body:=jsonb_build_object('kind','sobre','name',nm,'service',pr.name,'when',to_char(p_start at time zone 'America/Argentina/Buenos_Aires','DD/MM HH24:MI'))); end if;
  exception when others then null; end;
  return jsonb_build_object('id',i);
end $f$;
revoke all on function public.bk_sobre_req(uuid,timestamptz,jsonb) from public;
grant execute on function public.bk_sobre_req(uuid,timestamptz,jsonb) to anon, authenticated;
create or replace function public.bk_sobre_add(p_product uuid, p_start timestamptz, p_customer jsonb) returns uuid language plpgsql security definer set search_path to 'public' as $f$
declare c jsonb := public.bk_cfg(); s jsonb := coalesce(public.bk_cfg()->'sobre','{}'); pr public.products%rowtype; i uuid; dur int;
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  select * into pr from public.products where id=p_product; if not found then raise exception 'PRODUCTO_NO_DISPONIBLE'; end if;
  dur := greatest(5,coalesce(nullif(c->'dur'->>(pr.id::text),'')::int,60));
  insert into public.bookings(product_id,service,starts_at,ends_at,status,pay_mode,price,due,customer,pro,sobre,confirmed_at)
  values(pr.id,pr.name,p_start,p_start+make_interval(mins=>dur),'reservado','sobre',pr.price+greatest(0,coalesce(nullif(s->>'fee','')::numeric,0)),0,
         jsonb_build_object('n',left(btrim(coalesce(p_customer->>'n','')),60),'te',left(coalesce(p_customer->>'te',''),20)),public.bk_pk(pr.pro),true,now()) returning id into i;
  perform public.audit_add('cobros','Cargó un sobreturno',coalesce(p_customer->>'n','')||' · '||pr.name||' · '||to_char(p_start at time zone 'America/Argentina/Buenos_Aires','DD/MM HH24:MI'));
  return i;
end $f$;
revoke all on function public.bk_sobre_add(uuid,timestamptz,jsonb) from public, anon;
grant execute on function public.bk_sobre_add(uuid,timestamptz,jsonb) to authenticated;
-- + actualizar la función notify-order: kind «sobre» → «⚡ Pedido de sobreturno» (ver _plantilla/next/notify-order-v5.ts)
-- FIN PENDIENTE v9.31

-- APLICADO EN LA REAL el 2026-12-06 13:40 (migración studio_v929_aviso_al_enviar_comprobante):
-- place_booking ya NO marca orders.wa_sent_at al reservar. El aviso push a la dueña (trigger push_on_order_sent) sale recién
-- cuando la clienta toca «Enviar comprobante por WhatsApp» (confirm_order_wa). Se aplicó quitando de place_booking la línea
--   update public.orders set wa_sent_at=now() where id=oid;

-- APLICADO EN LA REAL el 2026-12-06 13:00 (migración studio_v925_v927_turnos_por_profesional_cobros_notas). El bloque de abajo ya está aplicado.
-- (era PENDIENTE demo v9.25–v9.27): turnos sin superposiciones por profesional + deshacer «abonado» + notas
-- Regla única de superposición (base, web y demo):
--   * cada turno guarda la clave de su profesional (bk_pk: minúsculas, espacios simples);
--   * dos turnos activos que se pisan en el horario solo pueden convivir si los dos tienen profesional y son DISTINTAS;
--   * '' (servicio sin profesional cargada) y '*' (bloqueo de todo el studio) chocan con cualquiera;
--   * activo = reservado, bloqueado, o pendiente dentro del plazo para pagar (los de gift card y clienta frecuente no vencen).
create or replace function public.bk_live(b public.bookings) returns boolean language sql stable set search_path to 'public' as $f$
  select b.status in ('reservado','bloqueado') or (b.status='pendiente' and (b.pay_mode in ('gift','vip')
    or coalesce(nullif(public.bk_cfg()->>'hold','')::numeric,24) <= 0
    or b.created_at >= now() - make_interval(mins => (coalesce(nullif(public.bk_cfg()->>'hold','')::numeric,24)*60)::int))) $f$;
create or replace function public.bk_guard() returns trigger language plpgsql security definer set search_path to 'public' as $f$
declare x record; np text;
begin
  new.pro := case when btrim(coalesce(new.pro,''))='*' then '*' else public.bk_pk(new.pro) end;
  np := new.pro;
  if new.status not in ('pendiente','reservado','bloqueado') then return new; end if;
  if tg_op='UPDATE' and old.status=new.status and old.starts_at=new.starts_at and old.ends_at=new.ends_at and coalesce(old.pro,'')=np then return new; end if;
  perform pg_advisory_xact_lock(7011);
  select b.service, b.customer, b.starts_at, b.ends_at, b.status, o.no into x
    from public.bookings b left join public.orders o on o.id=b.order_id
   where b.id<>new.id and b.starts_at<new.ends_at and b.ends_at>new.starts_at
     and (np in ('','*') or b.pro in ('','*') or b.pro=np)
     and public.bk_live(b)
   order by b.starts_at limit 1;
  if found then
    if public.is_owner() then
      raise exception 'TURNO_OCUPADO: %', concat_ws('|', x.service,
        coalesce(nullif(x.customer->>'n',''), case when x.status='bloqueado' then 'Horario bloqueado' else 'Sin nombre' end),
        to_char(x.starts_at at time zone 'America/Argentina/Buenos_Aires','DD/MM HH24:MI'),
        to_char(x.ends_at at time zone 'America/Argentina/Buenos_Aires','HH24:MI'), x.status, coalesce(x.no,'')) using errcode='23P01';
    else raise exception 'TURNO_OCUPADO' using errcode='23P01'; end if;
  end if;
  return new;
end $f$;
drop trigger if exists bookings_no_overlap_t on public.bookings;
drop trigger if exists bk_guard on public.bookings;
create trigger bk_guard before insert or update of starts_at, ends_at, status, pro on public.bookings for each row execute function public.bk_guard();
revoke all on function public.bk_guard() from public, anon, authenticated;
-- la web usa la misma regla para mostrar horarios libres
create or replace function public.bk_busy(p_from timestamptz, p_to timestamptz)
 returns table(s timestamptz, e timestamptz, pro text) language sql stable security definer set search_path to 'public' as $f$
  select b.starts_at, b.ends_at, b.pro from public.bookings b
  where b.ends_at > p_from and b.starts_at < p_to and p_to - p_from <= interval '120 days' and public.bk_live(b) $f$;
-- los turnos de clienta frecuente (sin seña) no se vencen solos
create or replace function public.bk_expire() returns integer language plpgsql security definer set search_path to 'public' as $f$
declare h numeric := coalesce(nullif(public.bk_cfg()->>'hold','')::numeric,24); n int;
begin
  if h <= 0 then return 0; end if;
  update public.bookings set status='vencido' where status='pendiente' and pay_mode not in ('gift','vip') and created_at < now() - make_interval(mins => (h*60)::int);
  get diagnostics n = row_count; return n;
end $f$;
-- bk_set: deja pasar el detalle del turno que choca (solo la dueña lo ve)
create or replace function public.bk_set(p_id uuid, p_status text)
 returns boolean language plpgsql security definer set search_path to 'public' as $function$
declare b public.bookings%rowtype;
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if p_status not in ('pendiente','reservado','completado','cancelado','ausente') then raise exception 'ESTADO_INVALIDO'; end if;
  select * into b from public.bookings where id=p_id for update;
  if not found then return false; end if;
  update public.bookings set status=p_status, confirmed_at=case when p_status='reservado' then now() else confirmed_at end where id=p_id;
  if b.order_id is not null then
    if p_status in ('reservado','completado') and not exists(select 1 from public.bookings where order_id=b.order_id and status in ('pendiente','vencido')) then
      update public.orders set pay_status='pagado' where id=b.order_id and pay_status<>'pagado';
    elsif p_status='cancelado' and not exists(select 1 from public.bookings where order_id=b.order_id and status not in ('cancelado','vencido')) then
      update public.orders set pay_status='no_pago' where id=b.order_id and pay_status='pendiente';
    end if;
  end if;
  return true;
end $function$;

-- bk_block: igual que antes, pero deja pasar el detalle del turno que choca
create or replace function public.bk_block(p_start timestamptz, p_end timestamptz, p_note text, p_product uuid default null, p_cust jsonb default null, p_pro text default '*')
 returns uuid language plpgsql security definer set search_path to 'public' as $function$
declare i uuid; pr public.products%rowtype; k text;
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if p_end<=p_start or p_end-p_start > interval '31 days' then raise exception 'RANGO_INVALIDO'; end if;
  if p_product is not null then select * into pr from public.products where id=p_product; end if;
  k := case when pr.id is not null then public.bk_pk(pr.pro) else coalesce(nullif(public.bk_pk(p_pro),''),'*') end;
  insert into public.bookings(product_id,service,starts_at,ends_at,status,pay_mode,price,customer,note,pro)
  values(pr.id,coalesce(pr.name,'Horario bloqueado'),p_start,p_end,'bloqueado','bloqueo',coalesce(pr.price,0),
         case when jsonb_typeof(p_cust)='object' then jsonb_build_object('n',left(coalesce(p_cust->>'n',''),60),'te',left(coalesce(p_cust->>'te',''),20)) else '{}'::jsonb end,
         left(coalesce(p_note,''),200),k) returning id into i;
  return i;
end $function$;

create or replace function public.bk_rest(p_id uuid, p_method text, p_amount numeric)
 returns boolean language plpgsql security definer set search_path to 'public' as $function$
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if p_method='anular' then update public.bookings set rest=null where id=p_id; return found; end if;
  if p_method not in ('efectivo','transferencia','mp','tarjeta','gift') or p_amount is null or p_amount<0 then raise exception 'DATOS_INVALIDOS'; end if;
  update public.bookings set rest=jsonb_build_object('m',p_method,'a',p_amount,'at',now()) where id=p_id;
  return found;
end $function$;
alter table public.bookings add column if not exists anote text;
create or replace function public.bk_anote(p_id uuid, p_note text)
 returns boolean language plpgsql security definer set search_path to 'public' as $function$
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  update public.bookings set anote=nullif(left(trim(coalesce(p_note,'')),300),'') where id=p_id;
  return found;
end $function$;
revoke all on function public.bk_anote(uuid,text) from public, anon;
grant execute on function public.bk_anote(uuid,text) to authenticated;
-- FIN PENDIENTE v9.25

-- APLICADO EN LA REAL el 2026-12-06 05:15 (migración studio_v918_cambios_limitados). El bloque v9.18 de abajo ya está aplicado.
-- PENDIENTE (demo v9.18): la clienta puede cambiar su turno hasta N veces (bk.self.mx, 0 = sin límite, por defecto 1)
alter table public.bookings add column if not exists moves int not null default 0;
update public.bookings set moves=1 where moved_at is not null and moves=0;
create or replace function public.bk_self()
 returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select jsonb_build_object('on',false,'h',24,'mv',true,'cx',true,'mx',1,'txt','Si cancelás el turno, la seña no se devuelve.')||coalesce(public.bk_cfg()->'self','{}'::jsonb) $function$;
create or replace function public.bk_move_my(p_tok text, p_start timestamp with time zone)
 returns boolean language plpgsql security definer set search_path to 'public','extensions' as $function$
declare b public.bookings%rowtype; e timestamptz; c record; mx int;
begin
  select * into b from public.bookings where mtok=upper(trim(p_tok)) for update;
  if not found then raise exception 'NO_EXISTE'; end if;
  perform public.bk_self_ok(b,'mv');
  mx := coalesce(nullif(public.bk_self()->>'mx','')::int,1);
  if mx > 0 and b.moves >= mx then raise exception 'YA_CAMBIADO'; end if;
  e := p_start + (b.ends_at - b.starts_at);
  if not public.bk_slot_ok(p_start,e,b.pro) then raise exception 'TURNO_NO_DISPONIBLE'; end if;
  begin
    update public.bookings set starts_at=p_start, ends_at=e, moved_at=now(), moves=moves+1 where id=b.id;
  exception when exclusion_violation then raise exception 'TURNO_OCUPADO';
  end;
  begin select * into c from public.push_cfg where id=1;
    if found then perform net.http_post(url:=c.url, headers:=jsonb_build_object('Content-Type','application/json','x-push-secret',c.secret),
      body:=jsonb_build_object('kind','move','name',b.customer->>'n','service',b.service,'when',to_char(p_start at time zone 'America/Argentina/Buenos_Aires','DD/MM HH24:MI'))); end if;
  exception when others then null; end;
  return true;
end $function$;
-- bk_my: agregar 'moves',b.moves al jsonb_build_object (junto a 'moved') al aplicar.
-- FIN PENDIENTE v9.18

-- APLICADO EN LA REAL el 2026-12-06 (migración studio_v13_v24_aprobado_0612 + notify-order v4 con avisos de cancelación y cambio). Todo lo de abajo ya está aplicado.
-- APLICADO EN LA REAL el 2026-12-05 (migraciones studio_v4_v6…, studio_v7…, studio_v8_v10…, studio_v12…). place_booking final usa variables gamt/rest_t.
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
    if not public.bk_slot_ok(s,e,public.bk_pk(pr.pro)) then raise exception 'TURNO_NO_DISPONIBLE: %',pr.name; end if;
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

-- ===================== v8: GIFT CARDS =====================
create table if not exists public.gift_cards(
  id uuid primary key default gen_random_uuid(),
  code text unique not null,
  kind text not null default 'monto' check (kind in ('monto','servicio')),
  product_id uuid, svc text default '',
  amount numeric not null check (amount>0), balance numeric not null check (balance>=0),
  de text default '', para text default '', msg text default '', tel text default '',
  fmt text not null default 'digital' check (fmt in ('digital','fisica')),
  pay text default 'transfer', status text not null default 'pendiente' check (status in ('pendiente','activa','anulada')),
  uses jsonb not null default '[]', created_at timestamptz default now(), active_at timestamptz, expires_at timestamptz);
alter table public.gift_cards enable row level security;
drop policy if exists gc_owner on public.gift_cards;
create policy gc_owner on public.gift_cards for select to authenticated using (public.is_owner());
grant select on public.gift_cards to authenticated;
alter table public.bookings add column if not exists gc text, add column if not exists gca numeric not null default 0;

create or replace function public.gc_code() returns text language plpgsql as $$
declare a text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; c text; i int;
begin loop c := 'LM-'; for i in 1..8 loop c := c || substr(a, 1+floor(random()*32)::int, 1); if i=4 then c := c||'-'; end if; end loop;
  exit when not exists(select 1 from public.gift_cards where code=c); end loop; return c; end $$;
create or replace function public.gc_cfg() returns jsonb language sql stable security definer set search_path to 'public' as $$ select coalesce(biz->'gc','{}'::jsonb) from public.settings where id=1 $$;
create or replace function public.gc_on() returns boolean language sql stable security definer set search_path to 'public' as $$ select coalesce((select (biz->'mods'->>'gc')::boolean from public.settings where id=1),true) $$;

create or replace function public.gc_new_(p_kind text, p_product uuid, p_amount numeric, p_de text, p_para text, p_msg text, p_tel text, p_fmt text, p_pay text, p_active boolean)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare pr public.products%rowtype; amt numeric := round(coalesce(p_amount,0)); g public.gift_cards%rowtype; cf jsonb := public.gc_cfg(); dias int := coalesce(nullif(cf->>'dias','')::int,180);
begin
  if p_kind not in ('monto','servicio') or p_fmt not in ('digital','fisica') then raise exception 'DATOS_INVALIDOS'; end if;
  if length(trim(coalesce(p_de,'')))<1 or length(trim(coalesce(p_para,'')))<1 then raise exception 'DATOS_INVALIDOS'; end if;
  if p_kind='servicio' then select * into pr from public.products where id=p_product and active; if not found or pr.price<=0 then raise exception 'MONTO'; end if; amt := pr.price; end if;
  if amt<=0 or amt>5000000 then raise exception 'MONTO'; end if;
  insert into public.gift_cards(code,kind,product_id,svc,amount,balance,de,para,msg,tel,fmt,pay,status,active_at,expires_at)
  values(public.gc_code(),p_kind,pr.id,coalesce(pr.name,''),amt,amt,left(trim(p_de),40),left(trim(p_para),40),left(coalesce(p_msg,''),160),left(coalesce(p_tel,''),30),p_fmt,p_pay,
         case when p_active then 'activa' else 'pendiente' end, case when p_active then now() end, case when p_active and dias>0 then now()+make_interval(days=>dias) end)
  returning * into g;
  return jsonb_build_object('code',g.code,'amount',g.amount,'expires_at',g.expires_at);
end $$;
revoke all on function public.gc_new_(text,uuid,numeric,text,text,text,text,text,text,boolean) from public, anon, authenticated;

create or replace function public.gc_buy(p_kind text, p_product uuid, p_amount numeric, p_de text, p_para text, p_msg text, p_tel text, p_fmt text, p_pay text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare cf jsonb := public.gc_cfg();
begin
  if not public.gc_on() then raise exception 'DESACTIVADAS'; end if;
  if p_pay not in ('transfer','mp') or (p_pay='mp' and not public.perm_on('mp')) then raise exception 'DATOS_INVALIDOS'; end if;
  if length(regexp_replace(coalesce(p_tel,''),'\D','','g'))<8 then raise exception 'DATOS_INVALIDOS'; end if;
  if p_fmt='fisica' and coalesce((cf->>'fis')::boolean,true)=false then raise exception 'DATOS_INVALIDOS'; end if;
  if p_kind='servicio' and coalesce((cf->>'svc')::boolean,true)=false then raise exception 'DATOS_INVALIDOS'; end if;
  if p_kind='monto' and not (round(p_amount) in (select jsonb_array_elements_text(coalesce(cf->'montos','[15000,25000,40000]'))::numeric)
     or (coalesce((cf->>'libre')::boolean,true) and round(p_amount)>=coalesce(nullif(cf->>'min','')::numeric,10000))) then raise exception 'MONTO'; end if;
  return public.gc_new_(p_kind,p_product,p_amount,p_de,p_para,p_msg,p_tel,p_fmt,p_pay,false);
end $$;
create or replace function public.gc_admin_new(p_kind text, p_product uuid, p_amount numeric, p_de text, p_para text, p_msg text, p_tel text, p_fmt text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
begin if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if; return public.gc_new_(p_kind,p_product,p_amount,p_de,p_para,p_msg,p_tel,p_fmt,'studio',true); end $$;

create or replace function public.gc_view(p_code text) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('code',code,'kind',kind,'svc',svc,'amount',amount,'balance',balance,'de',de,'para',para,'msg',msg,'fmt',fmt,'expires_at',expires_at,
    'status',case when status='activa' and expires_at is not null and expires_at<now() then 'vencida' else status end)
  from public.gift_cards where code=upper(trim(p_code)) $$;

create or replace function public.gc_set(p_id uuid, p_status text) returns boolean language plpgsql security definer set search_path to 'public' as $$
declare dias int := coalesce(nullif(public.gc_cfg()->>'dias','')::int,180);
begin if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if p_status not in ('activa','anulada') then raise exception 'ESTADO_INVALIDO'; end if;
  update public.gift_cards set status=p_status,
    active_at=case when p_status='activa' then coalesce(active_at,now()) else active_at end,
    expires_at=case when p_status='activa' and active_at is null and dias>0 then now()+make_interval(days=>dias) else expires_at end where id=p_id;
  return found; end $$;

create or replace function public.gc_use(p_code text, p_amount numeric, p_note text default '') returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare g public.gift_cards%rowtype; n numeric := round(coalesce(p_amount,0));
begin if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  select * into g from public.gift_cards where code=upper(trim(p_code)) for update;
  if not found then raise exception 'NO_EXISTE'; end if;
  if g.status<>'activa' then raise exception 'NO_ACTIVA'; end if;
  if g.expires_at is not null and g.expires_at<now() then raise exception 'VENCIDA'; end if;
  if n<=0 or n>g.balance then raise exception 'SALDO_INSUFICIENTE'; end if;
  update public.gift_cards set balance=balance-n, uses=uses||jsonb_build_array(jsonb_build_object('a',n,'note',left(coalesce(p_note,''),80),'at',now())) where id=g.id returning * into g;
  return jsonb_build_object('balance',g.balance); end $$;

-- devuelve el saldo si el turno pagado (en parte) con gift card se cancela o vence
create or replace function public.gc_refund_t() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  if coalesce(OLD.gca,0)>0 and OLD.gc is not null and OLD.status in ('pendiente','reservado') and NEW.status in ('cancelado','vencido') then
    update public.gift_cards set balance=balance+OLD.gca, uses=uses||jsonb_build_array(jsonb_build_object('a',-OLD.gca,'note','Devuelto por turno cancelado','at',now())) where code=OLD.gc;
    NEW.gca := 0;
  end if; return NEW; end $$;
drop trigger if exists bookings_gc_refund on public.bookings;
create trigger bookings_gc_refund before update of status on public.bookings for each row execute function public.gc_refund_t();

-- los turnos pagados 100% con gift card no se vencen por falta de comprobante
create or replace function public.bk_expire() returns int language plpgsql security definer set search_path to 'public' as $$
declare h numeric := coalesce(nullif(public.bk_cfg()->>'hold','')::numeric,24); n int;
begin
  if h <= 0 then return 0; end if;
  update public.bookings set status='vencido' where status='pendiente' and pay_mode<>'gift' and created_at < now() - make_interval(mins => (h*60)::int);
  get diagnostics n = row_count; return n;
end $$;
create or replace function public.bk_busy(p_from timestamptz, p_to timestamptz)
returns table(s timestamptz, e timestamptz, pro text) language sql stable security definer set search_path to 'public' as $$
  select b.starts_at, b.ends_at, b.pro from public.bookings b
  where b.ends_at > p_from and b.starts_at < p_to and p_to - p_from <= interval '120 days'
    and (b.status in ('reservado','bloqueado') or (b.status='pendiente' and b.pay_mode='gift')
      or (b.status='pendiente' and (coalesce(nullif(public.bk_cfg()->>'hold','')::numeric,24) <= 0
          or b.created_at >= now() - make_interval(mins => (coalesce(nullif(public.bk_cfg()->>'hold','')::numeric,24)*60)::int)))) $$;

-- cobro del resto: método «gift»
create or replace function public.bk_rest(p_id uuid, p_method text, p_amount numeric) returns boolean language plpgsql security definer set search_path to 'public' as $$
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if p_method not in ('efectivo','transferencia','mp','tarjeta','gift') or p_amount is null or p_amount<0 then raise exception 'DATOS_INVALIDOS'; end if;
  update public.bookings set rest=jsonb_build_object('m',p_method,'a',p_amount,'at',now()) where id=p_id;
  return found;
end $$;

-- place_booking FINAL (reemplaza las versiones anteriores): profesional + horario propio + gift card
-- (requiere bookings_pay_mode_check / orders pay check que acepten 'gift')
alter table public.bookings drop constraint if exists bookings_pay_mode_check;
alter table public.orders drop constraint if exists orders_pay_check;
alter table public.orders add constraint orders_pay_check check (pay in ('mp','transfer','vip','gift'));
drop function if exists public.place_booking(text,text,jsonb,jsonb,text);
create or replace function public.place_booking(p_pay text, p_mode text, p_customer jsonb, p_items jsonb, p_vip text default null, p_gc text default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c jsonb := public.bk_cfg(); it jsonb; pr public.products%rowtype; s timestamptz; e timestamptz; dur int;
  pct numeric := least(100,greatest(0,coalesce(nullif(c->>'dep','')::numeric,30))); full_t numeric := 0; due_t numeric := 0; d numeric;
  lines jsonb := '[]'::jsonb; v_no text; oid uuid; vipname text; n int := 0; g public.gift_cards%rowtype; gamt numeric := 0; R numeric; left_g numeric; left_d numeric; b record;
begin
  if not public.perm_on('turnos') then raise exception 'TURNOS_DESACTIVADOS'; end if;
  if p_mode not in ('sena','total','vip','gift') then raise exception 'ELEGI_PAGO'; end if;
  if p_mode='vip' then
    select name into vipname from public.vip_links where token=p_vip and active;
    if vipname is null then raise exception 'LINK_INVALIDO'; end if;
  end if;
  if p_gc is not null and p_mode<>'vip' then
    select * into g from public.gift_cards where code=upper(trim(p_gc)) for update;
    if not found or g.status<>'activa' or g.balance<=0 or (g.expires_at is not null and g.expires_at<now()) then raise exception 'GIFT_INVALIDA'; end if;
  elsif p_mode='gift' then raise exception 'GIFT_INVALIDA';
  end if;
  if p_mode in ('sena','total') and p_pay not in ('mp','transfer') then raise exception 'PEDIDO_INVALIDO'; end if;
  if p_pay='mp' and not public.perm_on('mp') then raise exception 'PEDIDO_INVALIDO'; end if;
  if p_mode='sena' and pct<=0 then raise exception 'ELEGI_PAGO'; end if;
  if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>10 then raise exception 'PEDIDO_INVALIDO'; end if;
  if jsonb_typeof(p_customer)<>'object' or length(p_customer::text)>4000 then raise exception 'PEDIDO_INVALIDO'; end if;
  if coalesce(p_customer->>'n','')='' or coalesce(p_customer->>'te','')='' then raise exception 'PEDIDO_INVALIDO'; end if;
  perform public.bk_expire();
  insert into public.orders(no,total,pay,customer,items) values('t'||left(replace(gen_random_uuid()::text,'-',''),12),0,case when p_mode in ('vip','gift') then p_mode else p_pay end,p_customer,'[]') returning id into oid;
  for it in select * from jsonb_array_elements(p_items) loop
    select * into pr from public.products where id=(it->>'id')::uuid and active;
    if not found then raise exception 'PRODUCTO_NO_DISPONIBLE'; end if;
    if pr.price<=0 then raise exception 'SIN_PRECIO: %',pr.name; end if;
    dur := greatest(5,coalesce(nullif(c->'dur'->>(pr.id::text),'')::int,60));
    s := (it->>'s')::timestamptz; e := s + make_interval(mins => dur);
    if not public.bk_slot_ok(s,e,public.bk_pk(pr.pro)) then raise exception 'TURNO_NO_DISPONIBLE: %',pr.name; end if;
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
  if g.id is not null then
    gamt := least(full_t, greatest(g.balance, case when g.kind='servicio' then coalesce((select max(price) from public.bookings where order_id=oid and product_id=g.product_id),0) else 0 end)); R := full_t - gamt;
    if p_mode='gift' and R>0 then raise exception 'GIFT_NO_ALCANZA'; end if;
    due_t := case p_mode when 'total' then R when 'sena' then ceil(R*pct/100) else 0 end;
    left_g := gamt; left_d := due_t;
    for b in select id, price from public.bookings where order_id=oid order by starts_at loop
      update public.bookings set gc=g.code, gca=least(left_g,b.price), due=least(left_d, b.price-least(left_g,b.price)) where id=b.id;
      left_d := left_d - least(left_d, b.price-least(left_g,b.price)); left_g := left_g - least(left_g,b.price);
    end loop;
    update public.gift_cards set balance=greatest(0,balance-gamt), uses=uses||jsonb_build_array(jsonb_build_object('a',gamt,'no',v_no,'at',now())) where id=g.id;
  end if;
  update public.orders set no=v_no, total=due_t, items=lines,
    customer=p_customer||jsonb_build_object('bk',jsonb_build_object('mode',p_mode,'full',full_t,'due',due_t,'vip',vipname,'gc',g.code,'gca',gamt))
  where id=oid;
  if p_mode='vip' then update public.vip_links set uses=uses+1 where token=p_vip; end if;
  update public.orders set wa_sent_at=now() where id=oid;
  return jsonb_build_object('ok',true,'no',v_no,'full',full_t,'due',due_t,'gc',gamt,'hold',coalesce(nullif(c->>'hold','')::numeric,24));
end $$;
grant execute on function public.place_booking(text,text,jsonb,jsonb,text,text) to anon, authenticated;
revoke all on function public.gc_admin_new(text,uuid,numeric,text,text,text,text,text), public.gc_set(uuid,text), public.gc_use(text,numeric,text) from public, anon;
grant execute on function public.gc_buy(text,uuid,numeric,text,text,text,text,text,text), public.gc_view(text) to anon, authenticated;
grant execute on function public.gc_admin_new(text,uuid,numeric,text,text,text,text,text), public.gc_set(uuid,text), public.gc_use(text,numeric,text) to authenticated;
-- TODO al aprobar: verificar check de orders.total (>=0 ya aplicado), sumar gift_cards a backup_data, push de nueva gift card (trigger en gift_cards → notify-order kind 'gift')

-- ===================== v9: gift card de cursos, vencimiento por tarjeta, servicio regalado cubre el servicio =====================
alter table public.gift_cards drop constraint if exists gift_cards_kind_check;
alter table public.gift_cards add constraint gift_cards_kind_check check (kind in ('monto','servicio','curso'));
alter table public.gift_cards add column if not exists course text;
alter table public.aca_insc add column if not exists gc text, add column if not exists gca numeric not null default 0;
alter table public.aca_insc drop constraint if exists aca_insc_mode_check;

drop function if exists public.gc_new_(text,uuid,numeric,text,text,text,text,text,text,boolean);
create or replace function public.gc_new_(p_kind text, p_product uuid, p_course text, p_amount numeric, p_de text, p_para text, p_msg text, p_tel text, p_fmt text, p_pay text, p_active boolean, p_days int default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare pr public.products%rowtype; cu jsonb; amt numeric := round(coalesce(p_amount,0)); nm text := ''; g public.gift_cards%rowtype;
  dias int := coalesce(p_days, nullif(public.gc_cfg()->>'dias','')::int, 180);
begin
  if p_kind not in ('monto','servicio','curso') or p_fmt not in ('digital','fisica') then raise exception 'DATOS_INVALIDOS'; end if;
  if length(trim(coalesce(p_de,'')))<1 or length(trim(coalesce(p_para,'')))<1 then raise exception 'DATOS_INVALIDOS'; end if;
  if p_kind='servicio' then select * into pr from public.products where id=p_product and active; if not found or pr.price<=0 then raise exception 'MONTO'; end if; amt := pr.price; nm := pr.name; end if;
  if p_kind='curso' then
    select x into cu from public.settings s, jsonb_array_elements(coalesce(s.biz->'aca'->'items','[]')) x where s.id=1 and x->>'id'=p_course;
    if cu is null or coalesce(nullif(cu->>'pr','')::numeric,0)<=0 then raise exception 'MONTO'; end if; amt := (cu->>'pr')::numeric; nm := cu->>'t';
  end if;
  if amt<=0 or amt>5000000 then raise exception 'MONTO'; end if;
  insert into public.gift_cards(code,kind,product_id,course,svc,amount,balance,de,para,msg,tel,fmt,pay,status,active_at,expires_at)
  values(public.gc_code(),p_kind,pr.id,case when p_kind='curso' then p_course end,coalesce(nm,''),amt,amt,left(trim(p_de),40),left(trim(p_para),40),left(coalesce(p_msg,''),90),left(coalesce(p_tel,''),30),p_fmt,p_pay,
         case when p_active then 'activa' else 'pendiente' end, case when p_active then now() end, case when p_active and dias>0 then now()+make_interval(days=>dias) end)
  returning * into g;
  return jsonb_build_object('code',g.code,'amount',g.amount,'expires_at',g.expires_at);
end $$;
revoke all on function public.gc_new_(text,uuid,text,numeric,text,text,text,text,text,text,boolean,int) from public, anon, authenticated;

drop function if exists public.gc_buy(text,uuid,numeric,text,text,text,text,text,text);
create or replace function public.gc_buy(p_kind text, p_product uuid, p_amount numeric, p_de text, p_para text, p_msg text, p_tel text, p_fmt text, p_pay text, p_course text default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare cf jsonb := public.gc_cfg();
begin
  if not public.gc_on() then raise exception 'DESACTIVADAS'; end if;
  if p_pay not in ('transfer','mp') or (p_pay='mp' and not public.perm_on('mp')) then raise exception 'DATOS_INVALIDOS'; end if;
  if length(regexp_replace(coalesce(p_tel,''),'\D','','g'))<8 then raise exception 'DATOS_INVALIDOS'; end if;
  if p_fmt='fisica' and coalesce((cf->>'fis')::boolean,true)=false then raise exception 'DATOS_INVALIDOS'; end if;
  if p_kind in ('servicio','curso') and coalesce((cf->>'svc')::boolean,true)=false then raise exception 'DATOS_INVALIDOS'; end if;
  if p_kind='monto' and not (round(p_amount) in (select jsonb_array_elements_text(coalesce(cf->'montos','[15000,25000,40000]'))::numeric)
     or (coalesce((cf->>'libre')::boolean,true) and round(p_amount)>=coalesce(nullif(cf->>'min','')::numeric,10000))) then raise exception 'MONTO'; end if;
  return public.gc_new_(p_kind,p_product,p_course,p_amount,p_de,p_para,p_msg,p_tel,p_fmt,p_pay,false);
end $$;
drop function if exists public.gc_admin_new(text,uuid,numeric,text,text,text,text,text);
create or replace function public.gc_admin_new(p_kind text, p_product uuid, p_amount numeric, p_de text, p_para text, p_msg text, p_tel text, p_fmt text, p_course text default null, p_days int default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
begin if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if; return public.gc_new_(p_kind,p_product,p_course,p_amount,p_de,p_para,p_msg,p_tel,p_fmt,'studio',true,greatest(0,coalesce(p_days,0))); end $$;

create or replace function public.gc_view(p_code text) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('code',code,'kind',kind,'svc',svc,'product_id',product_id,'course',course,'amount',amount,'balance',balance,'de',de,'para',para,'msg',msg,'fmt',fmt,'expires_at',expires_at,
    'status',case when status='activa' and expires_at is not null and expires_at<now() then 'vencida' else status end)
  from public.gift_cards where code=upper(trim(p_code)) $$;

create or replace function public.gc_exp(p_id uuid, p_days int) returns boolean language plpgsql security definer set search_path to 'public' as $$
begin if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  update public.gift_cards set expires_at=case when coalesce(p_days,0)>0 then now()+make_interval(days=>p_days) end where id=p_id; return found; end $$;

-- place_booking: un servicio regalado cubre ese servicio completo (aunque haya cambiado el precio)
-- (ya aplicado arriba en place_booking FINAL)

-- aca_join con gift card
drop function if exists public.aca_join(text,text,text,text,text);
create or replace function public.aca_join(p_course text, p_name text, p_tel text, p_email text, p_mode text, p_gc text default null) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c jsonb; n int; due numeric; pr numeric; dep numeric; g public.gift_cards%rowtype; gamt numeric := 0;
begin
  select x into c from public.settings s, jsonb_array_elements(coalesce(s.biz->'aca'->'items','[]')) x where s.id=1 and x->>'id'=p_course;
  if c is null then raise exception 'CURSO_INEXISTENTE'; end if;
  if p_mode not in ('sena','total','aviso','gift') or length(trim(coalesce(p_name,'')))<2 or length(regexp_replace(coalesce(p_tel,''),'\D','','g'))<8 then raise exception 'DATOS_INVALIDOS'; end if;
  pr := coalesce(nullif(c->>'pr','')::numeric,0); dep := coalesce(nullif(c->>'dep','')::numeric,0);
  if p_mode<>'aviso' then
    if coalesce(c->>'s','')<>'abierto' then raise exception 'NO_ABIERTO'; end if;
    perform pg_advisory_xact_lock(7012);
    select count(*) into n from public.aca_insc where course=p_course and mode<>'aviso' and status<>'cancelada';
    if coalesce(nullif(c->>'cup','')::int,0)>0 and n>=(c->>'cup')::int then raise exception 'SIN_CUPO'; end if;
    if p_gc is not null then
      select * into g from public.gift_cards where code=upper(trim(p_gc)) for update;
      if not found or g.status<>'activa' or g.balance<=0 or (g.expires_at is not null and g.expires_at<now()) then raise exception 'GIFT_INVALIDA'; end if;
      gamt := least(pr, case when g.kind='curso' and g.course=p_course then pr else g.balance end);
    end if;
  end if;
  if p_mode='gift' and gamt<pr then raise exception 'GIFT_INVALIDA'; end if;
  due := case p_mode when 'total' then pr-gamt when 'sena' then ceil((pr-gamt)*dep/100) else 0 end;
  insert into public.aca_insc(course,name,tel,email,mode,due,gc,gca) values(p_course,left(trim(p_name),60),left(p_tel,20),left(coalesce(p_email,''),80),p_mode,due,g.code,gamt);
  if gamt>0 then update public.gift_cards set balance=greatest(0,balance-gamt), uses=uses||jsonb_build_array(jsonb_build_object('a',gamt,'note','Academia: '||coalesce(c->>'t',''),'at',now())) where id=g.id; end if;
  return jsonb_build_object('ok',true,'due',due);
end $$;
grant execute on function public.gc_buy(text,uuid,numeric,text,text,text,text,text,text,text), public.gc_view(text), public.aca_join(text,text,text,text,text,text) to anon, authenticated;
revoke all on function public.gc_admin_new(text,uuid,numeric,text,text,text,text,text,text,int), public.gc_exp(uuid,int) from public, anon;
grant execute on function public.gc_admin_new(text,uuid,numeric,text,text,text,text,text,text,int), public.gc_exp(uuid,int) to authenticated;

-- ===================== v10: costo de la gift card impresa + academia con galería =====================
-- (la galería de cada curso se guarda en settings.biz.aca.items[].imgs; las fotos van al bucket media/academia/<curso>/)
alter table public.gift_cards add column if not exists charge numeric;
drop function if exists public.gc_buy(text,uuid,numeric,text,text,text,text,text,text,text);
create or replace function public.gc_buy(p_kind text, p_product uuid, p_amount numeric, p_de text, p_para text, p_msg text, p_tel text, p_fmt text, p_pay text, p_course text default null, p_charge numeric default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare cf jsonb := public.gc_cfg(); r jsonb; fc numeric := 0;
begin
  if not public.gc_on() then raise exception 'DESACTIVADAS'; end if;
  if p_pay not in ('transfer','mp') or (p_pay='mp' and not public.perm_on('mp')) then raise exception 'DATOS_INVALIDOS'; end if;
  if length(regexp_replace(coalesce(p_tel,''),'\D','','g'))<8 then raise exception 'DATOS_INVALIDOS'; end if;
  if length(coalesce(p_msg,''))>60 or length(coalesce(p_de,''))>22 or length(coalesce(p_para,''))>22 then raise exception 'DATOS_INVALIDOS'; end if;
  if p_fmt='fisica' and coalesce((cf->>'fis')::boolean,true)=false then raise exception 'DATOS_INVALIDOS'; end if;
  if p_kind in ('servicio','curso') and coalesce((cf->>'svc')::boolean,true)=false then raise exception 'DATOS_INVALIDOS'; end if;
  if p_kind='monto' and not (round(p_amount) in (select jsonb_array_elements_text(coalesce(cf->'montos','[15000,25000,40000]'))::numeric)
     or (coalesce((cf->>'libre')::boolean,true) and round(p_amount)>=coalesce(nullif(cf->>'min','')::numeric,10000))) then raise exception 'MONTO'; end if;
  r := public.gc_new_(p_kind,p_product,p_course,p_amount,p_de,p_para,p_msg,p_tel,p_fmt,p_pay,false);
  if p_fmt='fisica' then fc := greatest(0,round(coalesce(nullif(cf->>'fisCost','')::numeric,2000))); end if;
  update public.gift_cards set charge=amount+fc where code=r->>'code';
  return r||jsonb_build_object('charge',(r->>'amount')::numeric+fc);
end $$;
grant execute on function public.gc_buy(text,uuid,numeric,text,text,text,text,text,text,text,numeric) to anon, authenticated;
-- Reseñas: el studio todavía no tiene ficha en Google Maps. Cuando la tenga, cargar el link de reseñas en Negocio → Página del studio → Reseñas.
-- ===================== v11 (archivos, no SQL) =====================
-- Íconos nuevos con el logo de letras: lm2-icon-512.png, lm2-icon-192.png, lm2-icon-maskable.png, lm2-apple.png, lm2-favicon.png, lm2-badge.png, manifest2.webmanifest.
-- Al aprobar: en sw.js cambiar icon:'icon.png',badge:'badge.png' por icon:'lm2-icon-192.png',badge:'lm2-badge.png'.

-- ===================== v12: copia de seguridad + avisos push de las novedades =====================
create or replace function public.backup_data() returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object(
    'version',2,'generated_at',now(),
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
    'waitlist',coalesce((select jsonb_agg(to_jsonb(t)) from public.waitlist t),'[]'),
    'clients',coalesce((select jsonb_agg(to_jsonb(t)) from public.clients t),'[]'),
    'aca_insc',coalesce((select jsonb_agg(to_jsonb(t)) from public.aca_insc t),'[]'),
    'gift_cards',coalesce((select jsonb_agg(to_jsonb(t)) from public.gift_cards t),'[]'),
    'admins',coalesce((select jsonb_agg(jsonb_build_object('email',u.email,'rol',o.rol,'since',o.created_at)) from public.owners o join auth.users u on u.id=o.user_id),'[]')
  ) $$;

create or replace function public.trg_push_new() returns trigger language plpgsql security definer set search_path to 'public','extensions' as $$
declare c record; body jsonb;
begin
  select * into c from public.push_cfg where id=1;
  if not found then return new; end if;
  if tg_table_name='aca_insc' then
    body := jsonb_build_object('kind','aca','name',new.name,'mode',new.mode,'course',coalesce((select x->>'t' from public.settings s, jsonb_array_elements(coalesce(s.biz->'aca'->'items','[]')) x where s.id=1 and x->>'id'=new.course),'Academia'));
  elsif tg_table_name='waitlist' then
    body := jsonb_build_object('kind','wl','name',new.name,'service',new.service);
  elsif tg_table_name='gift_cards' then
    if new.status<>'pendiente' then return new; end if;
    body := jsonb_build_object('kind','gift','de',new.de,'para',new.para,'total',coalesce(new.charge,new.amount));
  else return new; end if;
  perform net.http_post(url:=c.url, headers:=jsonb_build_object('Content-Type','application/json','x-push-secret',c.secret), body:=body);
  return new;
exception when others then return new;
end $$;
drop trigger if exists push_new_aca on public.aca_insc;
create trigger push_new_aca after insert on public.aca_insc for each row execute function public.trg_push_new();
drop trigger if exists push_new_wl on public.waitlist;
create trigger push_new_wl after insert on public.waitlist for each row execute function public.trg_push_new();
-- gift_cards: el cargo (charge) se completa después del insert, por eso el aviso va en update de charge o en insert si ya viene
drop trigger if exists push_new_gift on public.gift_cards;
create trigger push_new_gift after insert on public.gift_cards for each row execute function public.trg_push_new();

-- ===================== PRÓXIMA APROBACIÓN (v13 + v14) — APLICAR TODO ESTE BLOQUE =====================
-- v13: permisos del Propietario también en el servidor
create or replace function public.gc_on() returns boolean language sql stable security definer set search_path to 'public' as $$
  select public.perm_on('gc') and coalesce((select (biz->'mods'->>'gc')::boolean from public.settings where id=1),true) $$;
create or replace function public.wl_add(p_name text, p_tel text, p_product uuid, p_day date, p_slot text) returns boolean language plpgsql security definer set search_path to 'public' as $$
declare pr public.products%rowtype;
begin
  if not public.perm_on('turnos') or not public.perm_on('wl') then raise exception 'DESACTIVADO'; end if;
  if length(trim(coalesce(p_name,'')))<2 or length(regexp_replace(coalesce(p_tel,''),'\D','','g'))<8 then raise exception 'DATOS_INVALIDOS'; end if;
  if (select count(*) from public.waitlist where created_at>now()-interval '1 hour')>60 then raise exception 'DEMASIADOS'; end if;
  select * into pr from public.products where id=p_product;
  insert into public.waitlist(name,tel,product_id,service,day,slot) values(left(trim(p_name),60),left(p_tel,20),pr.id,coalesce(pr.name,''),p_day,case when p_slot in ('mañana','tarde','noche') then p_slot else 'cualquiera' end);
  return true;
end $$;
-- aca_join: agregar al comienzo del cuerpo actual (v8_v10)  →  if not public.perm_on('aca') then raise exception 'DESACTIVADO'; end if;
-- (se aplica con un create or replace del cuerpo vigente + esa línea)

-- v14: gestión del turno por la clienta (link), fotos privadas
alter table public.bookings add column if not exists mtok text, add column if not exists cxl_by text, add column if not exists moved_at timestamptz;
alter table public.bookings alter column mtok set default upper(substr(md5(random()::text||clock_timestamp()::text),1,10));
update public.bookings set mtok=upper(substr(md5(random()::text||id::text),1,10)) where mtok is null;
create unique index if not exists bookings_mtok_key on public.bookings(mtok);
-- place_booking: devolver los links (toks) y respetar el permiso de clientas frecuentes
--   en el return agregar: 'toks',(select coalesce(jsonb_agg(bb.mtok order by bb.starts_at),'[]') from public.bookings bb where bb.order_id=oid)
--   al validar vip agregar: if p_mode='vip' and not public.perm_on('vip') then raise exception 'LINK_INVALIDO'; end if;
create or replace function public.bk_self() returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('on',false,'h',24,'mv',true,'cx',true,'txt','Si cancelás el turno, la seña no se devuelve.')||coalesce(public.bk_cfg()->'self','{}'::jsonb) $$;
create or replace function public.bk_my(p_tok text) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('service',b.service,'product_id',b.product_id,'starts_at',b.starts_at,'ends_at',b.ends_at,'status',b.status,'pro',coalesce(p.pro,''),
    'pay_mode',b.pay_mode,'due',b.due,'price',b.price,'moved',b.moved_at is not null,'self',case when public.perm_on('turnos') then public.bk_self() else '{"on":false}'::jsonb end)
  from public.bookings b left join public.products p on p.id=b.product_id where b.mtok=upper(trim(p_tok)) and length(trim(p_tok))>=8 $$;
create or replace function public.bk_self_ok(b public.bookings, k text) returns void language plpgsql stable security definer set search_path to 'public' as $$
declare s jsonb := public.bk_self();
begin
  if not public.perm_on('turnos') or coalesce((s->>'on')::boolean,false)=false or coalesce((s->>k)::boolean,true)=false then raise exception 'NO_PERMITIDO'; end if;
  if b.status not in ('pendiente','reservado') then raise exception 'NO_PERMITIDO'; end if;
  if now() > b.starts_at - make_interval(hours => coalesce(nullif(s->>'h','')::int,24)) then raise exception 'FUERA_DE_PLAZO'; end if;
end $$;
create or replace function public.bk_cancel_my(p_tok text) returns boolean language plpgsql security definer set search_path to 'public','extensions' as $$
declare b public.bookings%rowtype; c record;
begin
  select * into b from public.bookings where mtok=upper(trim(p_tok)) for update;
  if not found then raise exception 'NO_EXISTE'; end if;
  perform public.bk_self_ok(b,'cx');
  update public.bookings set status='cancelado', cxl_by='clienta' where id=b.id;
  begin select * into c from public.push_cfg where id=1;
    if found then perform net.http_post(url:=c.url, headers:=jsonb_build_object('Content-Type','application/json','x-push-secret',c.secret),
      body:=jsonb_build_object('kind','cxl','name',b.customer->>'n','service',b.service,'when',to_char(b.starts_at at time zone 'America/Argentina/Buenos_Aires','DD/MM HH24:MI'))); end if;
  exception when others then null; end;
  return true;
end $$;
create or replace function public.bk_move_my(p_tok text, p_start timestamptz) returns boolean language plpgsql security definer set search_path to 'public','extensions' as $$
declare b public.bookings%rowtype; e timestamptz; c record;
begin
  select * into b from public.bookings where mtok=upper(trim(p_tok)) for update;
  if not found then raise exception 'NO_EXISTE'; end if;
  perform public.bk_self_ok(b,'mv');
  e := p_start + (b.ends_at - b.starts_at);
  if not public.bk_slot_ok(p_start,e,b.pro) then raise exception 'TURNO_NO_DISPONIBLE'; end if;
  begin
    update public.bookings set starts_at=p_start, ends_at=e, moved_at=now() where id=b.id;
  exception when exclusion_violation then raise exception 'TURNO_OCUPADO';
  end;
  begin select * into c from public.push_cfg where id=1;
    if found then perform net.http_post(url:=c.url, headers:=jsonb_build_object('Content-Type','application/json','x-push-secret',c.secret),
      body:=jsonb_build_object('kind','move','name',b.customer->>'n','service',b.service,'when',to_char(p_start at time zone 'America/Argentina/Buenos_Aires','DD/MM HH24:MI'))); end if;
  exception when others then null; end;
  return true;
end $$;
grant execute on function public.bk_my(text), public.bk_cancel_my(text), public.bk_move_my(text,timestamptz) to anon, authenticated;
revoke all on function public.bk_self_ok(public.bookings,text) from public, anon, authenticated;
-- si cancela la clienta no se devuelve la gift card / seña
create or replace function public.gc_refund_t() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  if coalesce(OLD.gca,0)>0 and OLD.gc is not null and OLD.status in ('pendiente','reservado') and NEW.status in ('cancelado','vencido') and coalesce(NEW.cxl_by,'')<>'clienta' then
    update public.gift_cards set balance=balance+OLD.gca, uses=uses||jsonb_build_array(jsonb_build_object('a',-OLD.gca,'note','Devuelto por turno cancelado','at',now())) where code=OLD.gc;
    NEW.gca := 0;
  end if; return NEW; end $$;
-- fotos de clientas en carpeta privada
insert into storage.buckets(id,name,public) values('privado','privado',false) on conflict (id) do update set public=false;
drop policy if exists priv_sel on storage.objects; create policy priv_sel on storage.objects for select to authenticated using (bucket_id='privado' and public.is_owner());
drop policy if exists priv_ins on storage.objects; create policy priv_ins on storage.objects for insert to authenticated with check (bucket_id='privado' and public.is_owner());
drop policy if exists priv_del on storage.objects; create policy priv_del on storage.objects for delete to authenticated using (bucket_id='privado' and public.is_owner());
-- notify-order: sumar ramas kind 'cxl' («🙋 Turno cancelado por la clienta») y 'move' («🔁 Turno cambiado por la clienta»)
-- archivos: /turno/index.html y /turno/demo/index.html (redirigen a /?turno=TOKEN); img/og-studio.jpg

-- ============================================================
-- AJUSTES DE SEGURIDAD Y VELOCIDAD (revisión 05/12) — APLICAR JUNTO CON EL BLOQUE ANTERIOR
-- No cambian nada de lo que se ve; cierran puertas y aceleran consultas.
-- ============================================================
-- funciones internas de triggers: nadie de afuera las puede llamar
revoke execute on function public.gc_refund_t() from anon, authenticated, public;
revoke execute on function public.trg_push_new() from anon, authenticated, public;
revoke execute on function public.guard_invite_rol() from anon, authenticated, public;
-- search_path fijo
alter function public.bk_pk set search_path = public;
alter function public.bk_no_overlap set search_path = public;
alter function public.gc_code set search_path = public;
-- índices
create index if not exists bookings_order_id_idx on public.bookings(order_id);
create index if not exists delivery_events_courier_idx on public.delivery_events(courier_id);
-- owners_self: evaluar auth.uid() una sola vez (revisar la definición actual antes de recrearla)
-- select pg_get_expr(polqual,polrelid) from pg_policy where polname='owners_self';

-- ============================================================
-- v18 (06/12): «No vino», cupones, fidelidad — APLICAR JUNTO CON LOS BLOQUES ANTERIORES
-- (cumpleaños, cuidados y datos para Google no necesitan cambios en la base)
-- ============================================================
-- «No vino»
alter table public.bookings drop constraint if exists bookings_status_check;
alter table public.bookings add constraint bookings_status_check check (status = any (array['pendiente','reservado','completado','cancelado','vencido','bloqueado','ausente']));
-- bk_set: en la línea de validación agregar 'ausente':
--   if p_status not in ('pendiente','reservado','completado','cancelado','ausente') then raise exception 'ESTADO_INVALIDO'; end if;
--   (el resto del cuerpo vigente queda igual; revisar que la versión vigente sea la que devuelve la gift card al cancelar)

-- Cupones (los códigos no se ven en la página: viven en su propia tabla)
create table if not exists public.coupons(code text primary key, pct int not null check (pct between 1 and 90), exp date, svc uuid[], active boolean not null default true, uses int not null default 0, created_at timestamptz not null default now());
alter table public.coupons enable row level security;
revoke all on public.coupons from anon, authenticated;
create or replace function public.cup_list() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('c',code,'p',pct,'x',exp,'s',svc,'on',active,'u',uses) order by created_at desc) from public.coupons),'[]'::jsonb);
end $$;
create or replace function public.cup_save(p_list jsonb) returns boolean language plpgsql security definer set search_path to 'public' as $$
declare x jsonb;
begin
  if not public.is_owner() then raise exception 'NO_AUTORIZADO'; end if;
  if jsonb_typeof(p_list)<>'array' or jsonb_array_length(p_list)>100 then raise exception 'INVALIDO'; end if;
  delete from public.coupons where code not in (select upper(e->>'c') from jsonb_array_elements(p_list) e);
  for x in select * from jsonb_array_elements(p_list) loop
    insert into public.coupons(code,pct,exp,svc,active,uses) values(upper(x->>'c'),(x->>'p')::int,nullif(x->>'x','')::date,
      case when jsonb_typeof(x->'s')='array' and jsonb_array_length(x->'s')>0 then array(select jsonb_array_elements_text(x->'s'))::uuid[] end,coalesce((x->>'on')::boolean,true),coalesce((x->>'u')::int,0))
    on conflict(code) do update set pct=excluded.pct, exp=excluded.exp, svc=excluded.svc, active=excluded.active;
  end loop;
  return true;
end $$;
create or replace function public.cup_check(p_code text, p_pids uuid[]) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare c public.coupons%rowtype; el uuid[];
begin
  if not public.perm_on('cup') then return jsonb_build_object('ok',false,'why','NO'); end if;
  select * into c from public.coupons where code=upper(trim(p_code)) and active;
  if not found then return jsonb_build_object('ok',false,'why','NO'); end if;
  if c.exp is not null and c.exp < (now() at time zone 'America/Argentina/Buenos_Aires')::date then return jsonb_build_object('ok',false,'why','VENCIDO'); end if;
  el := array(select u from unnest(p_pids) u where c.svc is null or u = any(c.svc));
  if coalesce(array_length(el,1),0)=0 then return jsonb_build_object('ok',false,'why','SERVICIO'); end if;
  return jsonb_build_object('ok',true,'c',c.code,'p',c.pct,'pids',to_jsonb(el));
end $$;
revoke execute on function public.cup_list(), public.cup_save(jsonb) from anon, public;
grant execute on function public.cup_list(), public.cup_save(jsonb) to authenticated;
grant execute on function public.cup_check(text,uuid[]) to anon, authenticated;

-- place_booking FINAL v18: + cupón + links (toks) + permiso de clientas frecuentes
drop function if exists public.place_booking(text,text,jsonb,jsonb,text,text);
create or replace function public.place_booking(p_pay text, p_mode text, p_customer jsonb, p_items jsonb, p_vip text default null, p_gc text default null, p_cup text default null)
 returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare c jsonb := public.bk_cfg(); it jsonb; pr public.products%rowtype; s timestamptz; e timestamptz; dur int;
  pct numeric := least(100,greatest(0,coalesce(nullif(c->>'dep','')::numeric,30))); full_t numeric := 0; due_t numeric := 0; d numeric; vp numeric;
  lines jsonb := '[]'::jsonb; v_no text; oid uuid; vipname text; n int := 0; g public.gift_cards%rowtype; gamt numeric := 0; rest_t numeric; left_g numeric; left_d numeric; b record;
  cu public.coupons%rowtype;
begin
  if not public.perm_on('turnos') then raise exception 'TURNOS_DESACTIVADOS'; end if;
  if p_mode not in ('sena','total','vip','gift') then raise exception 'ELEGI_PAGO'; end if;
  if p_mode='vip' then
    if not public.perm_on('vip') then raise exception 'LINK_INVALIDO'; end if;
    select name into vipname from public.vip_links where token=p_vip and active;
    if vipname is null then raise exception 'LINK_INVALIDO'; end if;
  end if;
  if p_cup is not null and p_mode<>'vip' then
    select * into cu from public.coupons where code=upper(trim(p_cup)) and active for update;
    if not found or not public.perm_on('cup') or (cu.exp is not null and cu.exp < (now() at time zone 'America/Argentina/Buenos_Aires')::date) then raise exception 'CUPON_INVALIDO'; end if;
  end if;
  if p_gc is not null and p_mode<>'vip' then
    select * into g from public.gift_cards where code=upper(trim(p_gc)) for update;
    if not found or g.status<>'activa' or g.balance<=0 or (g.expires_at is not null and g.expires_at<now()) then raise exception 'GIFT_INVALIDA'; end if;
  elsif p_mode='gift' then raise exception 'GIFT_INVALIDA';
  end if;
  if p_mode in ('sena','total') and p_pay not in ('mp','transfer') then raise exception 'PEDIDO_INVALIDO'; end if;
  if p_pay='mp' and not public.perm_on('mp') then raise exception 'PEDIDO_INVALIDO'; end if;
  if p_mode='sena' and pct<=0 then raise exception 'ELEGI_PAGO'; end if;
  if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>10 then raise exception 'PEDIDO_INVALIDO'; end if;
  if jsonb_typeof(p_customer)<>'object' or length(p_customer::text)>4000 then raise exception 'PEDIDO_INVALIDO'; end if;
  if coalesce(p_customer->>'n','')='' or coalesce(p_customer->>'te','')='' then raise exception 'PEDIDO_INVALIDO'; end if;
  perform public.bk_expire();
  insert into public.orders(no,total,pay,customer,items) values('t'||left(replace(gen_random_uuid()::text,'-',''),12),0,case when p_mode in ('vip','gift') then p_mode else p_pay end,p_customer,'[]') returning id into oid;
  for it in select * from jsonb_array_elements(p_items) loop
    select * into pr from public.products where id=(it->>'id')::uuid and active;
    if not found then raise exception 'PRODUCTO_NO_DISPONIBLE'; end if;
    if pr.price<=0 then raise exception 'SIN_PRECIO: %',pr.name; end if;
    vp := case when cu.code is not null and (cu.svc is null or pr.id = any(cu.svc)) then round(pr.price*(100-cu.pct)/100) else pr.price end;
    dur := greatest(5,coalesce(nullif(c->'dur'->>(pr.id::text),'')::int,60));
    s := (it->>'s')::timestamptz; e := s + make_interval(mins => dur);
    if not public.bk_slot_ok(s,e,public.bk_pk(pr.pro)) then raise exception 'TURNO_NO_DISPONIBLE: %',pr.name; end if;
    d := case p_mode when 'total' then vp when 'sena' then ceil(vp*pct/100) else 0 end;
    begin
      insert into public.bookings(order_id,product_id,service,starts_at,ends_at,status,pay_mode,price,due,customer,vip,pro)
      values(oid,pr.id,pr.name,s,e,'pendiente',p_mode,vp,d,
             jsonb_build_object('n',trim(coalesce(p_customer->>'n','')||' '||coalesce(p_customer->>'a','')),'te',p_customer->>'te','em',p_customer->>'em'),
             case when p_mode='vip' then p_vip end, public.bk_pk(pr.pro));
    exception when exclusion_violation then raise exception 'TURNO_OCUPADO: %',pr.name;
    end;
    full_t := full_t + vp; due_t := due_t + d; n := n + 1;
    lines := lines || jsonb_build_array(jsonb_build_object('id',pr.id,'n',pr.name,'pro',pr.pro,'c','','t',to_char(s at time zone 'America/Argentina/Buenos_Aires','DD/MM HH24:MI'),'q',1,'p',vp,'s',s,'e',e));
  end loop;
  v_no := nextval('public.orders_no_seq')::text;
  if g.id is not null then
    gamt := least(full_t, greatest(g.balance, case when g.kind='servicio' then coalesce((select max(bb.price) from public.bookings bb where bb.order_id=oid and bb.product_id=g.product_id),0) else 0 end));
    rest_t := full_t - gamt;
    if p_mode='gift' and rest_t>0 then raise exception 'GIFT_NO_ALCANZA'; end if;
    due_t := case p_mode when 'total' then rest_t when 'sena' then ceil(rest_t*pct/100) else 0 end;
    left_g := gamt; left_d := due_t;
    for b in select bb.id, bb.price from public.bookings bb where bb.order_id=oid order by bb.starts_at loop
      update public.bookings set gc=g.code, gca=least(left_g,b.price), due=least(left_d, b.price-least(left_g,b.price)) where id=b.id;
      left_d := left_d - least(left_d, b.price-least(left_g,b.price)); left_g := left_g - least(left_g,b.price);
    end loop;
    update public.gift_cards set balance=greatest(0,balance-gamt), uses=uses||jsonb_build_array(jsonb_build_object('a',gamt,'no',v_no,'at',now())) where id=g.id;
  end if;
  if cu.code is not null then update public.coupons set uses=uses+1 where code=cu.code; end if;
  update public.orders set no=v_no, total=due_t, items=lines,
    customer=p_customer||jsonb_build_object('bk',jsonb_build_object('mode',p_mode,'full',full_t,'due',due_t,'vip',vipname,'gc',g.code,'gca',gamt,'cup',cu.code,'cupp',cu.pct))
  where id=oid;
  if p_mode='vip' then update public.vip_links set uses=uses+1 where token=p_vip; end if;
  update public.orders set wa_sent_at=now() where id=oid;
  return jsonb_build_object('ok',true,'no',v_no,'full',full_t,'due',due_t,'gc',gamt,'hold',coalesce(nullif(c->>'hold','')::numeric,24),
    'toks',(select coalesce(jsonb_agg(bb.mtok order by bb.starts_at),'[]'::jsonb) from public.bookings bb where bb.order_id=oid));
end $function$;
grant execute on function public.place_booking(text,text,jsonb,jsonb,text,text,text) to anon, authenticated;

-- bk_my con la tarjeta de fidelidad (reemplaza la versión v14 de arriba)
create or replace function public.bk_my(p_tok text) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('service',b.service,'product_id',b.product_id,'starts_at',b.starts_at,'ends_at',b.ends_at,'status',b.status,'pro',coalesce(p.pro,''),
    'pay_mode',b.pay_mode,'due',b.due,'price',b.price,'moved',b.moved_at is not null,'self',case when public.perm_on('turnos') then public.bk_self() else '{"on":false}'::jsonb end,
    'fid',case when public.perm_on('fid') and coalesce((st.biz->'mods'->>'fid')::boolean,false) then jsonb_build_object(
        'n',coalesce(nullif(st.biz->'bk'->'fid'->>'n','')::int,5),'txt',coalesce(st.biz->'bk'->'fid'->>'txt','20% de descuento en este turno'),
        'c',(select count(*) from public.bookings x where right(regexp_replace(coalesce(x.customer->>'te',''),'\D','','g'),10)=right(regexp_replace(coalesce(b.customer->>'te',''),'\D','','g'),10)
              and x.id<>b.id and (x.status='completado' or (x.status='reservado' and x.ends_at<=now())))) end)
  from public.bookings b left join public.products p on p.id=b.product_id cross join lateral (select biz from public.settings where id=1) st
  where b.mtok=upper(trim(p_tok)) and length(trim(p_tok))>=8 $$;
