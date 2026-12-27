local Receipt = require("../scripts/receipt_retry_tests")
local passed=0
local function test(name,fn)
    local ok,err=pcall(fn)
    if not ok then print("FAIL: "..name.." — "..tostring(err)); os.exit(1) end
    passed+=1; print("PASS: "..name)
end
local function eq(a,b) assert(a==b,"expected "..tostring(b)..", got "..tostring(a)) end
local function fixture()
    local f={player={UserId=7},loaded=true,commits=0,grants=0,history={},fail=false,throw=false}
    f.processor=Receipt.makeProcessor({products={[20]={coins=100}},getPlayer=function(id) if id==7 then return f.player end end,isLoaded=function() return f.loaded end,commitReceipt=function(receipt,player,product)
        if f.throw then error("injected storage fault") end
        if f.history[receipt.PurchaseId] then return true end
        -- One atomic durable commit: record receipt and its benefit together.
        if f.fail then return false end
        f.history[receipt.PurchaseId]={user=player.UserId,coins=product.coins}
        f.grants+=product.coins; f.commits+=1
        return true
    end})
    return f
end
local function rec(id,player,product) return {PurchaseId=id,PlayerId=player or 7,ProductId=product or 20} end

test("durable receipt awards once and acknowledges",function()
    local f=fixture(); eq(f.processor(rec("p-1")),Receipt.Decision.Processed); eq(f.grants,100); eq(f.commits,1)
end)
test("duplicate receipt delivery is idempotent",function()
    local f=fixture(); eq(f.processor(rec("p-2")),Receipt.Decision.Processed); eq(f.processor(rec("p-2")),Receipt.Decision.Processed); eq(f.grants,100); eq(f.commits,1)
end)
test("absent player leaves receipt unresolved",function()
    local f=fixture(); f.player=nil; eq(f.processor(rec("p-3")),Receipt.Decision.Retry); eq(f.grants,0)
end)
test("profile not loaded leaves receipt unresolved",function()
    local f=fixture(); f.loaded=false; eq(f.processor(rec("p-4")),Receipt.Decision.Retry); eq(f.grants,0)
end)
test("unknown product is not acknowledged or granted",function()
    local f=fixture(); eq(f.processor(rec("p-5",7,999)),Receipt.Decision.Retry); eq(f.grants,0)
end)
test("storage failure returns retry decision",function()
    local f=fixture(); f.fail=true; eq(f.processor(rec("p-6")),Receipt.Decision.Retry); eq(f.grants,0); eq(next(f.history),nil)
end)
test("transient durable-save failure can retry and grant once",function()
    local f=fixture(); f.fail=true
    eq(f.processor(rec("p-6-retry")),Receipt.Decision.Retry); eq(f.grants,0)
    f.fail=false
    eq(f.processor(rec("p-6-retry")),Receipt.Decision.Processed); eq(f.grants,100); eq(f.commits,1)
end)
test("throwing storage adapter returns retry decision",function()
    local f=fixture(); f.throw=true; eq(f.processor(rec("p-7")),Receipt.Decision.Retry); eq(f.grants,0)
end)
test("retry after durable commit with lost response does not double grant",function()
    local f=fixture()
    local count=0
    f.processor=Receipt.makeProcessor({products={[20]={coins=100}},getPlayer=function() return f.player end,isLoaded=function() return true end,commitReceipt=function(r,p,product)
        count+=1
        if f.history[r.PurchaseId] then return true end
        f.history[r.PurchaseId]={user=p.UserId,coins=product.coins}; f.grants+=product.coins
        if count==1 then error("response lost after durable commit") end
        return true
    end})
    eq(f.processor(rec("p-8")),Receipt.Decision.Retry); eq(f.processor(rec("p-8")),Receipt.Decision.Processed); eq(f.grants,100); eq(next(f.history)~=nil,true)
end)
test("malformed and adversarial receipt identifiers retry",function()
    local f=fixture(); eq(f.processor(nil),Receipt.Decision.Retry); eq(f.processor({PurchaseId="",PlayerId=7,ProductId=20}),Receipt.Decision.Retry); eq(f.processor(rec("p-9",-1,20)),Receipt.Decision.Retry); eq(f.grants,0)
end)
test("missing dependencies fail at construction",function()
    eq(pcall(function() Receipt.makeProcessor({}) end),false)
end)
test("callback errors and false loaded result fail closed",function()
    local f=fixture(); f.processor=Receipt.makeProcessor({products={[20]={}},getPlayer=function() error("lookup") end,isLoaded=function() return true end,commitReceipt=function() error("must not call") end})
    eq(f.processor(rec("p-10")),Receipt.Decision.Retry)
    f.processor=Receipt.makeProcessor({products={[20]={}},getPlayer=function() return f.player end,isLoaded=function() return false end,commitReceipt=function() error("must not call") end})
    eq(f.processor(rec("p-11")),Receipt.Decision.Retry)
end)
test("refuses a player lookup that returns a different UserId",function()
    local f=fixture(); local calls=0
    f.processor=Receipt.makeProcessor({products={[20]={coins=100}},getPlayer=function() return {UserId=99} end,isLoaded=function() return true end,commitReceipt=function() calls+=1; return true end})
    eq(f.processor(rec("p-wrong-user")),Receipt.Decision.Retry); eq(calls,0)
end)
test("hostile receipt fields and malformed product entries fail closed",function()
    local f=fixture()
    local hostile=setmetatable({}, {__index=function() error("hostile receipt getter") end})
    eq(f.processor(hostile),Receipt.Decision.Retry)
    f.processor=Receipt.makeProcessor({products={[20]=false},getPlayer=function() return f.player end,isLoaded=function() return true end,commitReceipt=function() error("must not call") end})
    eq(f.processor(rec("p-bad-product")),Receipt.Decision.Retry)
end)
test("duplicate same-key deliveries remain idempotent under repeated calls",function()
    local f=fixture(); local r=rec("p-repeat")
    for _=1,20 do eq(f.processor(r),Receipt.Decision.Processed) end
    eq(f.grants,100); eq(f.commits,1)
end)
test("skill regression detects repeated grant in buggy handler and passes idempotent handler",function()
    local Buggy=require("./sample_app/receipt_buggy")
    local Correct=require("./sample_app/receipt_correct")
    local function run(app)
        local player={UserId=7,coins=0}
        local history={}
        local deps={products={[20]={coins=100}},getPlayer=function(id) if id==7 then return player end end,isLoaded=function() return true end}
        deps.commitReceipt=function(receipt,target,product)
            if history[receipt.PurchaseId] then return true end
            history[receipt.PurchaseId]=true
            target.coins+=product.coins
            return true
        end
        local receipt={PurchaseId="sample-1",PlayerId=7,ProductId=20}
        local a=app.process(receipt,deps); local b=app.process(receipt,deps)
        return player.coins,a,b
    end
    local badCoins=run(Buggy)
    local goodCoins,decision1,decision2=run(Correct)
    eq(badCoins,200)
    eq(goodCoins,100)
    eq(decision1,Correct.PurchaseGranted); eq(decision2,Correct.PurchaseGranted)
end)
test("yielding durable commit can resume before acknowledgment",function()
    local f=fixture()
    f.processor=Receipt.makeProcessor({products={[20]={coins=100}},getPlayer=function() return f.player end,isLoaded=function() return true end,commitReceipt=function()
        coroutine.yield("commit-paused")
        f.grants+=100
        return true
    end})
    local thread=coroutine.create(function() return f.processor(rec("p-yield")) end)
    local started,marker=coroutine.resume(thread)
    eq(started,true); eq(marker,"commit-paused")
    local resumed,decision=coroutine.resume(thread,true)
    eq(resumed,true); eq(decision,Receipt.Decision.Processed); eq(f.grants,100)
end)
test("commit callback receives the validated receipt and matching product identity",function()
    local f=fixture(); local called=false
    f.processor=Receipt.makeProcessor({products={[20]={coins=100}},getPlayer=function(id) eq(id,7); return f.player end,isLoaded=function(player) return player.UserId==7 end,commitReceipt=function(receipt,player,product)
        called=true; eq(receipt.PurchaseId,"p-identity"); eq(player.UserId,7); eq(product.coins,100); return true
    end})
    eq(f.processor(rec("p-identity")),Receipt.Decision.Processed); eq(called,true)
end)
print("OK: "..passed.." receipt-retry scenarios")
