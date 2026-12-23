begin;

alter table public.organizations
  add column if not exists environment text not null default 'production';

alter table public.organizations
  drop constraint if exists organizations_environment_check;

alter table public.organizations
  add constraint organizations_environment_check
  check (environment in ('production', 'testing'));

update public.organizations
set environment = 'production'
where environment is null or environment not in ('production', 'testing');

commit;
