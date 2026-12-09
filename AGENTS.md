<!-- LOVABLE:BEGIN -->
> [!IMPORTANT]
> This project is connected to [Lovable](https://lovable.dev). Avoid rewriting
> published git history — force pushing, or rebasing/amending/squashing commits
> that are already pushed — as it rewrites history on Lovable's side and the
> user will likely lose their project history.
>
> Commits you push to the connected branch sync back to Lovable and show up in
> the editor, so keep the branch in a working state.

## What Lovable manages

Rules outside this block are the project's own. Change the pieces below in
Lovable, not by hand. With the [Lovable MCP](https://mcp.lovable.dev)
connected, `send_message` asks Lovable to do it; otherwise ask the user to
use the editor.

- **Database.** Do not add or edit `supabase/migrations/` or `drizzle/`.
  Ask Lovable to change the schema.
- **Generated files.** Do not edit a file whose header says it is automatically
  generated.
- **AI gateway.** Keep model calls on Lovable's gateway, and keep
  `LOVABLE_API_KEY` out of browser code.
- **Connectors.** Lovable provides native connectors. `list_connectors` shows
  which are enabled; `get_connector_setup_url` only returns the dashboard link. When a
  connector is enabled, calls go through the connector gateway and need
  `LOVABLE_API_KEY`. When Lovable does not provide one, users can bring their
  own key and store it in Secrets.
- **Secrets.** Lovable manages them. Do not put secret values in the repo.
<!-- LOVABLE:END -->

## Project rules

- Balances, transactions and positions change only through database functions (`request_transaction`, `open_position`, `close_position`, `admin_review_transaction`, `admin_set_account_status`); the app has read-only table access apart from a customer's own name and phone. Why: customers must never be able to edit money figures.
- Signed-in pages live under `src/routes/_authenticated/` (client-only gate) and read data with the browser client via `src/lib/queries.ts`; row-level security scopes the rows. Admin pages live under `_authenticated/admin/` and the admin role is in `user_roles`, checked with `has_role`.
- Sample prices come from `samplePrice()` in `src/lib/market.ts`, which must stay identical to `public.sample_price()` in the database. Why: the database price is what a simulated trade executes at.
- Anything showing balances, trades or prices carries a "simulated" / "sample data" label, and no page claims a licence or regulation.
