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
