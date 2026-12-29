# Roblox Receipt Retry Tests

A plain-Luau receipt decision harness for duplicate delivery, data readiness, unknown products, and failed/uncertain durable grants.

## Who it's for
Coding-agent users maintaining Roblox developer products who want to exercise the existing server receipt logic without attempting live purchases.

## Install
Keep the complete skill folder (`SKILL.md`, `scripts/`, and `tests/`) in the skills location supported by your coding agent. Copy modules/tests into your game repository only after reviewing and approving the proposed changes.

## Example prompts
- “Audit my ProcessReceipt logic for duplicate PurchaseId grants; show findings before editing.”
- “Test my own grant/save function for player-absent, data-not-loaded, and storage-error retries.”
- “Find every receipt callback registration and check whether duplicate IDs can award coins twice.”

## Limits
The package tests do not exercise a game's callback by themselves. Applying the skill requires invoking the user's own receipt-handler seam, proving a duplicate-ID bug on a buggy fixture, and proving the corrected handler grants once. The harness does not deliver Roblox receipts, use MarketplaceService or DataStoreService, nor prove a multi-server atomic transaction. Map its string tokens to `PurchaseGranted`/`NotProcessedYet` for legacy `ProcessReceipt`, or `Processed`/`NotProcessedYet` for `BindReceiptHandler`. Your commit function must durably and idempotently record the receipt and benefit; match `receipt.PlayerId` to the resolved player. The bundled examples are offline fake transactions only. Verify callback ownership and persistence in a test experience.

## Roblox Creator Hub docs
- Developer products: https://create.roblox.com/docs/production/monetization/developer-products
- MarketplaceService: https://create.roblox.com/docs/reference/engine/classes/MarketplaceService
- Player data and purchasing: https://create.roblox.com/docs/cloud-services/data-stores/player-data-purchasing

Run bundled checks from `tests/` with `luau test.luau`.
