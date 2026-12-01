-- ---------------------------------------------------------------------------
-- Push trigger: find pg_net by its functions, not by the extension namespace
-- ---------------------------------------------------------------------------
-- `pg_net` records `public` as its extension namespace here, while `http_post`
-- itself lives in `net`. Looking the extension namespace up therefore produced
-- `public.http_post`, which does not exist, and the trigger's own exception
-- handler swallowed the error — orders looked fine but nothing was ever sent.
-- The schema is now taken from the function itself.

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
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where p.proname = 'http_post'
     and p.pronargs = 5
   order by (n.nspname = 'net') desc
   limit 1;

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
