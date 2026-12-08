--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))

local PlotService = {}

local plots: { Model } = {}
local ownerOf: { [Player]: Model } = {}

local function setSign(plot: Model, text: string)
    local base = plot.PrimaryPart
    if not base then
        return
    end
    local gui = base:FindFirstChild("Sign")
    if not gui then
        return
    end
    local label = gui:FindFirstChild("Text")
    if label and label:IsA("TextLabel") then
        label.Text = text
    end
end

local function createPlot(index: number): Model
    local cfg = GameConfig.Plots
    local angle = ((index - 1) / cfg.Count) * math.pi * 2
    local position = Vector3.new(math.cos(angle) * cfg.Radius, cfg.Height / 2, math.sin(angle) * cfg.Radius)
    local center = Vector3.new(0, cfg.Height / 2, 0)

    local model = Instance.new("Model")
    model.Name = "Plot_" .. index

    local base = Instance.new("Part")
    base.Name = "Base"
    base.Anchored = true
    base.Size = Vector3.new(cfg.Size, cfg.Height, cfg.Size)
    base.CFrame = CFrame.lookAt(position, center)
    base.Material = Enum.Material.Grass
    base.Color = Color3.fromRGB(106, 155, 84)
    base.TopSurface = Enum.SurfaceType.Smooth
    base.BottomSurface = Enum.SurfaceType.Smooth
    base.Parent = model
    model.PrimaryPart = base

    local objects = Instance.new("Folder")
    objects.Name = "Objects"
    objects.Parent = model

    local sign = Instance.new("BillboardGui")
    sign.Name = "Sign"
    sign.Adornee = base
    sign.Size = UDim2.fromOffset(220, 50)
    sign.StudsOffset = Vector3.new(0, 8, 0)
    sign.AlwaysOnTop = true
    sign.Parent = base

    local label = Instance.new("TextLabel")
    label.Name = "Text"
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundTransparency = 0.4
    label.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextScaled = true
    label.Font = Enum.Font.GothamBold
    label.Text = "Parcela libre"
    label.Parent = sign

    return model
end

local function claimPlot(player: Player): Model?
    for _, plot in plots do
        if plot:GetAttribute("OwnerUserId") == nil then
            plot:SetAttribute("OwnerUserId", player.UserId)
            setSign(plot, "Parcela de " .. player.DisplayName)
            return plot
        end
    end
    return nil
end

local function releasePlot(player: Player)
    local plot = ownerOf[player]
    if not plot then
        return
    end
    plot:SetAttribute("OwnerUserId", nil)
    setSign(plot, "Parcela libre")
    local objects = plot:FindFirstChild("Objects")
    if objects then
        objects:ClearAllChildren()
    end
    ownerOf[player] = nil
end

local function moveToPlot(player: Player, character: Model)
    character:WaitForChild("HumanoidRootPart", 10)
    local plot = ownerOf[player]
    if not plot or not plot.PrimaryPart then
        return
    end
    local base = plot.PrimaryPart
    character:PivotTo(base.CFrame * CFrame.new(0, base.Size.Y / 2 + 4, 0))
end

local function onPlayerAdded(player: Player)
    local plot = claimPlot(player)
    if not plot then
        player:Kick("Servidor lleno. Entra a otro servidor.")
        return
    end
    ownerOf[player] = plot

    player.CharacterAdded:Connect(function(character)
        moveToPlot(player, character)
    end)
    if player.Character then
        task.spawn(moveToPlot, player, player.Character)
    end
end

-- API publica para otros Services
function PlotService.GetPlot(player: Player): Model?
    return ownerOf[player]
end

function PlotService.Init()
    local folder = Instance.new("Folder")
    folder.Name = "Plots"
    folder.Parent = Workspace

    for i = 1, GameConfig.Plots.Count do
        local plot = createPlot(i)
        plot.Parent = folder
        table.insert(plots, plot)
    end
    print("[PlotService] Parcelas creadas:", #plots)
end

function PlotService.Start()
    Players.PlayerAdded:Connect(onPlayerAdded)
    for _, player in Players:GetPlayers() do
        task.spawn(onPlayerAdded, player)
    end
    Players.PlayerRemoving:Connect(releasePlot)
end

return PlotService