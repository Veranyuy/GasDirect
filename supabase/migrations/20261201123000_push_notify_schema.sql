-- ---------------------------------------------------------------------------
-- Push trigger: resolve pg_net's schema instead of assuming `net`
-- ---------------------------------------------------------------------------
-- `create extension pg_net` installs into the first schema on the search path;
-- on this project that is `public`, not `net`. The trigger now looks the schema
-- up in the catalog and calls `http_post` there, so the dispatch is not silently
-- swallowed by its own exception handler on any database.

create or replace function public.orders_push_notify()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_event text;
  v_net_schema text;
begin
  if tg_op <> 'UPDATE'
     or new.order_status is not distinct from old.order_status then
    return new;
  end if;

  v_event := case
    when new.order_status = 'confirmed' then 'accepted'
    when new.order_status = 'cancelled' and new.decline_code is not null then 'declined'
    when new.order_status = 'picked_up' then 'picked_up'
    when new.order_status in ('en_route', 'on_the_way', 'in_transit') then 'on_the_way'
    when new.order_status = 'delivered' then 'delivered'
    else null
  end;

  if v_event is null then
    return new;
  end if;

  select n.nspname
    into v_net_schema
    from pg_extension e
    join pg_namespace n on n.oid = e.extnamespace
   where e.extname = 'pg_net';

  if v_net_schema is not null then
    begin
      execute format(
        'select %I.http_post(url := $1, headers := $2, body := $3, timeout_milliseconds := 5000)',
        v_net_schema
      )
      using 'https://yqbamwkshtofusdnsowy.supabase.co/functions/v1/send-push-notification',
        jsonb_build_object('Content-Type', 'application/json'),
        jsonb_build_object('order_id', new.id, 'event', v_event);
    exception
      when others then
        raise warning 'push dispatch failed for %: %', new.id, sqlerrm;
    end;
  end if;

  return new;
end;
$$;

revoke all on function public.orders_push_notify()
  from public, anon, authenticated;

drop trigger if exists orders_push_notify on public.orders;
create trigger orders_push_notify
  after update on public.orders
  for each row execute function public.orders_push_notify();

notify pgrst, 'reload schema';
