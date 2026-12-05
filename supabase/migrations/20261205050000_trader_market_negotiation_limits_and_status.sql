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
commit;
