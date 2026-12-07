-- Real USA's F-16 is a static monument. Its complete footprint is encoded
-- relative to sprite 38. The runs record level, y, first x, first sprite and count.
local rows = {
    {0, -5, -1, 0, 4},
    {0, -4, -1, 4, 4},
    {0, -3, -4, 8, 1},
    {0, -3, 0, 9, 4},
    {0, -2, 0, 13, 5},
    {0, -1, -5, 18, 3},
    {0, -1, -1, 21, 8},
    {0, -1, 8, 29, 4},
    {0, 0, -5, 33, 17},
    {0, 1, -4, 50, 3},
    {0, 1, 0, 53, 6},
    {0, 2, -4, 59, 2},
    {0, 2, 0, 61, 4},
    {0, 3, -1, 65, 4},
    {0, 4, -1, 69, 4},
    {1, -1, -4, 73, 13},
    {1, 0, -4, 86, 13},
}

local R = {
    cargoId = "Railroaded.RealUSAF16",
    halfLength = 9,
    halfWidth = 6,
}
local prefix = "rusa_f16_01_"
local anchorSprite = prefix .. "38"
local tiles = {}
for _, row in ipairs(rows) do
    for i = 0, row[5] - 1 do
        tiles[#tiles + 1] = {x=row[3]+i, y=row[2], z=row[1], sprite=prefix..(row[4]+i)}
    end
end

local function key(x, y, z)
    return x .. ":" .. y .. ":" .. z
end

local dataName = "AcesRailRealUSADisplays"
local worldTiles

local function saved()
    local state = ModData.getOrCreate(dataName)
    state.cargo = state.cargo or {}
    state.tiles = state.tiles or {}
    worldTiles = state.tiles
    return state
end

local function find(square, name)
    if not square then return nil end
    local objects = square:getObjects()
    for i = objects:size()-1, 0, -1 do
        local object = objects:get(i)
        local sprite = object:getSprite()
        if sprite and sprite:getName() == name then return object end
    end
end

function R.findNearby(player, wagon)
    if not getSprite(anchorSprite) then return {} end
    local x,y,z = player:getX(), player:getY(), player:getCurrentSquare():getZ()
    local tx,ty = wagon.x, wagon.y
    local cell, found = getCell(), {}
    if not cell then return found end
    for ax = math.ceil(x-12), math.floor(x+12) do
        for ay = math.ceil(y-12), math.floor(y+12) do
            if (ax-x)^2+(ay-y)^2 <= 12^2 and (ax-tx)^2+(ay-ty)^2 <= 15^2
                and find(cell:getGridSquare(ax,ay,z),anchorSprite) then
                found[#found+1] = {x=ax,y=ay}
            end
        end
    end
    return found
end

function R.status(car)
    local state = ModData.get(dataName)
    return state and state.cargo and state.cargo[tostring(car)]
end

local function apply(square, entry)
    local object = find(square,entry.sprite)
    if entry.present then
        if object then return end
        local sprite = getSprite(entry.sprite)
        if not sprite then return end
        object = IsoObject.new(getCell(),square,sprite)
        square:AddTileObject(object)
        if isServer() then object:transmitCompleteItemToClients() end
    elseif object then
        if isServer() then square:transmitRemoveItemFromSquare(object)
        else square:RemoveTileObject(object) end
    end
end

local function commit(state, placements, present)
    for _, placement in ipairs(placements) do
        state.tiles[placement.key] = {sprite=placement.sprite,present=present}
    end
    for _, placement in ipairs(placements) do
        apply(placement.square,state.tiles[placement.key])
    end
end

function R.load(car, x, y, z)
    local cell, placements = getCell(), {}
    for _, tile in ipairs(tiles) do
        local sx,sy,sz = x+tile.x,y+tile.y,z+tile.z
        local square = cell:getGridSquare(sx,sy,sz)
        if not find(square,tile.sprite) then return "incompleteDisplay" end
        placements[#placements+1] = {square=square,sprite=tile.sprite,key=key(sx,sy,sz)}
    end
    local state = saved()
    if state.cargo[tostring(car)] then return "busy" end
    state.cargo[tostring(car)] = getRandomUUID()
    commit(state,placements,false)
    return "displayLoaded"
end

local function blocked(square)
    local flags = square:getProperties()
    return square:getVehicleContainer() or flags:has(IsoFlagType.collideN)
        or flags:has(IsoFlagType.collideW) or flags:has(IsoFlagType.water)
end

function R.unload(car, receipt, cx, cy, level)
    local state = saved()
    if state.cargo[tostring(car)] ~= receipt then return "empty" end
    if level >= 31 then return "unsafeGround" end
    -- Preserve the native monument orientation. Sprite 38 sits three tiles
    -- west of the centre of the footprint.
    local x,y = cx-3,cy
    local cell, placements = getCell(), {}
    for _, tile in ipairs(tiles) do
        local sx,sy,sz = x+tile.x,y+tile.y,level+tile.z
        local floor = cell:getGridSquare(sx,sy,level)
        local square = cell:getGridSquare(sx,sy,sz)
        if not getSprite(tile.sprite) then return "missingAircraftMod" end
        if find(square,tile.sprite) or not floor or not floor:TreatAsSolidFloor() or not floor:isFree(true) or blocked(floor)
            or (tile.z > 0 and square and (square:TreatAsSolidFloor() or not square:isFreeOrMidair(true)
                or blocked(square))) then return "unsafeGround" end
        placements[#placements+1] = {square=square,sprite=tile.sprite,key=key(sx,sy,sz),x=sx,y=sy,z=sz}
    end
    for _, placement in ipairs(placements) do
        if not placement.square then
            placement.square = cell:getOrCreateGridSquare(placement.x,placement.y,placement.z)
            if not placement.square then return "unsafeGround" end
        end
    end
    state.cargo[tostring(car)] = nil
    commit(state,placements,true)
    return "displayUnloaded"
end

-- Replay the authoritative tile state when a square streams back in. This
-- also covers a save where the cargo record and the chunk were saved apart.
Events.OnInitGlobalModData.Add(function()
    local state = not isClient() and ModData.get(dataName)
    worldTiles = state and state.tiles or nil
end)
Events.LoadGridsquare.Add(function(square)
    if not worldTiles then return end
    local x,y,z=square:getX(),square:getY(),square:getZ()
    local entry = worldTiles[key(x,y,z)]
    if entry then apply(square,entry) end
    -- Empty upper squares may be absent when world data saved before a chunk.
    -- The lower tile's stream event can recreate its corresponding upper tile.
    local upper=worldTiles[key(x,y,z+1)]
    if upper and upper.present then
        local cell=getCell()
        local above=cell:getGridSquare(x,y,z+1) or cell:getOrCreateGridSquare(x,y,z+1)
        if above then apply(above,upper) end
    end
end)

return R
