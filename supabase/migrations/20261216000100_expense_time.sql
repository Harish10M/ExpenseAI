begin;

alter table public.transactions add column expense_time time without time zone;

-- Extract the clock as written, independently of any offset in the input and
-- of the database session time zone. A calendar date alone has no clock.
create function public.expense_payload_wall_time(value text)
returns time without time zone
language sql immutable strict set search_path = '' as $$
  select substring(value from
    '^[0-9]{4}-[0-9]{2}-[0-9]{2}[T ]((?:[01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9](?:\.[0-9]{1,6})?)(?:[Zz]|[+-][0-9]{2}(?::?[0-9]{2})?)?$'
  )::time
$$;
revoke all on function public.expense_payload_wall_time(text) from public, anon, authenticated;

-- Only one matching receipt can prove which upsert produced the current
-- record. Legacy midnight is ambiguous: older clients also encoded date-only
-- rows that way after an edit, so leave those clocks unknown.
with candidates as (
  select t.id, t.user_id, t.revision,
         min(public.expense_payload_wall_time(r.request #>> '{payload,date}')) as clock
    from public.transactions t
    join public.transaction_receipts r
      on r.entity_id=t.id and r.user_id=t.user_id and r.revision=t.revision
     and r.request->>'kind'='upsert'
     and left(r.request #>> '{payload,date}',10)=t.date::text
   where t.deleted_at is null and t.expense_time is null
   group by t.id,t.user_id,t.revision
  having count(*)=1
)
update public.transactions t set expense_time=c.clock
  from candidates c
 where t.id=c.id and t.user_id=c.user_id and t.revision=c.revision
   and c.clock <> time '00:00:00';

create or replace function public.apply_expense_operation_v2(
 operation_id uuid, entity_id uuid, expected_revision bigint, operation_kind text, payload jsonb
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
 result jsonb;
 replay boolean;
begin
 -- Serialize the receipt check with v1. A replay must not manufacture a clock
 -- for a pre-migration operation or rewrite a later edit.
 perform pg_advisory_xact_lock(hashtextextended(entity_id::text,0));
 select exists (
   select 1 from public.transaction_receipts r
    where r.operation_id=apply_expense_operation_v2.operation_id
 ) into replay;
 result := public.apply_expense_operation(operation_id,entity_id,expected_revision,operation_kind,payload);
 if operation_kind='upsert' then
   update public.transactions t set allocation=nullif(payload->'allocation','null'::jsonb)
    where t.id=entity_id and t.user_id=auth.uid() and t.revision=(result->>'revision')::bigint
      and t.allocation is distinct from nullif(payload->'allocation','null'::jsonb);
   if not replay then
     update public.transactions t set expense_time=public.expense_payload_wall_time(payload->>'date')
      where t.id=entity_id and t.user_id=auth.uid() and t.revision=(result->>'revision')::bigint;
   end if;
 end if;
 return result;
end $$;
revoke all on function public.apply_expense_operation_v2(uuid,uuid,bigint,text,jsonb) from public,anon;
grant execute on function public.apply_expense_operation_v2(uuid,uuid,bigint,text,jsonb) to authenticated;
commit;
