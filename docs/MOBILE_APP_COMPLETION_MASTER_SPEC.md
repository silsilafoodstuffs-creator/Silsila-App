# Silsila Mobile App — Master Completion Specification

## Objective
Complete the existing Silsila Flutter Android/mobile application as a production-grade B2B marketplace and operations app connected to the existing Supabase project and the Silsila ERP. This specification is an execution contract, not permission to replace working flows or alter production security/data destructively.

## Non-negotiable architecture and safety
- Keep this repository as the Silsila Flutter app. Do not build ZED, do not rewrite the Silsila ERP, and do not introduce a second mobile app.
- Preserve existing Flutter architecture, routes, visual identity, working screens, and Supabase schema unless a verified defect requires a compatible additive change.
- RTL Arabic UI. Brand palette: purple #3E007D, orange #FFA015, pink #FF27C3, white. Tajawal primary typography; use existing Kufam assets where appropriate.
- Keep the app integrated with the existing Supabase project and current ERP data. Never use fabricated products, prices, balances, customers, orders, tracking events, reviews, or financial records as real data.
- Never expose service_role keys, secrets, OTP credentials, or private configuration in client code.
- No destructive database reset/drop/truncate, no deleting production rows, no broad RLS/Auth changes, no weakening policies, and no applying migrations to production without explicit approval.
- Any schema work must be additive, documented, reviewed, and backward-compatible. Prefer existing RPCs and policies.
- Preserve user terminology: عميل، مورد، مستهلك، شركة شحن، مندوب. Do not use جملة/قطاعي as role labels.
- A party is usable in the app only when active and not suspended and not hidden from the app. Respect suspension end dates and role-specific flags from the existing data model. Do not silently reinterpret missing status values.

## Required execution method
1. Inventory every existing route, screen, dialog, tab, form, service, repository, RPC, storage bucket, notification flow, and role guard before changing code.
2. Build a screen-by-screen matrix with status: complete / visual-only / partially functional / missing / blocked by backend or credentials.
3. Reuse and repair existing screens before adding duplicates. Keep navigation and deep links stable.
4. Implement in small coherent batches on this feature branch. Do not commit directly to main.
5. For every feature: loading, empty, error, offline, permission-denied, success, validation, and retry states; Arabic RTL accessibility; responsive layouts; pagination where needed; safe state handling.
6. Add unit/widget/integration tests for critical behavior and run formatting, analyzer, and tests. Do not claim success for skipped, pending, cancelled, or unrun checks.
7. Inspect the final diff for accidental schema/security changes and regressions. Open a PR to main with a clear checklist and evidence. Do not merge or deploy until required checks pass and risky production changes are separately approved.

## Customer experience
- Home dashboard with relevant offers, recently viewed/ordered items, categories, brand groups, and personalized supplier/product discovery.
- Catalog browsing by activity/category/secondary category/brand/supplier; search, filters, sorting, pagination, and product details.
- Product details with images, units, inner-pack conversion (e.g. carton = 12 boxes), supplier-specific availability/pricing, minimum quantities, and clear stock state.
- Favorites for suppliers and products; supplier quick navigation; product unit selector compact with visible inner-unit equivalence.
- Cart grouped by supplier, editable quantities/units, accurate server-validated totals, and clear unavailable-item handling.
- Checkout with delivery address, delivery company/method, supplier payment rules, notes, confirmation, and idempotent order placement.
- Orders list/details, per-supplier order status, cancellation rules, reorder, invoice/receipt, shipment tracking, and return/dispute request.
- Customer account, addresses, saved preferences, statements, invoices, notifications, support, and activity history.
- Do not force optional payment selection when supplier settings define a mandatory default. Only show alternatives explicitly allowed by the supplier and customer relationship.

## Supplier workspace
- Supplier dashboard with sales/orders/stock alerts and operational summaries grounded in actual data.
- Product and price management using existing permissions and ERP data; product images via approved storage buckets.
- Inventory and availability; never invent stock or allow client-side balance mutation.
- Incoming orders: accept/reject with reason, prepare, ready for pickup, handoff, delivered/closed; enforce valid transitions server-side.
- Customer eligibility and supplier-specific customer lists; supplier sees only its own permitted data, while authorized Silsila/admin roles retain their approved scope.
- Supplier payment methods, payment terms, external-customer rules, offers/discounts, invoices, statements, returns, reports, and support.
- Respect supplier active/suspended/hidden flags in all discovery and checkout paths.

## Shipping company workspace
- Shipping dashboard and assigned shipment queue.
- Pickup requests, acceptance, dispatch, shipment status timeline, proof of pickup/delivery, failed delivery and exception reasons.
- Shipment assignment to couriers, service areas, fees, cash collection and settlement records.
- Role and company isolation: shipping companies see only their authorized shipments and related minimum customer/order details.
- Status updates must be auditable and validated by trusted backend operations.

## Courier workspace
- Today's assigned tasks, shipment details, route/address/contact information subject to permissions.
- Pickup confirmation, delivery confirmation, proof attachment where supported, collection recording, failed attempt, return-to-sender, and issue reporting.
- Offline-safe capture only where the backend supports later idempotent synchronization; clearly show pending sync and conflicts.

## Shared platform features
- Profile, secure account settings, notification center, in-app support/help, complaints, policies/terms/privacy, app version and diagnostics.
- Realtime updates where supported, push notifications with deep links, unread counts, and robust permission handling.
- Conversation/messaging only if a secure existing backend supports it; otherwise document as blocked rather than adding fake chat.
- Activity/audit history for sensitive account and order actions.
- Localization, RTL, accessibility labels, form validation, and consistent design components.

## Cross-cutting business rules
- Enforce active/suspended/hidden status consistently for customers, suppliers, shipping companies, and couriers, including search, favorites, supplier lists, cart, checkout, and existing orders as appropriate.
- Existing orders remain visible in history even if a party later becomes inactive; block new transactions according to current policy.
- Supplier controls permitted payment methods and default payment behavior. Customer-specific negotiated settings take precedence only when explicitly configured.
- All prices, totals, discounts, stock, wallet balances, fees, and financial movements must be verified by trusted backend/database logic. Never trust client-submitted totals.
- Use idempotency for order placement and payment/collection operations to prevent duplicate transactions.
- Provide understandable Arabic user-facing errors; keep technical details in diagnostics/logs, not customer-facing alerts.
- Preserve the ERP as the operational source of truth and ensure app writes are reflected correctly in ERP through the existing shared database/services.

## Reports and operational insights
- Customer: order history, invoices, statements, returns.
- Supplier: sales, order fulfillment, inventory movement, customer balances/statements, returns.
- Shipping company: shipment volume, delivery performance, fees, collections, settlements.
- Courier: assigned/completed/failed deliveries and collections.
- Reports must be permission-scoped, date-filterable, paginated/exportable only where existing backend supports it. No invented analytics.

## Definition of done
- Every existing and newly completed screen appears in the inventory matrix with a functional status and evidence.
- Every visible action performs a real permitted operation or is clearly disabled with an explanation.
- Critical flows tested end-to-end: sign-in/session restore, role access, party eligibility, catalog, supplier visibility, favorites, cart, supplier-specific payment rules, order placement, order lifecycle, shipment lifecycle, notifications, account/address, and statements.
- Flutter format, analyze, tests, and production build pass; report exact commands and outcomes.
- No secrets, fake operational data, destructive migrations, or unapproved RLS/Auth changes.
- PR includes changed-screen matrix, backend dependencies, tests, screenshots where available, migration notes, and remaining blockers.
- Publish only after CI succeeds and deployment/release steps are verified. Do not claim 100% completion while any critical path is blocked or untested.
