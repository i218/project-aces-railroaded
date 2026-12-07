local C = AcesRailCargo
local prefix = "AcesRailLoad"
local shown = setmetatable({}, {__mode = "k"})
local airframes = {
    D = {"VSCRafaleB", 1, false, true},
    FA = {nil, 1, false, true}, FP = {nil, 1, false, true},
    E = {"Cessna172", 2}, P = {"PA18SuperCub", 2}, H = {"MidwestHornet", 3},
    M = {"MiG29", 2}, U = {"UH1BHuey", 6, true}, N = {"MH92Nightfang", 4, true},
    S = {"AH1SuperCobra", 2, true},
}

local workshopByCode = {}
for script, profile in pairs(C.workshopAircraft) do
    workshopByCode[profile.code] = {script:sub(6), profile.components}
end

local function makeParts(presentation, secured, reserveCan)
    if presentation == "FAD" then presentation = "FA" end
    local code = presentation:upper()
    local airframe = airframes[code] or workshopByCode[code]
    if not airframe then return end
    local scripts = getScriptManager()
    if airframe[1] and not scripts:getVehicle("Base." .. airframe[1]) then return end
    local direction = code == presentation and "Forward" or "Reverse"
    local parts = {}
    local function add(component, external)
        local model = prefix .. code .. component
        local script = scripts:getModelScript("Base." .. model)
        if not script then return false end
        local texture = script:getTextureName()
        if external and texture and texture ~= "" and
            not getTexture("media/textures/" .. texture .. ".png") then return false end
        local item = instanceItem("Base." .. model)
        if not item then return false end
        parts[model .. direction] = item
        return true
    end
    for i = 1, airframe[2] do
        if not add(i, not airframe[4]) then return end
    end
    if (airframe[3] or code == "M") and not add("Rack") then return end
    if secured and not add("Ties") then return end
    if reserveCan then add("ReserveCan", true) end
    return parts
end

local function livery(plane, left, right, presentation)
    local mask = plane .. left .. right
    if mask == "000" then return "AcesRailFlatcar" end
    if plane ~= "0" then
        if presentation == "R" or presentation == "f" then return "AcesRailFlatcarReverse" .. mask end
        if presentation == "A" then return "AcesRailFlatcarRafale" .. mask end
        if presentation == "B" then return "AcesRailFlatcarRafaleReverse" .. mask end
        if presentation == "D" then return "AcesRailFlatcarRafale" .. mask end
        if presentation == "d" then return "AcesRailFlatcarRafaleReverse" .. mask end
        if presentation ~= "" and presentation ~= "F" then return "AcesRailFlatcarCrated" .. mask end
    end
    if mask == "100" then return "AcesRailFlatcarLoaded" end
    return "AcesRailFlatcarCargo" .. mask
end

function C.showCargo(animal, bits)
    local visual = animal:getAnimalVisual()
    if not visual then return end
    local plane, left, right = "0", "0", "0"
    local presentation = ""
    if bits then
        plane, left, right = bits[1], bits[2], bits[3]
        if plane ~= "0" then presentation = bits.presentation or "" end
    end
    local reserveCan = bits and bits.reserveCan == true
    local key = plane .. left .. right .. presentation .. (reserveCan and "+" or "")
    local state = shown[animal]
    if not state or state.key ~= key then
        local parts
        if state and state.plane == plane and state.presentation == presentation and state.reserveCan == reserveCan then
            parts = state.parts
        elseif presentation ~= "" then
            parts = makeParts(presentation, plane == "2", reserveCan)
        end
        if not state or state.parts ~= parts then
            for location in pairs(state and state.parts or {}) do animal:setAttachedItem(location, nil) end
            for location, item in pairs(parts or {}) do
                AttachedLocations.getGroup("Animal"):getOrCreateLocation(location):setAttachmentName(location)
                animal:setAttachedItem(location, item)
            end
        end
        local skin
        if parts and presentation:upper() == "D" then
            skin = "AcesRailFlatcarPacked0" .. left .. right
        else
            skin = livery(parts and "0" or plane, left, right, presentation)
        end
        state = {key = key, plane = plane, presentation = presentation, parts = parts, skin = skin, reserveCan = reserveCan}
        shown[animal] = state
    end
    for location, item in pairs(state.parts or {}) do
        if animal:getAttachedItem(location) ~= item then animal:setAttachedItem(location, item) end
    end
    if visual:getSkinTexture() ~= state.skin then
        visual:setSkinTextureName(state.skin)
        animal:resetModelNextFrame()
    end
end
