// Run with Node after installing @electric-sql/pglite into .local-tools/sql-test.
import { PGlite } from '../.local-tools/sql-test/node_modules/@electric-sql/pglite/dist/index.js';
import { readFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
const db=new PGlite();
await db.exec(`create role anon; create role authenticated; create schema auth;
create table auth.users(id uuid primary key);
create function auth.uid() returns uuid language sql stable as
 $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create table public.transactions(id uuid primary key,user_id uuid not null references auth.users(id),
title text not null,amount numeric(12,2) not null check(amount>0),category text not null,date date not null,
notes text,merchant text,custom_category_id uuid,source text not null,review_status text not null,
created_at timestamptz default now());
alter table public.transactions enable row level security;
create policy own_read on public.transactions for select using(auth.uid()=user_id);
grant usage on schema public,auth to authenticated;
grant select,insert,update,delete on public.transactions to authenticated;
insert into auth.users values('00000000-0000-0000-0000-000000000001'),('00000000-0000-0000-0000-000000000002');`);
await db.exec(`create table public.groups(id text primary key,created_by_user_id text);
create table public.group_expenses(id text primary key,group_id text,paid_by_member_id text,shares jsonb,settlement_status jsonb,status text);
insert into public.groups values('g','00000000-0000-0000-0000-000000000001');
insert into public.group_expenses values('a','g','friend','{"me":100.25}','{"me":false}','pending'),('b','g','me','{"friend":30}','{"friend":false}','pending');
grant select on groups to authenticated;
grant select,update on group_expenses to authenticated;`);
for (const name of ['20260906000100_trust_sync.sql','20260906000200_ai_quota.sql','20261212000100_payment_details.sql','20261212000200_group_settlement.sql']) {
  await db.exec(await readFile(new URL('../supabase/migrations/'+name,import.meta.url),'utf8'));
}
await db.exec(`set role authenticated; set request.jwt.claim.sub='00000000-0000-0000-0000-000000000001';`);
const migration = await readFile(new URL('../supabase/migrations/20261216000100_expense_time.sql',import.meta.url),'utf8');
const legacyPayload={title:'Fuel',amount:100,category:'food',date:'2026-12-16T14:37:00.000',source:'notification',review_status:'confirmed'};
const owner='00000000-0000-0000-0000-000000000001';
const another='00000000-0000-0000-0000-000000000002';
const fixtureId=n=>('30000000-0000-0000-0000-'+String(n).padStart(12,'0'));
const fixtureOp=n=>('40000000-0000-0000-0000-'+String(n).padStart(12,'0'));
const legacyApply=(n,data,rev=0,operation=n)=>db.query(
 'select public.apply_expense_operation_v2($1::uuid,$2::uuid,$3::bigint,$4::text,$5::jsonb) as result',
 [fixtureOp(operation),fixtureId(n),rev,'upsert',JSON.stringify(data)]);
for (const [n,date] of [[1,legacyPayload.date],[2,'2026-12-16T00:00:00.000'],[3,'2026-12-16'],[4,legacyPayload.date],[5,legacyPayload.date],[6,legacyPayload.date],[7,legacyPayload.date],[8,legacyPayload.date],[9,legacyPayload.date]]) {
  await legacyApply(n,{...legacyPayload,date});
}
await legacyApply(4,{...legacyPayload,date:'2026-12-16'},1,104);
await db.exec('reset role');
await db.query('update public.transaction_receipts set user_id=$1 where entity_id=$2',[another,fixtureId(5)]);
await db.query("update public.transaction_receipts set request=jsonb_set(request,'{payload,date}',to_jsonb('2026-12-15T14:37:00'::text)) where entity_id=$1",[fixtureId(6)]);
await db.query("insert into public.transaction_receipts (operation_id,user_id,entity_id,revision,request) select $1,user_id,entity_id,revision,request from public.transaction_receipts where entity_id=$2",[fixtureOp(107),fixtureId(7)]);
await db.query("update public.transactions set deleted_at=now() where id=$1",[fixtureId(8)]);
await db.query("update public.transaction_receipts set entity_id=$1 where entity_id=$2",[fixtureId(109),fixtureId(9)]);
await db.exec(migration);
const deltaMigration = await readFile(new URL('../supabase/migrations/20261220000100_ledger_delta.sql',import.meta.url),'utf8');
await db.exec(deltaMigration);
const permissions = await readFile(new URL('../supabase/migrations/20261220000200_account_permissions.sql',import.meta.url),'utf8');
await db.exec("grant truncate on public.transactions to authenticated");
await db.exec(permissions);
assert.equal((await db.query("select has_table_privilege('authenticated','public.transactions','truncate') as allowed")).rows[0].allowed,false);
assert.match((await db.query("select qual from pg_policies where tablename='transactions' and policyname='own_read'")).rows[0].qual,/SELECT auth.uid/);
await db.exec("set role anon");
await assert.rejects(db.query('select id from transactions'));
await db.exec("reset role");
await db.exec("set role authenticated; set request.jwt.claim.sub='"+owner+"'; set time zone 'Pacific/Kiritimati'");
await assert.rejects(db.query('select * from transaction_receipts'));
await assert.rejects(db.query('select * from transaction_heads'));
const changed = await db.query('select id,deleted_at from transactions where user_id=$1 and updated_at >= $2 order by id limit 500',[owner,'2000-01-01T00:00:00Z']);
assert.equal(changed.rows.length,9);
assert.ok(changed.rows.find(row=>row.id===fixtureId(8)).deleted_at);
const fixtureClock=async n=>(await db.query("select date::text as day,expense_time::text as clock from transactions where id=$1",[fixtureId(n)])).rows[0];
assert.deepEqual(await fixtureClock(1),{day:'2026-12-16',clock:'14:37:00'});
for (const n of [2,3,4,5,6,7,8,9]) assert.equal((await fixtureClock(n)).clock,null);
assert.equal((await legacyApply(1,legacyPayload)).rows[0].result.revision,1);
assert.equal((await db.query("select count(*)::int as n from transactions where id=$1",[fixtureId(1)])).rows[0].n,1);
await assert.rejects(legacyApply(1,{...legacyPayload,expense_time:null}),/operation_mismatch/);
assert.equal((await legacyApply(2,{...legacyPayload,date:'2026-12-16T00:00:00.000'})).rows[0].result.revision,1);
assert.equal((await fixtureClock(2)).clock,null);
await legacyApply(1,{...legacyPayload,date:'2026-12-16T23:55:00-05:00'},1,101);
await legacyApply(1,legacyPayload);
assert.deepEqual(await fixtureClock(1),{day:'2026-12-16',clock:'23:55:00'});
await legacyApply(1,{...legacyPayload,date:'2026-12-17T00:00:00.000'},2,102);
assert.deepEqual(await fixtureClock(1),{day:'2026-12-17',clock:'00:00:00'});
await legacyApply(1,{...legacyPayload,date:'2026-12-17',notes:'Note only'},3,103);
assert.equal((await fixtureClock(1)).clock,null);
await db.exec('reset role');
await db.query('delete from public.transaction_receipts where entity_id in (select id from transactions where title=$1) or entity_id=$2',['Fuel',fixtureId(109)]);
await db.exec("delete from public.transaction_heads where entity_id in (select id from transactions where title='Fuel'); delete from public.transactions where title='Fuel'");
await db.exec("set role authenticated; set request.jwt.claim.sub='"+owner+"'");
const id='10000000-0000-0000-0000-000000000001';
const op='20000000-0000-0000-0000-000000000001';
const payload={title:'Lunch',amount:250,category:'food',date:'2026-09-05T14:37:00.000',source:'manual',review_status:'confirmed'};
const apply=(operation,revision,kind,data=payload)=>db.query(
 'select public.apply_expense_operation_v2($1::uuid,$2::uuid,$3::bigint,$4::text,$5::jsonb) as result',
 [operation,id,revision,kind,JSON.stringify(data)]);
assert.equal((await apply(op,0,'upsert')).rows[0].result.revision,1);
assert.equal((await apply(op,0,'upsert')).rows[0].result.revision,1);
assert.equal((await db.query('select count(*)::int as n from transactions')).rows[0].n,1);
const clock=async()=> (await db.query("select to_jsonb(t)->>'expense_time' as clock from transactions t")).rows[0].clock;
assert.equal(await clock(),'14:37:00');
await assert.rejects(apply(op,0,'upsert',{...payload,amount:300}));
await assert.rejects(apply('20000000-0000-0000-0000-000000000002',0,'upsert'));
await db.exec(`set request.jwt.claim.sub='00000000-0000-0000-0000-000000000002'`);
assert.equal((await db.query('select count(*)::int as n from transactions')).rows[0].n,0);
await assert.rejects(apply('20000000-0000-0000-0000-000000000003',1,'delete',{}));
await db.exec(`set request.jwt.claim.sub='00000000-0000-0000-0000-000000000001'`);
assert.equal((await apply('20000000-0000-0000-0000-000000000004',1,'delete',{})).rows[0].result.revision,2);
assert.equal((await db.query('select count(*)::int as n from transactions where deleted_at is null')).rows[0].n,0);
await assert.rejects(db.exec(`delete from transactions`));
for(let i=0;i<10;i++) assert.equal((await db.query('select consume_ai_quota() as ok')).rows[0].ok,true);
assert.equal((await db.query('select consume_ai_quota() as ok')).rows[0].ok,false);
const extra={...payload,source:'sms',allocation:{group:null,payer:null,names:{},shares:{},items:[],payments:[{member:'',paise:50,at:'2026-12-01T00:00:00Z'}]}};
const allocate='20000000-0000-0000-0000-000000000005';
assert.equal((await apply(allocate,2,'upsert',extra)).rows[0].result.revision,3);
assert.deepEqual((await db.query('select allocation from transactions')).rows[0].allocation,extra.allocation);
await assert.rejects(apply('20000000-0000-0000-0000-000000000006',3,'upsert',{...extra,allocation:{}}));
await apply('20000000-0000-0000-0000-000000000007',3,'upsert',payload);
await apply(allocate,2,'upsert',extra);
assert.equal((await db.query('select allocation from transactions')).rows[0].allocation,null);
const settle=(n)=>db.query("select public.confirm_group_settlement('g','me','friend',$1)",[n]);
await assert.rejects(settle(7024));
assert.equal((await db.query("select count(*)::int as n from group_expenses where status='pending'")).rows[0].n,2);
await settle(7025);
await assert.rejects(settle(7025));
assert.equal((await db.query("select count(*)::int as n from group_expenses where status='settled'")).rows[0].n,2);
await db.close();
console.log('Backend checks passed: replay, payload mismatch, conflicts, RLS, ownership, tombstones, expense time recovery and edits, direct-write rejection and quota.');
