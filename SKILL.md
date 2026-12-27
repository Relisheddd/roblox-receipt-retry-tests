---
name: roblox-receipt-retry-tests
description: Test Roblox developer product ProcessReceipt retries, duplicate PurchaseIds, player-not-present cases, grant/save failures, and double coin bugs with local Luau.
---

# Roblox developer-product receipt retry tests

Use this when developer products can be delivered again, players may join before data is ready, or you need to test duplicate receipts and grant/save failures.

## Workflow
1. Ask which developer-product catalog, server receipt callback, player-data readiness check, and grant/persistence code are in scope. Inspect the user's actual handler; do not test only a replacement sample.
2. Find every receipt callback registration and identify whether the project uses `ProcessReceipt` or `BindReceiptHandler`. Check current Creator Hub docs and flag multiple owners or unsupported assumptions.
3. Trace `PurchaseId`, `PlayerId`, `ProductId`, player lookup, loaded-data gate, grant operation, durable history, and returned acknowledgment decision.
4. Present findings and a proposed test seam. Ask before editing project files; do not wire a new MarketplaceService callback on your own.
5. If approved, extract only a seam from the user's real receipt handler and call that exact project-owned code in tests. Do not claim coverage from testing only `scripts/receipt_retry_tests.luau`.
6. Include a buggy handler fixture that grants twice for the same `PurchaseId`; prove the regression assertion catches it. Then prove a corrected handler passes duplicate replay, absent player, unloaded profile, unknown product, grant/persistence false or thrown error, and retry after an unknown commit response. Assert only durable success returns the positive acknowledgment; unresolved cases return retry.
7. The injected commit must durably record the receipt ID and benefit atomically/idempotently; separate in-memory grant then save is not proven safe. Real code must also verify `Players:GetPlayerByUserId(receipt.PlayerId)` returns the matching user before granting.
8. Run `luau <test-file>` and report exact output. Map bundled tokens to the actual callback API: legacy `ProcessReceipt` uses `Enum.ProductPurchaseDecision.PurchaseGranted`/`NotProcessedYet`; `BindReceiptHandler` uses `Enum.ReceiptDecision.Processed`/`NotProcessedYet`. Never claim the mock tested Roblox receipt delivery or Studio purchases.
9. Report remaining live checks, callback ownership, persistence boundary, and project files changed.

## Bundled adapter contract
`scripts/receipt_retry_tests.luau` returns `Processed` or `NotProcessedYet` string tokens. `commitReceipt(receipt, player, product)` must be the user's idempotent durable transaction keyed by `PurchaseId`; it returns `true` only after the benefit is durably committed (or already committed). The module intentionally does not pretend to implement DataStore atomicity.

## Official references
- Developer products: https://create.roblox.com/docs/production/monetization/developer-products
- MarketplaceService / receipt callbacks: https://create.roblox.com/docs/reference/engine/classes/MarketplaceService
- Player data and purchasing: https://create.roblox.com/docs/cloud-services/data-stores/player-data-purchasing
