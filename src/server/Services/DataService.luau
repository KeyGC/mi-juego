--!strict
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))

local STORE_NAME = "PlayerData_v1"
local AUTOSAVE_INTERVAL = 60
local MAX_RETRIES = 3

local store = DataStoreService:GetDataStore(STORE_NAME)
local cache: { [Player]: Types.PlayerData } = {}
local loaded: { [Player]: boolean } = {}

local DataService = {}

local function defaultData(): Types.PlayerData
    return { Coins = 0 }
end

local function withRetries(fn: () -> any): (boolean, any)
    local ok: boolean, result: any = false, nil
    for attempt = 1, MAX_RETRIES do
        ok, result = pcall(fn)
        if ok then
            return true, result
        end
        warn("[DataService] Intento " .. attempt .. " fallo: " .. tostring(result))
        task.wait(attempt * 2)
    end
    return false, result
end

local function keyFor(player: Player): string
    return "Player_" .. player.UserId
end

local function createLeaderstats(player: Player, data: Types.PlayerData)
    local folder = Instance.new("Folder")
    folder.Name = "leaderstats"

    local coins = Instance.new("IntValue")
    coins.Name = "Coins"
    coins.Value = data.Coins
    coins.Parent = folder

    folder.Parent = player
end

local function loadData(player: Player)
    local ok, result = withRetries(function()
        return store:GetAsync(keyFor(player))
    end)

    if not ok then
        warn("[DataService] No se pudo cargar a " .. player.Name)
        player:Kick("No se pudieron cargar tus datos. Intenta de nuevo.")
        return
    end

    -- Si el jugador salio mientras cargaba, no hacemos nada
    if player.Parent ~= Players then
        return
    end

    local data = defaultData()
    if type(result) == "table" and type(result.Coins) == "number" then
        data.Coins = result.Coins
    end

    cache[player] = data
    loaded[player] = true
    createLeaderstats(player, data)
    print("[DataService] Datos cargados de " .. player.Name .. " | Coins = " .. data.Coins)
end

local function saveData(player: Player)
    -- Solo guardamos si los datos se cargaron bien (evita pisar datos reales con los por defecto)
    if not loaded[player] then
        return
    end
    local data = cache[player]
    if not data then
        return
    end

    local ok = withRetries(function()
        store:SetAsync(keyFor(player), data)
    end)

    if ok then
        print("[DataService] Guardado: " .. player.Name .. " | Coins = " .. data.Coins)
    else
        warn("[DataService] NO se pudo guardar a " .. player.Name)
    end
end

local function onPlayerRemoving(player: Player)
    saveData(player)
    cache[player] = nil
    loaded[player] = nil
end

-- API publica para otros Services
function DataService.GetData(player: Player): Types.PlayerData?
    if not loaded[player] then
        return nil
    end
    return cache[player]
end

function DataService.AddCoins(player: Player, amount: number)
    local data = DataService.GetData(player)
    if not data then
        return
    end
    data.Coins += amount

    local leaderstats = player:FindFirstChild("leaderstats")
    local coinsValue = leaderstats and leaderstats:FindFirstChild("Coins")
    if coinsValue and coinsValue:IsA("IntValue") then
        coinsValue.Value = data.Coins
    end
end

function DataService.Init()
    print("[DataService] Init")
end

function DataService.Start()
    Players.PlayerAdded:Connect(loadData)
    for _, player in Players:GetPlayers() do
        task.spawn(loadData, player)
    end

    Players.PlayerRemoving:Connect(onPlayerRemoving)

    game:BindToClose(function()
        for _, player in Players:GetPlayers() do
            saveData(player)
        end
    end)

    task.spawn(function()
        while true do
            task.wait(AUTOSAVE_INTERVAL)
            for _, player in Players:GetPlayers() do
                saveData(player)
            end
        end
    end)
end

return DataService