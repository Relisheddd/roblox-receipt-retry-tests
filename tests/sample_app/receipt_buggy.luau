-- Deliberately unsafe receipt code: each callback invocation grants again.
local M = {}
M.PurchaseGranted = "PurchaseGranted"
M.NotProcessedYet = "NotProcessedYet"
function M.process(receipt, deps)
    local player = deps.getPlayer(receipt.PlayerId)
    if not player then return M.NotProcessedYet end
    player.coins += deps.products[receipt.ProductId].coins
    return M.PurchaseGranted
end
return M
