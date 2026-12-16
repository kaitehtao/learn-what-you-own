-- Device addresses stay server-only. Only the authenticated Worker registers devices.
create table public.iphone_devices (
  token text primary key check (length(token) between 64 and 256 and length(token) % 2 = 0 and token ~ '^[0-9a-f]+$'),
  user_id uuid not null references public.profiles(user_id) on delete cascade,
  registered_at timestamptz not null default now(),
  delivered_through timestamptz not null default now(),
  retry_after timestamptz not null default now()
);
create index iphone_devices_owner on public.iphone_devices(user_id);
alter table public.iphone_devices enable row level security;
revoke all on public.iphone_devices from public, anon, authenticated;
grant select,insert,update,delete on public.iphone_devices to service_role;

-- Coalesce unread notices and omit all notification content.
create view public.pending_iphone_alerts with (security_invoker=true) as
  select d.token,d.user_id,d.registered_at,max(n.created_at) as latest
  from public.iphone_devices d join public.notifications n on n.user_id = d.user_id
  where n.read_at is null and n.created_at > d.delivered_through
    and n.created_at > now() - interval '24 hours'
    and d.retry_after <= now() and d.registered_at > now() - interval '30 days'
  group by d.token,d.user_id,d.registered_at;
revoke all on public.pending_iphone_alerts from public, anon, authenticated;
grant select on public.pending_iphone_alerts to service_role;
