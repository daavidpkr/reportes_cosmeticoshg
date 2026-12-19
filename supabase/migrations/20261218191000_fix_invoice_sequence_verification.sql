begin;

-- Recreate the function after the initial deployment's JSON type correction.
create or replace function public.verify_invoice_sequence()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  result jsonb;
begin
  with source as (
    select trim(coalesce(f.ref_fact, '')) reference,
      case when trim(coalesce(f.ref_fact, '')) ~ '^[0-9]+$'
        then coalesce(nullif(ltrim(trim(f.ref_fact), '0'), ''), '0') else null end normalized,
      length(trim(coalesce(f.ref_fact, ''))) reference_width
    from public.facturas_maestras f where f.organization_id = org
  ), valid as (
    select reference, normalized::numeric sequence_number, reference_width from source
    where normalized is not null
  ), unique_values as (
    select sequence_number, max(reference_width) reference_width from valid group by sequence_number
  ), bounds as (
    select min(sequence_number) first_number, max(sequence_number) last_number,
      coalesce(max(reference_width), 1) display_width from unique_values
  ), ordered as (
    select sequence_number, lead(sequence_number) over (order by sequence_number) next_number
    from unique_values
  ), gaps as (
    select jsonb_build_object('start', (sequence_number + 1)::text, 'end', (next_number - 1)::text) item
    from ordered where next_number > sequence_number + 1 order by sequence_number limit 5000
  ), duplicates as (
    select normalized, count(*) amount from source where normalized is not null
    group by normalized having count(*) > 1 order by normalized limit 1000
  ), invalid as (
    select reference from source where reference = '' or normalized is null order by reference limit 1000
  ), master_report as (
    select f.ref_fact from public.facturas_maestras f
    left join public.reportes_ventas r on r.organization_id=f.organization_id and r.ref_fact=f.ref_fact
    where f.organization_id=org and r.ref_fact is null order by f.ref_fact limit 1000
  ), report_master as (
    select r.ref_fact from public.reportes_ventas r
    left join public.facturas_maestras f on f.organization_id=r.organization_id and f.ref_fact=r.ref_fact
    where r.organization_id=org and nullif(trim(coalesce(r.ref_fact,'')),'') is not null
      and f.ref_fact is null order by r.ref_fact limit 1000
  ), duplicate_array as (
    select coalesce(jsonb_agg(jsonb_build_object('reference',normalized,'count',amount) order by normalized),'[]'::jsonb) value from duplicates
  ), invalid_array as (
    select coalesce(jsonb_agg(reference order by reference),'[]'::jsonb) value from invalid
  ), master_report_array as (
    select coalesce(jsonb_agg(ref_fact order by ref_fact),'[]'::jsonb) value from master_report
  ), report_master_array as (
    select coalesce(jsonb_agg(ref_fact order by ref_fact),'[]'::jsonb) value from report_master
  ), counts as (
    select (select count(*) from unique_values) found_count,
      (select coalesce(sum(amount-1),0) from duplicates) duplicate_count
  )
  select jsonb_build_object(
    'first_reference',(select reference from valid order by sequence_number,reference limit 1),
    'last_reference',(select reference from valid order by sequence_number desc,reference desc limit 1),
    'expected_count',case when bounds.first_number is null then '0' else (bounds.last_number-bounds.first_number+1)::text end,
    'found_count',counts.found_count,'duplicate_count',counts.duplicate_count,
    'invalid_references',(select value from invalid_array),
    'missing_intervals',coalesce((select jsonb_agg(item order by item->>'start') from gaps),'[]'::jsonb),
    'master_without_report',(select value from master_report_array),
    'report_without_master',(select value from report_master_array),
    'duplicate_references',(select value from duplicate_array),
    'display_width',coalesce(bounds.display_width,1),'checked_at',clock_timestamp()
  ) into result from bounds,counts;
  return coalesce(result,jsonb_build_object(
    'first_reference',null,'last_reference',null,'expected_count','0','found_count',0,
    'duplicate_count',0,'invalid_references','[]'::jsonb,'missing_intervals','[]'::jsonb,
    'master_without_report','[]'::jsonb,'report_without_master','[]'::jsonb,
    'duplicate_references','[]'::jsonb,'display_width',1,'checked_at',clock_timestamp()));
end; $$;

revoke all on function public.verify_invoice_sequence() from public, anon;
grant execute on function public.verify_invoice_sequence() to authenticated;
commit;
