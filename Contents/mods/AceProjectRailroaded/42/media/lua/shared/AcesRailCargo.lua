require "Railroader/RR_API"
require "Railroader/RR_Consist"

AcesRailCargo = AcesRailCargo or {}
local C = AcesRailCargo
C.workshopAircraft = require "AcesRailWorkshopAircraft"
local workshopParked = require "AcesRailWorkshopAircraftParked"
C.kind = "car_aces_f16"
C.aircraftOnlyKind = "car_aces_f16_only"
C.cart = "Base.TrailerVSCAmmo"
C.f16 = "Base.VSCF16Block40"
C.cartSetback = 9.45
C.channel = "AcesRailCargo"

local aircraftScripts = {
    [C.f16] = {"F", 9, 5.6, "F", "f"},
    ["Base.VSCRafaleB"] = {"A", 8.5, 6, "A", "B"},
    ["Base.Cessna172"] = {"E", 5, 6.4},
    ["Base.PA18SuperCub"] = {"P", 5, 6.4},
    ["Base.MidwestHornet"] = {"H", 5, 6.4},
    ["Base.MiG29"] = {"M", 10.2, 7.4},
    ["Base.UH1BHuey"] = {"U", 10, 8.5},
    ["Base.MH92Nightfang"] = {"N", 10, 8.5},
    ["Base.AH1SuperCobra"] = {"S", 10, 8.5},
}

function C.aircraftProfile(script)
    local profile=aircraftScripts[script]
    if profile then return profile[1],profile[2],profile[3] end
    profile = C.workshopAircraft[script]
    if profile then return profile.code, profile.length, profile.width end
end

function C.aircraftPresentation(script, reversed, kind)
    local profile = aircraftScripts[script]
    if not profile then
        local workshop = C.workshopAircraft[script]
        if not workshop or (workshop.extended and kind ~= C.kind) then return "C" end
        return reversed and workshop.code:lower() or workshop.code
    end
    -- At full scale the MiG would extend into the next cars on the short wagon.
    if profile[1] == "M" and kind == C.aircraftOnlyKind then return "C" end
    if profile[1] == "A" and kind == C.kind then return reversed and "d" or "D" end
    if profile[4] then return reversed and profile[5] or profile[4] end
    return reversed and profile[1]:lower() or profile[1]
end

function C.canReachCargoVehicle(player, unit, slot, vehicle)
    local square = vehicle:getCurrentSquare()
    if not square or square:getZ() ~= unit.level then return false end
    local x, y = vehicle:getX(), vehicle:getY()
    local wagonRange = slot == 0 and 15 or C.cartSetback + 7.5
    return C.near(player, {x=x, y=y, level=unit.level}, 12)
       and (x-unit.x)^2 + (y-unit.y)^2 <= wagonRange^2
end

function C.canLoadAircraft(vehicle, kind, checkParked)
    if not vehicle then return false end
    local script = vehicle:getScriptName()
    if aircraftScripts[script] then return true end
    local profile = C.workshopAircraft[script]
    if not profile or (profile.extended and kind ~= C.kind) then return false end
    return not checkParked or workshopParked(vehicle, profile)
end

function C.tieDownsEnabled()
    local options = SandboxVars and SandboxVars.AcesRailCargo
    return options and options.VisualTieDowns == true
end
local fullFlatcar = {
    seats = 0, trucks = 2, bodyLength = 20.5825, bodyWidth = 4.7, couplerOver = 0.55,
    truckFrac = 0.72, truckAxleHalf = 0.89, mass = 29, cutHeight = 4.05,
    animal = "rr_car_aces_f16", truckAnimal = "rr_car_bx40_truck",
    couplerAnimal = "rr_car_bx40_coupler",
}
local aircraftOnlyFlatcar = {}
for key, value in pairs(fullFlatcar) do aircraftOnlyFlatcar[key] = value end
aircraftOnlyFlatcar.animal = "rr_car_aces_f16_only"
aircraftOnlyFlatcar.bodyLength = 13.965
aircraftOnlyFlatcar.bodyWidth = 3.68
aircraftOnlyFlatcar.truckFrac = 0.654
aircraftOnlyFlatcar.mass = 25

RR.Consist.KINDS[C.kind] = fullFlatcar
RR.Consist.KINDS[C.aircraftOnlyKind] = aircraftOnlyFlatcar
RR.Consist.KIND_ALIASES.acesf16 = C.kind
RR.Consist.KIND_ALIASES.acesf16only = C.aircraftOnlyKind
RR.Consist.KIND_ALIASES.acesaircraft = C.kind
RR.Consist.KIND_ALIASES.acesaircraftonly = C.aircraftOnlyKind

function C.isFlatcar(kind)
    return kind == C.kind or kind == C.aircraftOnlyKind
end

-- Rendered deck dimensions in world tiles. The long wagon only widens
-- around the two cart bays, and its deck is asymmetric along the rails.
local deckSections = {
    [C.kind] = {{-11.55, 9.0325, 1.80075}, {-11.4555, -6.4575, 2.34675}},
    [C.aircraftOnlyKind] = {{-6.9825, 6.9825, 1.80075}},
}

function C.deckSections(kind) return deckSections[kind] end

C.deckHeight = 1.157 * 1.05 / 3

function C.unit(id, visualOnly)
    local api = RR.API
    if api.VERSION < 1 or not api.available() or not api.unitOf then return end
    local owner, index, cut = api.unitOf(id)
    if not owner then return end
    local unit = (api.units(owner, {}) or {})[index]
    if not unit or unit.id ~= id or not C.isFlatcar(unit.kind) or not unit.x or not unit.dirX then return end
    if not unit.z or unit.z ~= unit.z then return end
    -- Rail poses can include fractional geometry height. The floor is the nearest
    -- tile level, and transits through a ramp are refused.
    unit.level = math.floor(unit.z + 0.5)
    if not visualOnly and math.abs(unit.z - unit.level) > 0.22 then return end
    if cut then return unit, 0, owner end
    for _, train in ipairs(api.trains({})) do
        if train.id == owner then
            if train.derailed and not visualOnly then return end
            return unit, train.absSpeed, owner
        end
    end
end

function C.near(player, unit, range)
    local square = player and player:getCurrentSquare()
    if not square or square:getZ() ~= unit.level or player:isDead() or player:getVehicle() then return false end
    local dx, dy = player:getX() - unit.x, player:getY() - unit.y
    if unit.kind == C.kind then
        local fx, fy = C.facing(unit)
        local extension = (RR.Consist.KINDS[C.kind].bodyLength - 19.0) / 2
        local shift = math.max(-extension, math.min(extension, dx * fx + dy * fy))
        dx, dy = dx - shift * fx, dy - shift * fy
    end
    return dx * dx + dy * dy <= range * range
end

function C.facing(unit)
    local flip = unit.flipped and -1 or 1
    return unit.facingX or unit.dirX * flip, unit.facingY or unit.dirY * flip
end

local function targetDistance(unit, square)
    if not square then return 0 end
    if square:getZ() ~= math.floor(unit.z+.5) then return end
    local dx, dy = C.facing(unit)
    local x, y = square:getX()+.5-unit.x, square:getY()+.5-unit.y
    local along, across = x*dx+y*dy, math.abs(x*dy-y*dx)
    for _, section in ipairs(C.deckSections(unit.kind)) do
        if along >= section[1]-2 and along <= section[2]+2 and across <= section[3]+2 then
            return x*x+y*y
        end
    end
end

function C.nearest(player, trainId, square, accepts)
    if not RR.API.available() then return end
    local nearest, kind, range = nil, nil, math.huge
    local function search(list)
        for _, owner in ipairs(list) do
            for _, unit in ipairs(RR.API.units(owner.id, {}) or {}) do
                if C.isFlatcar(unit.kind) and unit.x and unit.z then
                    local dx, dy = player:getX() - unit.x, player:getY() - unit.y
                    local dist = square and targetDistance(unit, square) or (not square and dx*dx+dy*dy)
                    unit.level = math.floor(unit.z + 0.5)
                    if dist and dist <= range and C.near(player, unit, 11) and (not accepts or accepts(unit)) then
                        nearest, kind, range = unit.id, unit.kind, dist
                    end
                end
            end
        end
    end
    if trainId then
        search({{id = trainId}})
    else
        search(RR.API.trains({}))
        search(RR.API.cuts({}))
    end
    return nearest, kind
end
