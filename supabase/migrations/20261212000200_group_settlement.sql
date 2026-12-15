-- Keep RLS active. The caller must own the group and be able to update each row.
begin;
create or replace function public.confirm_group_settlement(
  target_group text, debtor text, creditor text, expected_paise bigint
) returns void language plpgsql security invoker set search_path='' as $$
declare
  r record;
  other text;
  net bigint := 0;
  states jsonb;
begin
  if debtor is null or creditor is null or debtor=creditor or expected_paise is null
     or expected_paise<=0 or not exists(
       select 1 from public.groups g where g.id::text=target_group and g.created_by_user_id::text=auth.uid()::text
     ) then raise exception 'invalid_settlement'; end if;
  for r in select * from public.group_expenses e where e.group_id::text=target_group
      and e.paid_by_member_id::text in (debtor,creditor) order by e.id for update
  loop
    other := case when r.paid_by_member_id::text=creditor then debtor else creditor end;
    if (r.settlement_status::jsonb->>other)='false' and r.shares::jsonb ? other then
      net := net + round((r.shares::jsonb->>other)::numeric*100)::bigint
             * case when other=debtor then 1 else -1 end;
      states := jsonb_set(r.settlement_status::jsonb,array[other],'true'::jsonb);
      update public.group_expenses set settlement_status=states,
        status=case when exists(select 1 from jsonb_each_text(states) where value='false')
          then 'partiallyPaid' else 'settled' end where id=r.id;
      if not found then raise exception 'settlement_denied'; end if;
    end if;
  end loop;
  if net is distinct from expected_paise then raise exception 'balance_changed'; end if;
end $$;
revoke all on function public.confirm_group_settlement(text,text,text,bigint) from public,anon;
grant execute on function public.confirm_group_settlement(text,text,text,bigint) to authenticated;
commit;
