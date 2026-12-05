begin;
create index if not exists idx_trader_market_negotiations_parent_id
  on public.trader_market_negotiations(parent_id);
create index if not exists idx_trader_market_negotiations_proposer_id
  on public.trader_market_negotiations(proposer_id);
create index if not exists idx_trader_market_negotiations_recipient_id
  on public.trader_market_negotiations(recipient_id);
commit;
