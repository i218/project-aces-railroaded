require "AcesRailCargo"
require "AcesRailCargoStorage"
local C = AcesRailCargo
local storage = C.storage
local display = require "AcesRailRealUSADisplay"
C.realUSADisplay = display

local function integer(n, lo, hi)
    return type(n) == "number" and n >= lo and n <= hi and n == math.floor(n)
end

local function status(car, slot)
    if slot == 0 then
        local receipt = display.status(car)
        if receipt then return receipt end
    end
    if not storage.legacy(car,slot) then return storage.status(car,slot) end
    if AcesRailroadedSlotStatus then return AcesRailroadedSlotStatus(car,slot) end
    return "busy"
end

local function aircraftScript(car)
    if display.status(car) then return display.cargoId end
    if not storage.legacy(car,0) then return storage.script(car,0) end
    if AcesRailroadedCargoAircraft then return AcesRailroadedCargoAircraft(car) end
end

local function unload(player, car, slot, token, x, y, level, heading, length, width)
    local range = slot==0 and math.max(25, length+17) or 18
    if not C.near(player,{x=x+.5,y=y+.5,level=level},range) then return "unsafeGround" end
    if not storage.legacy(car,slot) then return storage.unload(car,slot,token,x,y,level,heading,length,width) end
    if AcesRailroadedUnloadSlot then return AcesRailroadedUnloadSlot(player,car,slot,token,x,y,level,heading) end
    return "busy"
end

-- A released rope belongs to the cargo receipt, not a reused slot.
local function released()
    return ModData.getOrCreate("AcesRailCargoReleasedTieDowns")
end

local function slotKey(car, slot)
    return tostring(car) .. ":" .. slot
end

local function visualState(car, slot, result, enabled)
    if result == "empty" then
        if enabled then released()[slotKey(car, slot)] = nil end
        return "0"
    end
    if #result ~= 36 then return "-" end
    return enabled and released()[slotKey(car, slot)] ~= result and "2" or "1"
end

-- Bind the direction to the same receipt as the parked airframe. During
-- asynchronous removal the receipt is hidden, so bind it on the first status.
local function facingRecord(car, receipt)
    local saved = ModData.getOrCreate("AcesRailCargoLoadFacing")
    local key = tostring(car)
    if receipt == "empty" then
        saved[key] = nil
        local packs = ModData.get("AcesRailCargoF16Packing")
        if packs then packs[key] = nil end
        return false
    end
    if #receipt ~= 36 then return false end
    local reversed = storage.metadata(car, 0, receipt, "reversed")
    if type(reversed) == "boolean" then return reversed end
    local row = saved[key]
    if not row then return false end
    if not row.token then row.token = receipt end
    return row.token == receipt and row.reversed == true
end

local function aircraftStatus(car)
    local receipt = status(car, 0)
    return receipt, facingRecord(car, receipt)
end

local function presentationFor(car, receipt, script, reversed, kind)
    if script == display.cargoId then return "FAD" end
    if script ~= C.f16 then
        return script and C.aircraftPresentation(script, reversed, kind) or ""
    end
    local row = ModData.getOrCreate("AcesRailCargoF16Packing")[tostring(car)]
    local packedByDefault = kind == C.kind
    if row and row.token == receipt and row.packed ~= packedByDefault then
        local code = row.packed and "FP" or "FA"
        return reversed and code:lower() or code
    end
    return C.aircraftPresentation(script, reversed, kind)
end

local function overlapsRail(x, y, level, dx, dy, halfLength, halfWidth)
    -- The native clearance covers world safety. Consist bodies can be draw-only
    -- animals, so also exclude the full oriented footprint of each nearby unit.
    local function clear(owners)
        for _, owner in ipairs(owners) do
            for _, unit in ipairs(RR.API.units(owner.id, {}) or {}) do
                if unit.x and unit.y and unit.z and unit.dirX and unit.dirY
                   and math.abs(unit.z-level) < .55 then
                    local kind = RR.Consist.KINDS[unit.kind]
                    local l = unit.couplerHalf or unit.halfLength
                              or (kind and kind.bodyLength and kind.bodyLength/2+(kind.couplerOver or 0))
                    local w = unit.halfWidth or (kind and kind.bodyWidth and kind.bodyWidth/2)
                    if l and w then
                        local ux, uy = C.facing(unit)
                        local along = math.abs(ux*dx + uy*dy)
                        local across = math.abs(ux*dy - uy*dx)
                        local px, py = x-unit.x, y-unit.y
                        if math.abs(px*dx+py*dy) <= halfLength+l*along+w*across
                           and math.abs(px*dy-py*dx) <= halfWidth+l*across+w*along
                           and math.abs(px*ux+py*uy) <= l+halfLength*along+halfWidth*across
                           and math.abs(px*uy-py*ux) <= w+halfLength*across+halfWidth*along then
                            return false
                        end
                    end
                end
            end
        end
        return true
    end
    return not (clear(RR.API.trains({})) and clear(RR.API.cuts({})))
end

function C.handle(command, player, args)
    if type(args) ~= "table" or not integer(args.car, 1, 2147483647) then return "unavailable" end
    local unit, speed = C.unit(args.car, command == "view")
    if not unit then return "tooFar" end
    if command == "view" then
        if player:isDead() or (player:getX()-unit.x)^2 + (player:getY()-unit.y)^2 > 80^2 then return "tooFar" end
        local mask, enabled = {"0", "0", "0"}, C.tieDownsEnabled()
        local lastSlot = unit.kind == C.kind and 2 or 0
        local receipt, reversed = aircraftStatus(args.car)
        local nearby = args.withReceipt == true and C.near(player, unit, 11)
        local statuses = nearby and {receipt}
        mask[1] = visualState(args.car, 0, receipt, enabled)
        for slot = 1, lastSlot do
            local result = status(args.car, slot)
            mask[slot+1] = visualState(args.car, slot, result, enabled)
            if nearby then statuses[slot+1] = result end
        end
        local script = #receipt == 36 and aircraftScript(args.car) or nil
        local profile = C.workshopAircraft[script]
        local presentation = presentationFor(args.car, receipt, script, reversed, unit.kind)
        local appearance = table.concat(mask) .. presentation
        local reserve = profile and profile.reserveCan and storage.metadata(args.car, 0, receipt, "reserveCan")
        if nearby and #receipt == 36 then appearance = appearance .. ":" .. receipt end
        return appearance, reserve == true, statuses or nil
    end
    if not C.near(player, unit, 11) then return "tooFar" end
    local slot = args.slot
    if slot == nil then slot = 0 end
    local lastSlot = unit.kind == C.kind and 2 or 0
    if not integer(slot, 0, lastSlot) then return "unavailable" end
    if command == "status" then
        if slot == 0 then
            local receipt = aircraftStatus(args.car)
            return receipt
        end
        return status(args.car, slot)
    end
    if not speed or speed > 0.08 or unit.derailed then return "stop" end
    if command == "loadDisplay" then
        if slot ~= 0 or unit.kind ~= C.kind then return "unavailable" end
        if status(args.car, 0) ~= "empty" then return "busy" end
        local x, y = args.x, args.y
        if not integer(x, unit.x-15, unit.x+15) or not integer(y, unit.y-15, unit.y+15)
            or (x-unit.x)^2 + (y-unit.y)^2 > 15^2
            or not C.near(player, {x=x,y=y,level=unit.level}, 12) then return "unsafeGround" end
        return display.load(args.car, x, y, unit.level)
    end
    if command == "pack" or command == "unpack" then
        local receipt = status(args.car, 0)
        if slot ~= 0 or #receipt ~= 36 or receipt ~= args.token then return "busy" end
        if aircraftScript(args.car) ~= C.f16 then return "unavailable" end
        local packed = command == "pack"
        ModData.getOrCreate("AcesRailCargoF16Packing")[tostring(args.car)] = {token=receipt,packed=packed}
        return packed and "packed" or "unpacked"
    end
    if command == "secureCargo" or command == "releaseCargo" then
        if not C.tieDownsEnabled() then return "unavailable" end
        local receipt = status(args.car, slot)
        if #receipt ~= 36 or receipt ~= args.token then return "busy" end
        local key = slotKey(args.car, slot)
        if command == "releaseCargo" then
            released()[key] = receipt
            return "tiesReleased"
        end
        released()[key] = nil
        return "tiesSecured"
    end
    if command == "load" then
        local unsafe = slot == 0 and "unsafeAircraft" or "unsafeCart"
        if not integer(args.vehicle, 0, 32767) then return unsafe end
        local vehicle = getVehicleById(args.vehicle)
        if not vehicle or vehicle:getId() ~= args.vehicle
            or (slot == 0 and not C.canLoadAircraft(vehicle, unit.kind, true))
            or (slot ~= 0 and vehicle:getScriptName() ~= C.cart)
            or not C.canReachCargoVehicle(player, unit, slot, vehicle) then return unsafe end
        if slot == 0 then
            local receipt = aircraftStatus(args.car)
            if receipt ~= "empty" then return "busy" end
            local dx, dy = C.facing(unit)
            local forward = vehicle:getForwardVector(Vector3f.new())
            local reversed = forward:x()*dx + forward:z()*dy < 0
            local metadata = {reversed = reversed}
            local profile = C.workshopAircraft[vehicle:getScriptName()]
            if profile and profile.reserveCan then
                local part = vehicle:getPartById("GYFuelCan")
                local item = part and part:getInventoryItem()
                metadata.reserveCan = item ~= nil and item:getFullType() == "Base.PetrolCan"
            end
            local result = storage.load(args.car,slot,vehicle,unit.level,metadata)
            if result == "busy" and not storage.supportsMetadata() then
                ModData.getOrCreate("AcesRailCargoLoadFacing")[tostring(args.car)] = {reversed = reversed}
            end
            return result
        end
        if status(args.car,slot)~="empty" then return "busy" end
        local result = storage.load(args.car,slot,vehicle,unit.level)
        return result == "unsafeAircraft" and unsafe or result
    end
    if command == "unload" then
        if not integer(args.side, -1, 1) or (slot ~= 0 and args.side == 0)
            or type(args.token) ~= "string" or #args.token ~= 36 then return "unsafeGround" end
        local dx, dy = C.facing(unit)
        local heading = math.deg(math.atan2(dx, dy))
        if slot == 0 then
            local receipt, reversed = aircraftStatus(args.car)
            if receipt ~= args.token then return receipt == "empty" and "empty" or "busy" end
            local script = aircraftScript(args.car)
            local static = script == display.cargoId
            local _, halfLength, halfWidth = C.aircraftProfile(script)
            if static then halfLength, halfWidth = display.halfLength, display.halfWidth end
            if not halfLength then return "unavailable" end
            local wagon = RR.Consist.KINDS[unit.kind]
            local along = static and (math.abs(dx)*halfLength + math.abs(dy)*halfWidth) or halfLength
            local across = static and (math.abs(dy)*halfLength + math.abs(dx)*halfWidth) or halfWidth
            local x, y
            if args.side == 0 then
                local behind = wagon.bodyLength/2 + wagon.couplerOver + along + .95
                x, y = math.floor(unit.x-dx*behind), math.floor(unit.y-dy*behind)
            else
                local lateral = args.side * math.max(10, wagon.bodyWidth/2 + across + 1.25)
                x = math.floor(unit.x - dy * lateral)
                y = math.floor(unit.y + dx * lateral)
            end
            if static then
                if not C.near(player,{x=x+.5,y=y+.5,level=unit.level},math.max(25,along+17))
                    or overlapsRail(x+.5,y+.5,unit.level,1,0,halfLength,halfWidth) then return "unsafeGround" end
                return display.unload(args.car, receipt, x, y, unit.level)
            end
            if overlapsRail(x+.5, y+.5, unit.level, dx, dy, halfLength, halfWidth) then return "unsafeGround" end
            if reversed then heading = heading + 180 end
            return unload(player,args.car,slot,args.token,x,y,unit.level,heading,halfLength,halfWidth)
        end
        local side = slot == 1 and -1 or 1
        local x = math.floor(unit.x - dx * C.cartSetback - dy * side * 5)
        local y = math.floor(unit.y - dy * C.cartSetback + dx * side * 5)
        if overlapsRail(x+.5, y+.5, unit.level, dx, dy, 3.5, 1.5) then return "unsafeGround" end
        return unload(player,args.car,slot,args.token,x,y,unit.level,heading,3.5,1.5)
    end
    return "unavailable"
end

local nextCheck = 0
Events.OnTick.Add(function()
    if isClient() then return end
    local now = getTimestampMs()
    if now < nextCheck then return end
    nextCheck = now + 500
    storage.tick(now)
    if AcesRailroadedCargoTick then AcesRailroadedCargoTick() end
end)
