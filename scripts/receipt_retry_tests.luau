local M = {}
M.Decision = { Processed = "Processed", Retry = "NotProcessedYet" }

local function positiveInteger(value)
    return type(value) == "number" and value == value and value > 0 and value < math.huge and value % 1 == 0
end

function M.makeProcessor(dependencies)
    assert(type(dependencies) == "table", "dependencies must be a table")
    assert(type(dependencies.products) == "table", "products map required")
    assert(type(dependencies.getPlayer) == "function", "getPlayer required")
    assert(type(dependencies.isLoaded) == "function", "isLoaded required")
    assert(type(dependencies.commitReceipt) == "function", "commitReceipt required")

    return function(receipt)
        local fieldsOk, purchaseId, playerId, productId = pcall(function()
            if type(receipt) ~= "table" then return nil, nil, nil end
            return receipt.PurchaseId, receipt.PlayerId, receipt.ProductId
        end)
        if not fieldsOk or type(purchaseId) ~= "string" or purchaseId == "" or not positiveInteger(playerId) or not positiveInteger(productId) then
            return M.Decision.Retry
        end
        local productOk, product = pcall(function() return dependencies.products[productId] end)
        if not productOk or type(product) ~= "table" then return M.Decision.Retry end
        local ok, player = pcall(dependencies.getPlayer, playerId)
        if not ok or player == nil then return M.Decision.Retry end
        local userIdOk, resolvedUserId = pcall(function() return player.UserId end)
        if not userIdOk or resolvedUserId ~= playerId then return M.Decision.Retry end
        local loadedOk, loaded = pcall(dependencies.isLoaded, player)
        if not loadedOk or loaded ~= true then return M.Decision.Retry end
        -- The injected operation must durably record PurchaseId and benefit atomically/idempotently.
        local commitOk, committed = pcall(dependencies.commitReceipt, receipt, player, product)
        if not commitOk or committed ~= true then return M.Decision.Retry end
        return M.Decision.Processed
    end
end

return M
