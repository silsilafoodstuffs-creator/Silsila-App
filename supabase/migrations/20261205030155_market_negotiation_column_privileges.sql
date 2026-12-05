begin;
revoke update on public.trader_market_negotiations from authenticated;
grant update (status) on public.trader_market_negotiations to authenticated;
commit;
