begin;

-- Audited legacy cancellations only. No invoice, payment, nail-polish or date
-- value is changed by this migration.
do $$
declare
  org constant uuid := '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c';
  legacy_refs constant text[] := array[
    '000000594','000000625','000000648','000000681','000000726',
    '000000728','000000754','000000773','000000850','000000874'
  ];
begin
  if not exists (select 1 from public.organizations where id = org) then
    raise exception 'audited organization is missing';
  end if;
  if exists (
    select 1 from unnest(legacy_refs) ref
    where not exists (select 1 from public.facturas_maestras f
      where f.organization_id = org and f.ref_fact = ref)
  ) then
    raise exception 'audited legacy invoice is missing';
  end if;
  if exists (select 1 from public.facturas_maestras f
    where f.organization_id = org and f.ref_fact = any(legacy_refs)
      and f.operational_status not in ('pending_verification', 'cancelled')) then
    raise exception 'legacy invoice has an unexpected operational status';
  end if;
  if exists (
    select 1 from unnest(legacy_refs) ref
    where not exists (select 1 from public.invoice_cancellation_audit a
      where a.organization_id = org and a.factura_id = ref
        and a.source = 'legacy_seller_migration'
        and a.previous_seller in ('ANUL', 'ANULADA')
        and a.new_status = 'pending_verification')
  ) then
    raise exception 'legacy cancellation evidence is incomplete';
  end if;
  if exists (
    select 1 from public.invoice_cancellation_audit legacy
    join public.invoice_cancellation_audit later
      on later.organization_id = legacy.organization_id
     and later.factura_id = legacy.factura_id
     and later.changed_at > legacy.changed_at
     and later.new_status = 'normal'
    where legacy.organization_id = org
      and legacy.factura_id = any(legacy_refs)
      and legacy.source = 'legacy_seller_migration') then
    raise exception 'legacy invoice has a later reactivation';
  end if;
end;
$$;

-- Legacy rows have no trustworthy structured cancellation method/date. Keep
-- those fields null rather than inventing metadata; new cancellations still
-- use the structured metadata branch.
alter table public.facturas_maestras
  drop constraint if exists facturas_maestras_cancellation_fields_check;
alter table public.facturas_maestras
  add constraint facturas_maestras_cancellation_fields_check
  check (
    (operational_status = 'cancelled' and (
      (cancellation_method in ('sri', 'credit_note')
        and cancellation_confirmed_at is not null
        and (cancellation_method = 'sri'
          or nullif(btrim(credit_note_number), '') is not null))
      or (cancellation_method is null
        and cancellation_confirmed_at is null
        and credit_note_number is null)))
    or (operational_status <> 'cancelled'
      and cancellation_method is null
      and cancellation_confirmed_at is null
      and credit_note_number is null)
  );

create or replace function public.enforce_invoice_cancellation_invariants()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and old.operational_status = 'cancelled'
    and new.operational_status <> 'cancelled' then
    raise exception 'cancelled invoice % cannot be reactivated', old.ref_fact;
  end if;
  return new;
end;
$$;

create or replace function public.enforce_report_cancellation_invariants()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  old_cancelled boolean := false;
  new_cancelled boolean := false;
begin
  if tg_op = 'UPDATE' then
    select exists (select 1 from public.facturas_maestras f
      where f.organization_id = old.organization_id and f.ref_fact = old.ref_fact
        and f.operational_status = 'cancelled') into old_cancelled;
  end if;
  select exists (select 1 from public.facturas_maestras f
    where f.organization_id = new.organization_id and f.ref_fact = new.ref_fact
      and f.operational_status = 'cancelled') into new_cancelled;

  if tg_op = 'INSERT' and new_cancelled and (
    jsonb_array_length(coalesce(new.abonos, '[]'::jsonb)) > 0
    or cardinality(coalesce(new.numeros_recibo, '{}'::bigint[])) > 0
    or jsonb_array_length(coalesce(new.comentarios_abonos, '[]'::jsonb)) > 0
    or jsonb_array_length(coalesce(new.fechas_abonos, '[]'::jsonb)) > 0
    or coalesce(new.esmaltes, 0) <> 0) then
    raise exception 'cancelled invoice % cannot receive financial history in a new row', new.ref_fact;
  end if;

  if tg_op = 'UPDATE' and (old_cancelled or new_cancelled) and (
    new.organization_id is distinct from old.organization_id
    or new.ref_fact is distinct from old.ref_fact
    or new.nro_fila is distinct from old.nro_fila
    or new.mes_reporte is distinct from old.mes_reporte
    or new.abonos is distinct from old.abonos
    or new.numeros_recibo is distinct from old.numeros_recibo
    or new.comentarios_abonos is distinct from old.comentarios_abonos
    or new.fechas_abonos is distinct from old.fechas_abonos
    or new.esmaltes is distinct from old.esmaltes) then
    raise exception 'cancelled invoice % financial history is immutable', coalesce(old.ref_fact, new.ref_fact);
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_invoice_cancellation_invariants
  on public.facturas_maestras;
create constraint trigger enforce_invoice_cancellation_invariants
after insert or update of operational_status, cancellation_method,
  cancellation_confirmed_at, credit_note_number on public.facturas_maestras
deferrable initially deferred for each row
execute function public.enforce_invoice_cancellation_invariants();

drop trigger if exists enforce_report_cancellation_invariants
  on public.reportes_ventas;
create trigger enforce_report_cancellation_invariants
before insert or update of organization_id, nro_fila, ref_fact, vendedor,
  esmaltes, abonos, numeros_recibo, comentarios_abonos, fechas_abonos,
  mes_reporte on public.reportes_ventas
for each row execute function public.enforce_report_cancellation_invariants();

update public.facturas_maestras
set operational_status = 'cancelled'
where organization_id = '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c'
  and ref_fact in ('000000594','000000625','000000648','000000681','000000726',
                   '000000728','000000754','000000773','000000850','000000874')
  and operational_status = 'pending_verification';

do $$
declare org constant uuid := '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c';
begin
  if not exists (select 1 from public.facturas_maestras f
    where f.organization_id = org and f.ref_fact = '000000898'
      and f.operational_status = 'cancelled')
    and not exists (select 1 from public.facturas_maestras f
      join public.reportes_ventas r on r.organization_id = f.organization_id
        and r.ref_fact = f.ref_fact
      where f.organization_id = org and f.ref_fact = '000000898'
        and f.operational_status = 'normal'
        and upper(trim(coalesce(r.vendedor, ''))) = 'ANULADA') then
    raise exception 'legacy marker evidence for 000000898 is missing';
  end if;
end;
$$;

update public.facturas_maestras
set operational_status = 'cancelled'
where organization_id = '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c'
  and ref_fact = '000000898' and operational_status = 'normal';

update public.reportes_ventas
set vendedor = null
where organization_id = '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c'
  and ref_fact = '000000898'
  and upper(trim(coalesce(vendedor, ''))) in ('ANUL', 'ANULADA');

insert into public.invoice_cancellation_audit
  (organization_id, factura_id, previous_seller, previous_status, new_status,
   source, details)
select '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c', f.ref_fact, null,
       'normal', 'cancelled', 'legacy_cancellation_repair',
       jsonb_build_object('evidence', 'legacy_seller_marker', 'repair_version', '2.6.7+41')
from public.facturas_maestras f
where f.organization_id = '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c'
  and f.ref_fact = '000000898' and f.operational_status = 'cancelled'
  and not exists (select 1 from public.invoice_cancellation_audit a
    where a.organization_id = f.organization_id and a.factura_id = f.ref_fact
      and a.source = 'legacy_cancellation_repair');

insert into public.invoice_cancellation_audit
  (organization_id, factura_id, previous_seller, previous_status, new_status,
   source, details)
select f.organization_id, f.ref_fact, null, 'pending_verification', 'cancelled',
       'legacy_cancellation_repair',
       jsonb_build_object('evidence', 'legacy_seller_migration', 'repair_version', '2.6.7+41')
from public.facturas_maestras f
where f.organization_id = '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c'
  and f.ref_fact in ('000000594','000000625','000000648','000000681','000000726',
                     '000000728','000000754','000000773','000000850','000000874')
  and f.operational_status = 'cancelled'
  and not exists (select 1 from public.invoice_cancellation_audit a
    where a.organization_id = f.organization_id and a.factura_id = f.ref_fact
      and a.source = 'legacy_cancellation_repair');

revoke all on function public.enforce_invoice_cancellation_invariants() from public, anon, authenticated;
revoke all on function public.enforce_report_cancellation_invariants() from public, anon, authenticated;
notify pgrst, 'reload schema';
commit;
