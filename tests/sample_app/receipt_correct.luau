-- Corrected seam delegates receipt-ID idempotency to the injected durable transaction.
local M = {}
M.PurchaseGranted = "PurchaseGranted"
M.NotProcessedYet = "NotProcessedYet"
function M.process(receipt, deps)
    local product = deps.products[receipt.ProductId]
    local player = deps.getPlayer(receipt.PlayerId)
    if not product or not player or not deps.isLoaded(player) then return M.NotProcessedYet end
    local ok, committed = pcall(deps.commitReceipt, receipt, player, product)
    if not ok or committed ~= true then return M.NotProcessedYet end
    return M.PurchaseGranted
end
return M
