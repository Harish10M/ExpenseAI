-- Restrict client grants while retaining the app's existing row ownership rules.
begin;
do $permissions$
declare
  t text;
  p record;
  rule text;
  check_rule text;
  allowed constant text[] := array[
    'ai_insights','budgets','coach_goals','coach_profile','custom_categories',
    'emis','financial_goals','goal_contributions','group_expenses','groups',
    'merchant_rules','profiles','salary_history','subscriptions','tax_savings','transactions'
  ];
begin
  for t in select tablename from pg_tables where schemaname='public' and tablename=any(allowed)
  loop
    execute format('revoke all on public.%I from public, anon',t);
    execute format('revoke truncate, references, trigger on public.%I from authenticated',t);
    if t='merchant_rules' then
      grant select on public.merchant_rules to anon;
    end if;
  end loop;

  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable() from public,anon,authenticated;
  end if;

  -- Evaluate the current account once per statement. Only rewrite recognized
  -- predicates. Preserve the policy command, roles and any implicit checks.
  for p in select * from pg_policies where schemaname='public' and tablename=any(allowed)
  loop
    rule := null;
    check_rule := null;
    if p.tablename='group_expenses' and
       regexp_replace(p.qual,'[[:space:]]+',' ','g')='(group_id IN ( SELECT groups.id FROM groups WHERE (groups.created_by_user_id = (auth.uid())::text)))' then
      rule := 'group_id in (select g.id from public.groups g where g.created_by_user_id=(select auth.uid())::text)';
    elsif p.qual in ('(auth.uid() = user_id)','(auth.uid() = id)',
        '(created_by_user_id = (auth.uid())::text)','((user_id IS NULL) OR (auth.uid() = user_id))') then
      rule := replace(p.qual,'auth.uid()','(select auth.uid())');
    end if;
    if p.with_check in ('(auth.uid() = user_id)','(auth.uid() = id)','(created_by_user_id = (auth.uid())::text)') then
      check_rule := replace(p.with_check,'auth.uid()','(select auth.uid())');
    end if;
    if rule is not null or check_rule is not null then
      execute format('alter policy %I on public.%I',p.policyname,p.tablename)
        || coalesce(' using ('||rule||')','')
        || coalesce(' with check ('||check_rule||')','');
    end if;
  end loop;
end $permissions$;
commit;
