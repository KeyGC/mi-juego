--!strict
-- Todos los RemoteEvents del juego se declaran aqui, en un solo lugar.
-- Para agregar uno nuevo, solo anade su nombre a la lista NAMES.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = { "Ping" }

local folder: Folder

if RunService:IsServer() then
    folder = Instance.new("Folder")
    folder.Name = "Remotes"
    for _, name in NAMES do
        local remote = Instance.new("RemoteEvent")
        remote.Name = name
        remote.Parent = folder
    end
    folder.Parent = ReplicatedStorage
else
    folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

local Remotes: { [string]: RemoteEvent } = {}
for _, name in NAMES do
    Remotes[name] = folder:WaitForChild(name) :: RemoteEvent
end

return Remotes