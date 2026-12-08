--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local PingService = {}

function PingService.Init()
    print("[PingService] Init")
end

function PingService.Start()
    Remotes.Ping.OnServerEvent:Connect(function(player: Player)
        print("[PingService] Ping recibido de " .. player.Name)
        Remotes.Ping:FireClient(player)
    end)
end

return PingService