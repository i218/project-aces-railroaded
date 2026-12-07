require "Vehicles/ISUI/ISVehicleMenu"
require "AcesRailCargoAuthority"
require "AcesRailCargoVisual"
local C = AcesRailCargo
local display = C.realUSADisplay
local status, loaded, visible = {}, {}, {}
local nextVisualUpdate = 0

local function receive(player, car, action, result, slot, reserveCan, cargoStatus)
    if action == "view" then
        local appearance, receipt = result:match("^([012%-][012%-][012%-][A-Za-z0-9]*):(.+)$")
        result = appearance or result
        if not result:match("^[012%-][012%-][012%-][A-Za-z0-9]*$") then
            status[car] = nil
            return
        end
        if type(cargoStatus) == "table" then
            status[car] = {}
            for i = 1, 3 do
                if type(cargoStatus[i]) == "string" then status[car][i-1] = cargoStatus[i] end
            end
        elseif not receipt then
            status[car] = nil
        end
        if receipt and #receipt == 36 then
            status[car] = status[car] or {}
            status[car][0] = receipt
        end
        local state = loaded[car] or {"0", "0", "0"}
        for i = 1, 3 do
            local bit = result:sub(i, i)
            if bit ~= "-" then state[i] = bit end
            if i == 1 and bit == "-" then state[i] = "0" end
            if status[car] and bit == "0" then status[car][i-1] = "empty" end
            if status[car] and bit == "-" then status[car][i-1] = "busy" end
        end
        if result:sub(1, 1) ~= "-" then
            state.presentation = result:sub(4)
            state.reserveCan = reserveCan == true
        end
        loaded[car] = state
        if visible[car] then C.showCargo(visible[car], state) end
        return
    end
    if result == "tiesReleased" or result == "tiesSecured" then
        if loaded[car] then loaded[car][slot+1] = result == "tiesSecured" and "2" or "1" end
    end
    if action == "status" or result == "empty" or result == "busy" or #result == 36 then
        status[car] = status[car] or {}
        status[car][slot] = result
    end
    if action ~= "status" then
        local key = #result == 36 and (slot == 0 and "loaded" or "cartLoaded") or result
        player:setHaloNote(getText("IGUI_AcesRailCargo_" .. key))
    end
end

local function send(player, car, action, args)
    args.car = car
    if isClient() then
        sendClientCommand(player, C.channel, action, args)
    else
        local result, reserveCan, cargoStatus = C.handle(action, player, args)
        receive(player, car, action, result, args.slot or 0, reserveCan, cargoStatus)
        if action ~= "view" and action ~= "status" then
            result, reserveCan, cargoStatus = C.handle("view", player, {car=car,withReceipt=true})
            receive(player, car, "view", result, 0, reserveCan, cargoStatus)
        end
    end
end

Events.OnServerCommand.Add(function(module, command, args)
    if module == C.channel and command == "result" and type(args.result) == "string" then
        local player = getPlayer()
        if player then receive(player, args.car, args.action, args.result, args.slot or 0, args.reserveCan, args.cargoStatus) end
    end
end)

local function nearbyVehicles(player, unit, slot)
    if not getCell() then return {} end
    local vehicles = getCell():getVehicles():iterator()
    local candidates = {}
    while vehicles:hasNext() do
        local v = vehicles:next()
        local eligible = (slot == 0 and C.canLoadAircraft(v, unit.kind)) or (slot ~= 0 and v:getScriptName() == C.cart)
        if eligible and C.canReachCargoVehicle(player, unit, slot, v) then
            local distance = (v:getX() - player:getX())^2 + (v:getY() - player:getY())^2
            candidates[#candidates+1] = {vehicle = v, id = v:getId(), distance = distance}
        end
    end
    table.sort(candidates, function(a, b)
        if a.distance == b.distance then return a.id < b.id end
        return a.distance < b.distance
    end)
    return candidates
end

local directions = {{key = "left", side = -1}, {key = "right", side = 1}, {key = "rear", side = 0}}
local unloadIcon = "media/ui/vehicles/vehicle_exit.png"
local loadIcon = "media/ui/ZoomIn.png"

local function unloadAt(player, car, token, side)
    send(player, car, "unload", {slot = 0, side = side, token = token})
end

local function packAction(car, kind)
    local code = loaded[car] and loaded[car].presentation
    code = code and code:upper()
    if code == "FP" or (code == "F" and kind == C.kind) then return "unpack" end
    if code == "FA" or code == "F" then return "pack" end
end

local function nearbyDisplays(player, unit)
    if display and unit and unit.kind == C.kind then return display.findNearby(player, unit) end
    return {}
end

local function showUnloadRadial(player, car, token)
    local unit, speed = C.unit(car)
    if not unit or not speed or speed > .08 or unit.derailed or not C.near(player, unit, 11) then return end
    local menu = RR.CabMenu.beginMenu(player)
    if not menu then return end
    for _, direction in ipairs(directions) do
        menu:addSlice(getText("IGUI_AcesRailCargo_" .. direction.key), getTexture(unloadIcon),
                      unloadAt, player, car, token, direction.side)
    end
    local action = packAction(car, unit.kind)
    if action then
        menu:addSlice(getText("IGUI_AcesRailCargo_" .. action), getTexture(loadIcon), function()
            send(player, car, action, {token=token})
        end)
    end
    RR.CabMenu.presentMenu(menu, player)
end

local function showLoadRadial(player, car)
    local unit, speed = C.unit(car)
    if not unit or not speed or speed > .08 or unit.derailed or not C.near(player, unit, 11) then return end
    local menu = RR.CabMenu.beginMenu(player)
    if not menu then return end
    for _, candidate in ipairs(nearbyVehicles(player, unit, 0)) do
        local id = candidate.id
        menu:addSlice(ISVehicleMenu.getVehicleDisplayName(candidate.vehicle), getTexture(loadIcon), function()
            send(player, car, "load", {slot = 0, vehicle = id})
        end)
    end
    for _, point in ipairs(nearbyDisplays(player, unit)) do
        menu:addSlice(getText("IGUI_AcesRailCargo_loadDisplay"), getTexture(loadIcon), function()
            send(player, car, "loadDisplay", {x=point.x,y=point.y})
        end)
    end
    RR.CabMenu.presentMenu(menu, player)
end

local function offerAircraftAction(player, train)
    local car = C.nearest(player, train)
    if not car then return end
    local unit, speed = C.unit(car)
    if not unit or not speed or speed > .08 or unit.derailed then return end
    send(player, car, "view", {withReceipt = true})
    local value = status[car] and status[car][0]
    if value and #value == 36 then
        return "unloadAircraft", unloadIcon, function(who) showUnloadRadial(who, car, value) end
    end
    if value == "empty" and (#nearbyVehicles(player, unit, 0) > 0 or #nearbyDisplays(player, unit) > 0) then
        return "load", loadIcon, function(who) showLoadRadial(who, car) end
    end
end

-- Extend Railroader's V wheel when a wagon is within handling reach.
if RR.API.onCabMenu then
    RR.API.onCabMenu(function(train, player, add)
        if not (train and train.id and RR.CabMenu and RR.CabMenu.beginMenu) then return end
        local label, icon, action = offerAircraftAction(player, train.id)
        if label then add(getText("IGUI_AcesRailCargo_" .. label), icon, function(_, who) action(who) end) end
    end)
end

-- The outside V wheel is also harvested by Viewpoint 1.7 for actual vehicles.
-- Always delegate those calls to the original builder and leave that target
-- and the Viewpoint stand-in untouched.
local originalOutside = ISVehicleMenu.showRadialMenuOutside
function ISVehicleMenu.showRadialMenuOutside(player)
    if not (RR.CabMenu and RR.CabMenu.beginMenu) or not player
        or player:getVehicle() or ISVehicleMenu.getVehicleToInteractWith(player) then
        return originalOutside(player)
    end
    local label, icon, action = offerAircraftAction(player)
    if not label then return originalOutside(player) end
    local menu = RR.CabMenu.beginMenu(player)
    if not menu then return end
    menu:addSlice(getText("IGUI_AcesRailCargo_" .. label), getTexture(icon), action, player)
    RR.CabMenu.presentMenu(menu, player)
end

local function addOptions(menu, player, car, slot, target)
    local value = status[car] and status[car][slot]
    if not value or (value ~= "empty" and #value ~= 36) then
        local label = value == "unavailable" and "unavailable" or "busy"
        menu:addOption(getText("IGUI_AcesRailCargo_" .. label)).notAvailable = true
    elseif value == "empty" then
        local unit = C.unit(car)
        local candidates = unit and nearbyVehicles(player, unit, slot) or {}
        local key = slot == 0 and "load" or "loadCart"
        local label = getText("IGUI_AcesRailCargo_" .. key)
        local displays = slot == 0 and nearbyDisplays(player, unit) or {}
        local function loadVehicle(_, id)
            send(player, car, "load", {slot = slot, vehicle = id})
        end
        if slot == 0 and #candidates > 1 then
            local option = menu:addOption(label)
            local choices = ISContextMenu:getNew(menu)
            menu:addSubMenu(option, choices)
            for _, candidate in ipairs(candidates) do
                local name = ISVehicleMenu.getVehicleDisplayName(candidate.vehicle)
                choices:addOption(name .. " (" .. candidate.id .. ")", target, loadVehicle, candidate.id)
            end
        elseif candidates[1] then
            menu:addOption(label, target, loadVehicle, candidates[1].id)
        elseif #displays == 0 then
            menu:addOption(label).notAvailable = true
        end
        for _, point in ipairs(displays) do
            menu:addOption(getText("IGUI_AcesRailCargo_loadDisplay"), target, function()
                send(player, car, "loadDisplay", {x=point.x,y=point.y})
            end)
        end
    elseif #value == 36 and C.tieDownsEnabled() then
        local rendered = loaded[car] and loaded[car][slot+1]
        local action = rendered == "1" and "secureCargo" or "releaseCargo"
        menu:addOption(getText("IGUI_AcesRailCargo_" .. action), target, function()
            send(player, car, action, {slot = slot, token = value})
        end)
    end

    if not value or #value ~= 36 then return end
    if slot ~= 0 then
        menu:addOption(getText("IGUI_AcesRailCargo_unloadCart"), target, function()
            send(player, car, "unload", {slot = slot, side = 1, token = value})
        end)
    else
        local unit = C.unit(car)
        local action = unit and packAction(car, unit.kind)
        if action then
            menu:addOption(getText("IGUI_AcesRailCargo_" .. action), target, function()
                send(player, car, action, {token=value})
            end)
        end
        local row = menu:addOption(getText("IGUI_AcesRailCargo_unloadAircraft"))
        local child = ISContextMenu:getNew(menu)
        menu:addSubMenu(row, child)
        for _, direction in ipairs(directions) do
            local side = direction.side
            child:addOption(getText("IGUI_AcesRailCargo_" .. direction.key), target, function()
                unloadAt(player, car, value, side)
            end)
        end
    end
end

local function pointedFlatcar(player, context)
    if not (context.requestX and context.requestY and isoToScreenX and isoToScreenY) then return end
    local index = player:getPlayerNum()
    local sx, sy = context.requestX, context.requestY
    return C.nearest(player, nil, nil, function(unit)
        local dx, dy = C.facing(unit)
        local z = unit.z + C.deckHeight
        for _, section in ipairs(C.deckSections(unit.kind)) do
            local back, front, width = section[1], section[2], section[3]
            local corners = {{back,-width}, {front,-width}, {front,width}, {back,width}}
            local first, previous, positive, negative
            for i = 1, 5 do
                local point = corners[(i-1)%4+1]
                local wx, wy = unit.x+dx*point[1]-dy*point[2], unit.y+dy*point[1]+dx*point[2]
                local nextPoint = i == 5 and first or {isoToScreenX(index,wx,wy,z), isoToScreenY(index,wx,wy,z)}
                if previous then
                    local cross = (nextPoint[1]-previous[1])*(sy-previous[2])-(nextPoint[2]-previous[2])*(sx-previous[1])
                    positive, negative = positive or cross>.01, negative or cross<-.01
                    if positive and negative then break end
                end
                first, previous = first or nextPoint, nextPoint
            end
            if (positive and not negative) or (negative and not positive) then return true end
        end
        return false
    end)
end

Events.OnFillWorldObjectContextMenu.Add(function(playerIndex, context, objects, test)
    if test then return end
    local player = getSpecificPlayer(playerIndex)
    if not player or not player:getCurrentSquare() or player:getVehicle() then return end
    local target = objects and objects[1]
    local square = target and target.getSquare and target:getSquare()
    local car, kind = pointedFlatcar(player, context)
    if not car and (square or not context.requestX or not context.requestY) then
        car, kind = C.nearest(player, nil, square)
    end
    if not car then return end
    local row = context:addOption(getText("IGUI_AcesRailCargo_menu"))
    local menu = ISContextMenu:getNew(context)
    context:addSubMenu(row, menu)
    local unit, speed = C.unit(car)
    if not unit or not speed or speed > .08 or unit.derailed then
        menu:addOption(getText("IGUI_AcesRailCargo_stop")).notAvailable = true
        return
    end
    send(player, car, "view", {withReceipt = true})
    addOptions(menu, player, car, 0, target)
    if kind ~= C.kind then return end
    local corners = {"cartLeft", "cartRight"}
    for slot, label in ipairs(corners) do
        local corner = menu:addOption(getText("IGUI_AcesRailCargo_" .. label))
        local child = ISContextMenu:getNew(menu)
        menu:addSubMenu(corner, child)
        addOptions(child, player, car, slot, target)
    end
end)

local records = {}
Events.OnTick.Add(function()
    local now = getTimestampMs()
    if now < nextVisualUpdate then return end
    nextVisualUpdate = now + 1250
    local p = getPlayer()
    if not p or not RR.Body or not RR.Body.records then return end
    local seen = {}
    for _, record in ipairs(RR.Body.records(records)) do
        for _, unit in ipairs(record.units or {}) do
            if C.isFlatcar(unit.kind) and unit.id and unit.animal then
                local animal = unit.animal
                if (animal:getX()-p:getX())^2 + (animal:getY()-p:getY())^2 < 78^2 then
                    seen[unit.id] = animal
                    send(p, unit.id, "view", {withReceipt = true})
                    C.showCargo(animal, loaded[unit.id])
                end
            end
        end
    end
    for car in pairs(visible) do
        if not seen[car] then loaded[car], status[car] = nil, nil end
    end
    visible = seen
end)
Events.OnGameStart.Add(function() status, loaded, visible, nextVisualUpdate = {}, {}, {}, 0 end)
