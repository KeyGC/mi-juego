--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

Remotes.Ping.OnClientEvent:Connect(function()
    print("[Client] Pong recibido del servidor")
end)

Remotes.Ping:FireServer()
print("[Client] Ping enviado")