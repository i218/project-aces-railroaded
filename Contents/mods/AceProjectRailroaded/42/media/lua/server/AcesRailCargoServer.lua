require "AcesRailCargoAuthority"
local C = AcesRailCargo

Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= C.channel then return end
    if not player then return end
    local result, reserveCan, cargoStatus = C.handle(command, player, args)
    local response = {
        car = type(args) == "table" and type(args.car) == "number" and args.car or 0, result = result, action = command,
        slot = type(args) == "table" and type(args.slot) == "number" and args.slot or 0,
        reserveCan = reserveCan, cargoStatus = cargoStatus,
    }
    sendServerCommand(player, C.channel, "result", response)
    if response.car > 0 and command ~= "view" and command ~= "status" then
        local view, can, slots = C.handle("view", player, {car=response.car,withReceipt=true})
        sendServerCommand(player, C.channel, "result", {
            car=response.car, action="view", result=view, reserveCan=can, cargoStatus=slots,
        })
    end
end)
