-- Include tombstones in the per-account time range used by incremental sync.
begin;
create index if not exists transactions_account_updated_idx
  on public.transactions (user_id, updated_at);

-- Mobile clients read their own ledger. Writes go through the revision RPC.
alter table public.transactions enable row level security;
revoke all on public.transactions from public, anon;
revoke insert, update, delete, truncate, references, trigger
  on public.transactions from authenticated;
grant select on public.transactions to authenticated;
revoke all on public.transaction_heads, public.transaction_receipts,
  public.ai_rate_windows from public, anon, authenticated;
revoke execute on function public.apply_expense_operation(uuid,uuid,bigint,text,jsonb)
  from public, anon, authenticated;
revoke execute on function public.apply_expense_operation_v2(uuid,uuid,bigint,text,jsonb)
  from public, anon;
grant execute on function public.apply_expense_operation_v2(uuid,uuid,bigint,text,jsonb)
  to authenticated;
commit;
