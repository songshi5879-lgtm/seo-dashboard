create table public.seo_month_plans (
 month date primary key check(extract(day from month)=1),
 description text not null default '', tasks jsonb not null default '[]' check(jsonb_typeof(tasks)='array'),
 version integer not null default 1
);
alter table public.seo_month_plans enable row level security;
revoke all on public.seo_month_plans from public,anon,authenticated;
grant select on public.seo_month_plans to anon,authenticated;
grant insert,update on public.seo_month_plans to authenticated;
create policy plans_read on public.seo_month_plans for select using(true);
create policy plans_admin on public.seo_month_plans for all to authenticated using((select seo_private.seo_is_admin())) with check((select seo_private.seo_is_admin()));
create table public.seo_month_decisions (
 site_id text references public.seo_sites(id), month date not null check(extract(day from month)=1),
 page_key text not null, status text not null check(status in ('ignored','joined')), reason text,
 primary key(site_id,month,page_key),check(status<>'ignored' or length(trim(reason)) between 1 and 500 and reason is not null)
);
alter table public.seo_month_decisions enable row level security;
revoke all on public.seo_month_decisions from public,anon,authenticated;
grant select,insert,delete on public.seo_month_decisions to authenticated;
create policy decisions_admin on public.seo_month_decisions for all to authenticated using((select seo_private.seo_is_admin())) with check((select seo_private.seo_is_admin()));
create view public.seo_month_status with(security_barrier=true) as select site_id,month,page_key,status from public.seo_month_decisions;
revoke all on public.seo_month_status from public,anon,authenticated;
grant select on public.seo_month_status to anon,authenticated;
insert into public.seo_month_decisions(site_id,month,page_key,status,reason)
select distinct i.site_id,s.month,i.page_key,'ignored',i.reason from public.seo_opportunity_ignores i
join public.seo_snapshots s on s.site_id=i.site_id and s.section='opportunities'
cross join lateral jsonb_array_elements(s.payload->'rows') r
where split_part(regexp_replace(r->>'page_url','^https?://[^/]+',''), '#',1)=i.page_key;
create function public.seo_join_opportunity(p_site text,p_month date,p_url text,p_key text) returns void
language plpgsql security invoker set search_path='' as $$
begin
 if not seo_private.seo_is_admin() then raise exception 'administrator required'; end if;
 insert into public.seo_month_decisions(site_id,month,page_key,status) values(p_site,p_month,p_key,'joined')
 on conflict do nothing;
 if not found then return; end if;
 insert into public.seo_optimizations(site_id,page_url,published) values(p_site,p_url,false)
 on conflict(site_id,page_url) where optimized_on is null do nothing;
end $$;
revoke all on function public.seo_join_opportunity(text,date,text,text) from public,anon;
grant execute on function public.seo_join_opportunity(text,date,text,text) to authenticated;
