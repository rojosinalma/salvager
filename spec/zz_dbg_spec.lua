local P = require("spec.player")
local layoutcheck = require("spec.layoutcheck")
describe("dbg", function() it("x", function()
  local w = P.world({ seed = 21 })
  local ns = w.ns
  w:click(w:find("SalvagerFrame", "button", "Gear")) w:settle(200)
  w:click(ns.UI.playButton)
  w:rounds(1, 200)
  for _ = 1, 600 do if ns.Scanner.state == "looking" and w.env.ah.ready and #ns.Scanner.deals > 0 then break end w:run(0.1) end
  local n0 = #ns.db.log
  print("state", ns.Scanner.state, ns.UI.buyTop:IsEnabled(), rawget(ns.UI.buyTop,"reason"))
  local b = ns.UI.buyTop
  print("clicked", w:clickWhenOn(b, 3), #w.env.ah.bids, w.env.now)
  local d = ns.UI.TopDeal() print("top", d and d.wait, d and d.pending, d and d.buyNow)
  w:run(1)
  for i = n0+1, #ns.db.log do print(ns.db.log[i].lvl, ns.db.log[i].msg:sub(1,250)) end
  for i = #w.env.chat-4, #w.env.chat do print("chat", w.env.chat[i]) end
end) end)
