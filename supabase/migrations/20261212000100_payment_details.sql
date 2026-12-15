-- Requires trust_sync. Coordinate a client upgrade before enabling v2 writes.
begin;
alter table public.transactions add column if not exists allocation jsonb;
alter table public.transactions drop constraint if exists transactions_source_check;
alter table public.transactions add constraint transactions_source_check
  check (source in ('manual','receipt','notification','sms'));
alter table public.transactions add constraint transactions_allocation_check check (
  allocation is null or (
    category <> 'income' and jsonb_typeof(allocation)='object'
    and allocation ?& array['shares','names','payments','items','group','payer']
    and jsonb_typeof(allocation->'shares')='object'
    and jsonb_typeof(allocation->'names')='object'
    and jsonb_typeof(allocation->'payments')='array'
    and jsonb_typeof(allocation->'items')='array'
    and octet_length(allocation::text)<=131072
  )
);
-- Reuse v1's auth, revision, receipt and advisory lock in the same transaction.
-- On replay the revision predicate prevents an older allocation replacing a newer one.
create or replace function public.apply_expense_operation_v2(
 operation_id uuid, entity_id uuid, expected_revision bigint, operation_kind text, payload jsonb
) returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
 result := public.apply_expense_operation(operation_id,entity_id,expected_revision,operation_kind,payload);
 if operation_kind='upsert' then
   update public.transactions t set allocation=nullif(payload->'allocation','null'::jsonb)
    where t.id=entity_id and t.user_id=auth.uid() and t.revision=(result->>'revision')::bigint
      and t.allocation is distinct from nullif(payload->'allocation','null'::jsonb);
 end if;
 return result;
end $$;
revoke execute on function public.apply_expense_operation(uuid,uuid,bigint,text,jsonb) from authenticated,anon,public;
revoke all on function public.apply_expense_operation_v2(uuid,uuid,bigint,text,jsonb) from public,anon;
grant execute on function public.apply_expense_operation_v2(uuid,uuid,bigint,text,jsonb) to authenticated;
commit;
