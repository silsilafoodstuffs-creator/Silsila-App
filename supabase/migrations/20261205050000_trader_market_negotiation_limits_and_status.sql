-- Persist per-viewer market read/archive state and structured multi-item negotiation offers.
begin;
alter table public.trader_market_post_interactions
  drop constraint if exists trader_market_post_interactions_interaction_type_check;
alter table public.trader_market_post_interactions
  add constraint trader_market_post_interactions_interaction_type_check
  check (interaction_type in ('view','accept','reject','delete'));
alter table public.trader_market_negotiations
  add column if not exists items_data jsonb not null default '[]'::jsonb;
create index if not exists idx_market_post_interactions_user_type_post
  on public.trader_market_post_interactions(user_id, interaction_type, post_id);

create or replace function public.validate_trader_market_negotiation_items()
returns trigger
language plpgsql
security definer
set search_path = ''
as $
declare
  posted_items jsonb;
  offered jsonb;
  original jsonb;
  offered_price numeric;
  offered_quantity numeric;
  minimum_price numeric;
  maximum_quantity numeric;
  offered_id text;
  offered_name text;
begin
  select p.items_data into posted_items
  from public.trader_market_posts p
  where p.id = new.post_id and p.is_active = true and p.is_negotiable = true;

  if not found then
    raise exception 'الطلب غير متاح للتفاوض.';
  end if;

  if jsonb_typeof(coalesce(new.items_data, '[]'::jsonb)) = 'array'
     and jsonb_array_length(coalesce(new.items_data, '[]'::jsonb)) > 0 then
    for offered in select value from jsonb_array_elements(new.items_data) as entries(value)
    loop
      offered_id := coalesce(offered->>'product_id', '');
      offered_name := coalesce(offered->>'product_name', '');
      original := null;

      select entries.value into original
      from jsonb_array_elements(coalesce(posted_items, '[]'::jsonb)) as entries(value)
      where (
        offered_id <> '' and coalesce(entries.value->>'product_id', '') = offered_id
      ) or (
        offered_id = '' and coalesce(entries.value->>'product_name', '') = offered_name
      )
      limit 1;

      if original is null then
        raise exception 'أحد الأصناف غير موجود في الطلب الأصلي.';
      end if;

      if original ? 'is_negotiable' and coalesce((original->>'is_negotiable')::boolean, false) = false then
        raise exception 'التفاوض غير متاح للصنف %.', offered_name;
      end if;

      offered_quantity := coalesce((offered->>'quantity')::numeric, 0);
      maximum_quantity := coalesce((original->>'quantity')::numeric, 0);
      offered_price := coalesce((offered->>'price')::numeric, 0);
      minimum_price := nullif(original->>'negotiation_min_price', '')::numeric;

      if offered_quantity <= 0 or offered_quantity > maximum_quantity then
        raise exception 'الكمية المطلوبة تتجاوز الكمية المتاحة للصنف %.', offered_name;
      end if;
      if offered_price <= 0 then
        raise exception 'السعر المقترح غير صالح للصنف %.', offered_name;
      end if;
      if minimum_price is not null and offered_price < minimum_price then
        raise exception 'السعر خارج حدود التفاوض للصنف %. أقل سعر مقبول هو % جنيه.', offered_name, minimum_price;
      end if;
    end loop;
  end if;

  return new;
end;
$;

drop trigger if exists trader_market_negotiation_items_limits
  on public.trader_market_negotiations;
create trigger trader_market_negotiation_items_limits
before insert on public.trader_market_negotiations
for each row execute function public.validate_trader_market_negotiation_items();

commit;
