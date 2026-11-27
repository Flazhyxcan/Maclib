--[[
	MacLib Dashboard Extension
	Native dashboard for the modernized MacLib.
	Features: Profile + greeting, live stats, server tools, Discord, privacy, music player.
]]

local DashboardExt = {}

local function GetService(name)
	return (cloneref and cloneref(game:GetService(name))) or game:GetService(name)
end

local HttpService = GetService("HttpService")
local Players = GetService("Players")
local RunService = GetService("RunService")
local TweenService = GetService("TweenService")
local TeleportService = GetService("TeleportService")
local UserInputService = GetService("UserInputService")
local StatsService = GetService("Stats")
local VirtualUser = GetService("VirtualUser")
local SoundService = GetService("SoundService")
local MarketplaceService = GetService("MarketplaceService")
local LocalizationService = GetService("LocalizationService")

local LocalPlayer = Players.LocalPlayer

local assets = {
	interFont = "rbxassetid://12187365364",
}

--// Helpers
local function Trim(t)
	return (tostring(t or ""):match("^%s*(.-)%s*$")) or ""
end

local function ExtractDiscordInviteCode(Invite)
	Invite = tostring(Invite or "")
	if Trim(Invite) == "" then return "" end
	local Code = Invite:match("discord%.gg/([%w%-]+)") or Invite:match("discord%.com/invite/([%w%-]+)")
	if Code then return Code end
	return Invite:match("^[%s%[%(]*([%w%-]+)") or ""
end

local function GetGreeting()
	local Hour = os.date("*t").hour
	if Hour >= 4 and Hour < 12 then return "Good Morning"
	elseif Hour >= 12 and Hour < 19 then return "How's Your Day Going?"
	elseif Hour >= 19 and Hour <= 23 then return "Sweet Dreams"
	end
	return "You should be asleep"
end

local function GetClockText()
	local Local, Utc = os.date("*t"), os.date("!*t")
	local Diff = (Local.hour * 3600 + Local.min * 60 + Local.sec) - (Utc.hour * 3600 + Utc.min * 60 + Utc.sec)
	Diff = Diff % 86400
	if Diff > 43200 then Diff = Diff - 86400 end
	local Offset = math.floor((Diff / 3600) + 0.5)
	local Zone = ({ [7] = "WIB", [8] = "WITA", [9] = "WIT" })[Offset]
		or ("UTC" .. (Offset >= 0 and "+" or "") .. tostring(Offset))
	return string.format("%02d:%02d:%02d %s", Local.hour, Local.min, Local.sec, Zone)
end

local DayNames = { "Minggu", "Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu" }
local MonthNames = { "Jan", "Feb", "Mar", "Apr", "Mei", "Jun", "Jul", "Agu", "Sep", "Okt", "Nov", "Des" }

local function GetDateText()
	local Now = os.date("*t")
	return string.format("%s, %d %s", DayNames[Now.wday], Now.day, MonthNames[Now.month])
end

local function FormatDuration(Seconds)
	Seconds = math.max(0, math.floor(Seconds))
	return string.format("%02d:%02d:%02d", Seconds // 3600, (Seconds % 3600) // 60, Seconds % 60)
end

local function StatusColor(Value, Good, Warn)
	if Value <= Good then return Color3.fromRGB(80, 220, 120)
	elseif Value <= Warn then return Color3.fromRGB(255, 200, 60)
	end
	return Color3.fromRGB(255, 80, 80)
end

local function CopyToClipboard(Text)
	if setclipboard then setclipboard(Text) return true
	elseif toclipboard then toclipboard(Text) return true
	elseif set_clipboard then set_clipboard(Text) return true
	end
	return false
end

local function ExtractJobId(Input)
	local Text = tostring(Input or "")
	local FromLink = Text:match("[?&]jobId=([%w%-]+)") or Text:match("[?&]gameId=([%w%-]+)")
	if FromLink then return FromLink end
	local Guid = Text:match("(%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x)")
	if Guid then return Guid end
	local Token = Trim(Text):match("^(%x[%x%-]+)$")
	if Token and #Token >= 32 then return Token end
	return nil
end

local function GetCurrentJobId()
	return tostring(game.JobId or "")
end

local function FetchPublicServers(MaxPages)
	local Servers = {}
	local Cursor = nil
	for _ = 1, math.max(1, MaxPages or 1) do
		local Url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100&excludeFullGames=true"):format(game.PlaceId)
		if Cursor then Url = Url .. "&cursor=" .. HttpService:UrlEncode(Cursor) end
		local Success, Body = pcall(function() return game:HttpGet(Url) end)
		if not Success or typeof(Body) ~= "string" or Body == "" then break end
		local Decoded, Data = pcall(HttpService.JSONDecode, HttpService, Body)
		if not Decoded or typeof(Data) ~= "table" or typeof(Data.data) ~= "table" then break end
		for _, Server in Data.data do
			if typeof(Server) == "table" and typeof(Server.id) == "string"
				and Server.id ~= GetCurrentJobId()
				and (tonumber(Server.playing) or 0) < (tonumber(Server.maxPlayers) or math.huge) then
				table.insert(Servers, Server)
			end
		end
		Cursor = typeof(Data.nextPageCursor) == "string" and Data.nextPageCursor or nil
		if not Cursor then break end
	end
	return Servers
end

local function TeleportToJobId(JobId)
	local Ok, Err = pcall(function()
		TeleportService:TeleportToPlaceInstance(game.PlaceId, JobId, LocalPlayer)
	end)
	return Ok, tostring(Err or "")
end

--// UI helpers matching MacLib style
local function Corner(Parent, Radius)
	local C = Instance.new("UICorner")
	C.CornerRadius = UDim.new(0, Radius or 10)
	C.Parent = Parent
	return C
end

local function Stroke(Parent, Trans)
	local S = Instance.new("UIStroke")
	S.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	S.Color = Color3.fromRGB(255, 255, 255)
	S.Transparency = Trans or 0.92
	S.Thickness = 1
	S.Parent = Parent
	return S
end

local function Label(Parent, Text, Size, Trans, Bold)
	local L = Instance.new("TextLabel")
	L.BackgroundTransparency = 1
	L.Text = tostring(Text or "")
	L.TextSize = Size or 13
	L.TextTransparency = Trans or 0.3
	L.TextColor3 = Color3.fromRGB(255, 255, 255)
	L.TextXAlignment = Enum.TextXAlignment.Left
	L.TextYAlignment = Enum.TextYAlignment.Center
	L.TextTruncate = Enum.TextTruncate.AtEnd
	L.FontFace = Font.new(assets.interFont, Bold and Enum.FontWeight.SemiBold or Enum.FontWeight.Medium, Enum.FontStyle.Normal)
	L.Parent = Parent
	return L
end

local function Panel(Parent, Size, Pos)
	local P = Instance.new("Frame")
	P.BackgroundColor3 = Color3.fromRGB(18, 18, 20)
	P.BackgroundTransparency = 0.15
	P.BorderSizePixel = 0
	P.Size = Size
	P.Position = Pos or UDim2.fromOffset(0, 0)
	P.ClipsDescendants = true
	P.Parent = Parent
	Corner(P, 10)
	Stroke(P, 0.93)
	return P
end

local function StatBox(Parent, Title, Value, X, Y, W)
	local Box = Instance.new("Frame")
	Box.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
	Box.BackgroundTransparency = 0.3
	Box.BorderSizePixel = 0
	Box.Size = UDim2.new(W, -6, 0, 42)
	Box.Position = UDim2.new(X, 3, 0, Y)
	Box.Parent = Parent
	Corner(Box, 6)

	local T = Label(Box, Title, 10, 0.2, true)
	T.Position = UDim2.fromOffset(10, 6)
	T.Size = UDim2.new(1, -16, 0, 14)

	local V = Label(Box, Value, 11, 0.4, false)
	V.Position = UDim2.fromOffset(10, 22)
	V.Size = UDim2.new(1, -16, 0, 14)
	return V
end

local function ActionBtn(Parent, Text, X, Y, W, Callback)
	local Btn = Instance.new("TextButton")
	Btn.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
	Btn.BackgroundTransparency = 0.3
	Btn.BorderSizePixel = 0
	Btn.AutoButtonColor = false
	Btn.Text = Text
	Btn.TextSize = 12
	Btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	Btn.TextTransparency = 0.25
	Btn.FontFace = Font.new(assets.interFont, Enum.FontWeight.Medium, Enum.FontStyle.Normal)
	Btn.Size = UDim2.new(W, -6, 0, 36)
	Btn.Position = UDim2.new(X, 3, 0, Y)
	Btn.Parent = Parent
	Corner(Btn, 6)

	Btn.MouseEnter:Connect(function()
		TweenService:Create(Btn, TweenInfo.new(0.15), { BackgroundTransparency = 0.1, TextTransparency = 0 }):Play()
	end)
	Btn.MouseLeave:Connect(function()
		TweenService:Create(Btn, TweenInfo.new(0.15), { BackgroundTransparency = 0.3, TextTransparency = 0.25 }):Play()
	end)
	if Callback then
		Btn.MouseButton1Click:Connect(Callback)
	end
	return Btn
end

--[[
	Main entry: attach dashboard into a MacLib tab content frame.
	Call from Window after creating a tab:

	local Tab = tabGroup:Tab({ Name = "Dashboard", Image = "..." })
	DashboardExt:Apply(Tab, Window, {
		DiscordInvite = "inviteCode",
		ShowMusic = true,
	})
]]
function DashboardExt:Apply(TabFunctions, WindowFunctions, Config)
	Config = Config or {}
	local DiscordInviteCode = ExtractDiscordInviteCode(Config.DiscordInvite or "")
	local ShowMusic = Config.ShowMusic ~= false

	-- Find the tab content (elements1) from the last created tab
	-- We need the actual Frame. MacLib stores it in tabs[tabSwitcher].tabContent
	-- Since TabFunctions doesn't expose it directly, we build into a custom holder
	-- that the user parents, OR we hook via the Window.

	-- Better approach: return a builder that works with a parent Frame
	return DashboardExt:Create(WindowFunctions, Config)
end

function DashboardExt:Create(WindowFunctions, Config)
	Config = Config or {}
	local DiscordInviteCode = ExtractDiscordInviteCode(Config.DiscordInvite or "")
	local ShowMusic = Config.ShowMusic ~= false
	local Notify = function(Title, Desc, Dur)
		if WindowFunctions and WindowFunctions.Notify then
			WindowFunctions:Notify({ Title = Title, Description = Desc, Lifetime = Dur or 4 })
		end
	end

	local Connections = {}
	local Dashboard = {
		Connections = Connections,
		Destroy = function() end,
	}

	-- Environment
	local ExecutorName = "Unknown"
	local PlaceName = "Unknown"
	local Region = "..."
	pcall(function()
		if identifyexecutor then ExecutorName = tostring(select(1, identifyexecutor())) end
	end)
	pcall(function()
		PlaceName = MarketplaceService:GetProductInfo(game.PlaceId).Name
	end)
	task.spawn(function()
		pcall(function()
			Region = LocalizationService:GetCountryRegionForPlayerAsync(LocalPlayer)
		end)
	end)

	-- Root scrolling frame (user parents this to tab content)
	local Root = Instance.new("ScrollingFrame")
	Root.Name = "MacLibDashboard"
	Root.BackgroundTransparency = 1
	Root.Size = UDim2.fromScale(1, 1)
	Root.CanvasSize = UDim2.fromOffset(0, 0)
	Root.AutomaticCanvasSize = Enum.AutomaticSize.Y
	Root.ScrollBarThickness = 2
	Root.ScrollBarImageTransparency = 0.5
	Root.ScrollingDirection = Enum.ScrollingDirection.Y
	Root.BorderSizePixel = 0

	local RootLayout = Instance.new("UIListLayout")
	RootLayout.SortOrder = Enum.SortOrder.LayoutOrder
	RootLayout.Padding = UDim.new(0, 10)
	RootLayout.Parent = Root

	local RootPad = Instance.new("UIPadding")
	RootPad.PaddingTop = UDim.new(0, 8)
	RootPad.PaddingBottom = UDim.new(0, 12)
	RootPad.PaddingLeft = UDim.new(0, 10)
	RootPad.PaddingRight = UDim.new(0, 10)
	RootPad.Parent = Root

	--======= PROFILE =======--
	local Profile = Panel(Root, UDim2.new(1, 0, 0, 96))
	Profile.LayoutOrder = 1

	local AvatarBox = Instance.new("Frame")
	AvatarBox.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
	AvatarBox.BackgroundTransparency = 0.2
	AvatarBox.BorderSizePixel = 0
	AvatarBox.Size = UDim2.fromOffset(56, 56)
	AvatarBox.Position = UDim2.fromOffset(12, 20)
	AvatarBox.Parent = Profile
	Corner(AvatarBox, 8)
	Stroke(AvatarBox, 0.9)

	local Avatar = Instance.new("ImageLabel")
	Avatar.BackgroundTransparency = 1
	Avatar.Size = UDim2.fromScale(1, 1)
	Avatar.Parent = AvatarBox
	Corner(Avatar, 8)

	task.spawn(function()
		local Ok, Content = pcall(function()
			return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
		end)
		if Ok and Content then Avatar.Image = Content end
	end)

	local Welcome = Label(Profile, "Hello, " .. LocalPlayer.DisplayName, 17, 0.05, true)
	Welcome.Position = UDim2.fromOffset(82, 16)
	Welcome.Size = UDim2.new(1, -96, 0, 22)

	local Username = Label(Profile, GetGreeting() .. "  ·  @" .. LocalPlayer.Name, 12, 0.4, false)
	Username.Position = UDim2.fromOffset(82, 40)
	Username.Size = UDim2.new(1, -96, 0, 16)

	local Clock = Label(Profile, GetClockText(), 12, 0.35, false)
	Clock.Position = UDim2.fromOffset(82, 58)
	Clock.Size = UDim2.new(1, -96, 0, 16)

	local DateLabel = Label(Profile, GetDateText(), 11, 0.5, false)
	DateLabel.Position = UDim2.fromOffset(82, 74)
	DateLabel.Size = UDim2.new(1, -96, 0, 14)

	-- Identity privacy
	local IdentityHidden = false
	local IdentityMask = "*******"
	local function RefreshIdentity()
		local dn = IdentityHidden and IdentityMask or LocalPlayer.DisplayName
		local an = IdentityHidden and IdentityMask or LocalPlayer.Name
		Welcome.Text = "Hello, " .. dn
		Username.Text = GetGreeting() .. "  ·  @" .. an
	end

	--======= SEGMENT BAR =======--
	local SegBar = Panel(Root, UDim2.new(1, 0, 0, 44))
	SegBar.LayoutOrder = 2

	local SegLayout = Instance.new("UIListLayout")
	SegLayout.FillDirection = Enum.FillDirection.Horizontal
	SegLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	SegLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	SegLayout.Padding = UDim.new(0, 8)
	SegLayout.Parent = SegBar

	local SegPad = Instance.new("UIPadding")
	SegPad.PaddingLeft = UDim.new(0, 8)
	SegPad.PaddingRight = UDim.new(0, 8)
	SegPad.Parent = SegBar

	local Pages = {}
	local SegButtons = {}
	local ActivePage = "Details"

	local function SelectPage(Name)
		ActivePage = Name
		for N, P in pairs(Pages) do
			P.Visible = (N == Name)
		end
		for N, B in pairs(SegButtons) do
			local On = (N == Name)
			B.BackgroundTransparency = On and 0.08 or 0.55
			B.TextTransparency = On and 0.05 or 0.4
		end
	end

	local function MakeSeg(Name, Text)
		local B = Instance.new("TextButton")
		B.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
		B.BackgroundTransparency = 0.55
		B.BorderSizePixel = 0
		B.AutoButtonColor = false
		B.Text = Text
		B.TextSize = 13
		B.TextColor3 = Color3.fromRGB(255, 255, 255)
		B.TextTransparency = 0.4
		B.FontFace = Font.new(assets.interFont, Enum.FontWeight.Medium, Enum.FontStyle.Normal)
		B.Size = UDim2.new(0.48, -4, 0, 30)
		B.Parent = SegBar
		Corner(B, 8)
		Stroke(B, 0.92)
		B.MouseButton1Click:Connect(function() SelectPage(Name) end)
		SegButtons[Name] = B
		return B
	end

	MakeSeg("Details", "Details & Info")
	if ShowMusic then MakeSeg("Music", "Music Player") end

	-- Content holder
	local ContentH = Instance.new("Frame")
	ContentH.BackgroundTransparency = 1
	ContentH.Size = UDim2.new(1, 0, 0, 620)
	ContentH.LayoutOrder = 3
	ContentH.Parent = Root

	local function CreatePage()
		local P = Instance.new("Frame")
		P.BackgroundTransparency = 1
		P.Size = UDim2.fromScale(1, 1)
		P.Visible = false
		P.Parent = ContentH
		return P
	end

	--======= DETAILS PAGE =======--
	local DetailsPage = CreatePage()
	Pages.Details = DetailsPage

	local Left = Instance.new("Frame")
	Left.BackgroundTransparency = 1
	Left.Size = UDim2.new(0.52, -5, 1, 0)
	Left.Parent = DetailsPage
	local LeftLay = Instance.new("UIListLayout")
	LeftLay.SortOrder = Enum.SortOrder.LayoutOrder
	LeftLay.Padding = UDim.new(0, 10)
	LeftLay.Parent = Left

	local Right = Instance.new("Frame")
	Right.BackgroundTransparency = 1
	Right.Position = UDim2.new(0.52, 5, 0, 0)
	Right.Size = UDim2.new(0.48, -5, 1, 0)
	Right.Parent = DetailsPage
	local RightLay = Instance.new("UIListLayout")
	RightLay.SortOrder = Enum.SortOrder.LayoutOrder
	RightLay.Padding = UDim.new(0, 10)
	RightLay.Parent = Right

	-- Server Card
	local ServerCard = Panel(Left, UDim2.new(1, 0, 0, 280))
	ServerCard.LayoutOrder = 1

	Label(ServerCard, "Server", 15, 0.05, true).Position = UDim2.fromOffset(14, 12)
	Label(ServerCard, PlaceName, 10, 0.45, false).Position = UDim2.fromOffset(14, 32)
	Label(ServerCard, PlaceName, 10, 0.45, false).Size = UDim2.new(1, -28, 0, 14)

	local StatPlayers = StatBox(ServerCard, "Players", "0 playing", 0, 54, 0.5)
	local StatCap = StatBox(ServerCard, "Max Players", tostring(Players.MaxPlayers), 0.5, 54, 0.5)
	local StatPing = StatBox(ServerCard, "Latency", "...", 0, 100, 0.25)
	local StatFPS = StatBox(ServerCard, "FPS", "...", 0.25, 100, 0.25)
	local StatRegion = StatBox(ServerCard, "Region", "...", 0.5, 100, 0.25)
	local StatRuntime = StatBox(ServerCard, "In Server", "0s", 0.75, 100, 0.25)

	-- Job ID copy
	local JobBtn = Instance.new("TextButton")
	JobBtn.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
	JobBtn.BackgroundTransparency = 0.3
	JobBtn.BorderSizePixel = 0
	JobBtn.AutoButtonColor = false
	JobBtn.Text = ""
	JobBtn.Size = UDim2.new(1, -6, 0, 40)
	JobBtn.Position = UDim2.new(0, 3, 0, 148)
	JobBtn.Parent = ServerCard
	Corner(JobBtn, 6)

	local JobTitle = Label(JobBtn, "Job ID (tap to copy)", 10, 0.2, true)
	JobTitle.Position = UDim2.fromOffset(10, 5)
	JobTitle.Size = UDim2.new(1, -20, 0, 14)

	local CurJob = GetCurrentJobId()
	local JobVal = Label(JobBtn, CurJob ~= "" and CurJob or "N/A", 10, 0.4, false)
	JobVal.Position = UDim2.fromOffset(10, 20)
	JobVal.Size = UDim2.new(1, -20, 0, 14)

	JobBtn.MouseButton1Click:Connect(function()
		if CurJob == "" then
			Notify("Job ID", "No Job ID (Studio / local server)")
			return
		end
		if CopyToClipboard(CurJob) then
			Notify("Copied Job ID", CurJob, 5)
		else
			Notify("Job ID", "Clipboard not available")
		end
	end)

	local HopBusy = false
	local function HopServer(Smallest)
		if HopBusy then return end
		HopBusy = true
		task.spawn(function()
			local Servers = FetchPublicServers(Smallest and 3 or 2)
			if #Servers == 0 then
				Notify("Server Hop", "No other public servers found")
				HopBusy = false
				return
			end
			if Smallest then
				table.sort(Servers, function(a, b)
					return (tonumber(a.playing) or 0) < (tonumber(b.playing) or 0)
				end)
			else
				for i = #Servers, 2, -1 do
					local j = math.random(i)
					Servers[i], Servers[j] = Servers[j], Servers[i]
				end
			end
			local LastErr = "unknown"
			for i = 1, math.min(#Servers, 4) do
				local Ok, Err = TeleportToJobId(Servers[i].id)
				if Ok then
					Notify("Teleporting", Smallest and ("Small server (%d players)"):format(tonumber(Servers[i].playing) or 0) or "Joining server...", 5)
					task.delay(8, function() HopBusy = false end)
					return
				end
				LastErr = Err
			end
			Notify("Server Hop", "Failed: " .. LastErr, 5)
			HopBusy = false
		end)
	end

	ActionBtn(ServerCard, "Server Hop", 0, 196, 0.5, function() HopServer(false) end)
	ActionBtn(ServerCard, "Small Server", 0.5, 196, 0.5, function() HopServer(true) end)

	-- Join by Job ID
	local JoinBox = Instance.new("TextBox")
	JoinBox.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
	JoinBox.BackgroundTransparency = 0.3
	JoinBox.BorderSizePixel = 0
	JoinBox.Size = UDim2.new(0.55, -6, 0, 36)
	JoinBox.Position = UDim2.new(0, 3, 0, 238)
	JoinBox.Text = ""
	JoinBox.PlaceholderText = "Paste Job ID / link"
	JoinBox.TextSize = 11
	JoinBox.TextColor3 = Color3.fromRGB(255, 255, 255)
	JoinBox.TextTransparency = 0.2
	JoinBox.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
	JoinBox.TextXAlignment = Enum.TextXAlignment.Left
	JoinBox.ClearTextOnFocus = false
	JoinBox.FontFace = Font.new(assets.interFont, Enum.FontWeight.Medium, Enum.FontStyle.Normal)
	JoinBox.Parent = ServerCard
	Corner(JoinBox, 6)
	local JoinPad = Instance.new("UIPadding")
	JoinPad.PaddingLeft = UDim.new(0, 10)
	JoinPad.Parent = JoinBox

	ActionBtn(ServerCard, "Join", 0.55, 238, 0.45, function()
		local Id = ExtractJobId(JoinBox.Text)
		if not Id then
			Notify("Join Server", "Paste a valid Job ID first")
			return
		end
		local Ok, Err = TeleportToJobId(Id)
		if Ok then
			Notify("Teleporting", "Joining " .. Id, 5)
		else
			Notify("Join Failed", Err, 5)
		end
	end)

	-- Discord Card
	local DiscCard = Instance.new("TextButton")
	DiscCard.BackgroundColor3 = Color3.fromRGB(88, 101, 242)
	DiscCard.BackgroundTransparency = 0.15
	DiscCard.BorderSizePixel = 0
	DiscCard.AutoButtonColor = false
	DiscCard.Text = ""
	DiscCard.Size = UDim2.new(1, 0, 0, 90)
	DiscCard.LayoutOrder = 2
	DiscCard.Parent = Left
	Corner(DiscCard, 10)
	Stroke(DiscCard, 0.9)

	local DiscTitle = Label(DiscCard, "Discord", 16, 0, true)
	DiscTitle.Position = UDim2.fromOffset(16, 14)
	DiscTitle.Size = UDim2.new(1, -32, 0, 20)

	local DiscSub = Label(DiscCard, DiscordInviteCode ~= "" and "Tap to copy invite" or "No invite configured", 11, 0.35, false)
	DiscSub.Position = UDim2.fromOffset(16, 36)
	DiscSub.Size = UDim2.new(1, -32, 0, 16)

	local DiscOnline = Label(DiscCard, "Online: ...", 11, 0.4, false)
	DiscOnline.Position = UDim2.fromOffset(16, 58)
	DiscOnline.Size = UDim2.new(0.5, -16, 0, 16)

	local DiscTotal = Label(DiscCard, "Members: ...", 11, 0.4, false)
	DiscTotal.Position = UDim2.fromOffset(16, 58)
	DiscTotal.Size = UDim2.new(1, -32, 0, 16)
	DiscTotal.TextXAlignment = Enum.TextXAlignment.Right

	DiscCard.MouseButton1Click:Connect(function()
		if DiscordInviteCode == "" then
			Notify("Discord", "No invite configured")
			return
		end
		local Link = "https://discord.gg/" .. DiscordInviteCode
		if CopyToClipboard(Link) then
			Notify("Copied", Link, 4)
		end
	end)

	if DiscordInviteCode ~= "" then
		task.spawn(function()
			local Ok, Body = pcall(function()
				return game:HttpGet(("https://discord.com/api/v10/invites/%s?with_counts=true"):format(DiscordInviteCode))
			end)
			if not Ok then return end
			local Ok2, Data = pcall(HttpService.JSONDecode, HttpService, Body)
			if Ok2 and typeof(Data) == "table" then
				if Data.approximate_presence_count then
					DiscOnline.Text = "Online: " .. tostring(Data.approximate_presence_count)
				end
				if Data.approximate_member_count then
					DiscTotal.Text = "Members: " .. tostring(Data.approximate_member_count)
				end
				if Data.guild and Data.guild.name then
					DiscTitle.Text = tostring(Data.guild.name)
				end
			end
		end)
	end

	-- Executor Card
	local ExecCard = Panel(Right, UDim2.new(1, 0, 0, 80))
	ExecCard.LayoutOrder = 1
	Label(ExecCard, ExecutorName, 15, 0.05, true).Position = UDim2.fromOffset(14, 16)
	Label(ExecCard, "Your current executor", 11, 0.4, false).Position = UDim2.fromOffset(14, 42)
	Label(ExecCard, "Your current executor", 11, 0.4, false).Size = UDim2.new(1, -28, 0, 16)

	-- Game Info
	local GameCard = Panel(Right, UDim2.new(1, 0, 0, 200))
	GameCard.LayoutOrder = 2
	Label(GameCard, "Game Info", 15, 0.05, true).Position = UDim2.fromOffset(14, 12)

	local GSession = StatBox(GameCard, "Session", "00:00:00", 0, 40, 0.5)
	local GUptime = StatBox(GameCard, "Server Uptime", "00:00:00", 0.5, 40, 0.5)
	local GMemory = StatBox(GameCard, "Memory", "...", 0, 88, 0.5)
	local GPing = StatBox(GameCard, "Ping", "...", 0.5, 88, 0.5)

	ActionBtn(GameCard, "Copy Place ID", 0, 140, 0.5, function()
		if CopyToClipboard(tostring(game.PlaceId)) then
			Notify("Copied", "Place ID: " .. tostring(game.PlaceId))
		end
	end)
	ActionBtn(GameCard, "Copy Game ID", 0.5, 140, 0.5, function()
		if CopyToClipboard(tostring(game.GameId)) then
			Notify("Copied", "Game ID: " .. tostring(game.GameId))
		end
	end)

	-- Privacy + Tools
	local ToolsCard = Panel(Right, UDim2.new(1, 0, 0, 160))
	ToolsCard.LayoutOrder = 3
	Label(ToolsCard, "Tools", 15, 0.05, true).Position = UDim2.fromOffset(14, 12)

	local PrivacyBtn = ActionBtn(ToolsCard, "Hide Identity", 0, 40, 1, nil)
	local PrivacyOn = false
	PrivacyBtn.MouseButton1Click:Connect(function()
		PrivacyOn = not PrivacyOn
		IdentityHidden = PrivacyOn
		RefreshIdentity()
		PrivacyBtn.Text = PrivacyOn and "Identity Hidden" or "Hide Identity"
		PrivacyBtn.BackgroundColor3 = PrivacyOn and Color3.fromRGB(80, 140, 255) or Color3.fromRGB(28, 28, 32)
		Notify("Privacy", PrivacyOn and "Username hidden locally" or "Username visible again")
	end)

	local AntiAfkOn = false
	local AntiAfkConn = nil
	ActionBtn(ToolsCard, "Anti-AFK", 0, 84, 0.5, function()
		AntiAfkOn = not AntiAfkOn
		if AntiAfkConn then AntiAfkConn:Disconnect() AntiAfkConn = nil end
		if AntiAfkOn then
			AntiAfkConn = LocalPlayer.Idled:Connect(function()
				pcall(function()
					VirtualUser:CaptureController()
					VirtualUser:ClickButton2(Vector2.new())
				end)
			end)
			table.insert(Connections, AntiAfkConn)
		end
		Notify("Anti-AFK", AntiAfkOn and "Enabled" or "Disabled")
	end)

	ActionBtn(ToolsCard, "Rejoin", 0.5, 84, 0.5, function()
		local Ok, Err
		if #Players:GetPlayers() <= 1 or GetCurrentJobId() == "" then
			Ok, Err = pcall(function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end)
		else
			Ok, Err = TeleportToJobId(GetCurrentJobId())
		end
		if Ok then Notify("Rejoin", "Rejoining...", 5)
		else Notify("Rejoin Failed", tostring(Err), 5) end
	end)

	ActionBtn(ToolsCard, "Copy Join Script", 0, 124, 1, function()
		local Id = GetCurrentJobId()
		if Id == "" then Notify("Join Script", "No Job ID available") return end
		local Script = string.format(
			'game:GetService("TeleportService"):TeleportToPlaceInstance(%d, "%s", game.Players.LocalPlayer)',
			game.PlaceId, Id
		)
		if CopyToClipboard(Script) then
			Notify("Copied", "Join script copied to clipboard", 4)
		end
	end)

	--======= MUSIC PAGE (simplified) =======--
	if ShowMusic then
		local MusicPage = CreatePage()
		Pages.Music = MusicPage

		local MCard = Panel(MusicPage, UDim2.new(1, 0, 0, 220))
		Label(MCard, "Music Player", 16, 0.05, true).Position = UDim2.fromOffset(14, 12)
		Label(MCard, "Add rbxassetid:// or drop .mp3 into NoMercys/music", 11, 0.45, false).Position = UDim2.fromOffset(14, 36)
		Label(MCard, "Add rbxassetid:// or drop .mp3 into NoMercys/music", 11, 0.45, false).Size = UDim2.new(1, -28, 0, 16)

		local Sound = Instance.new("Sound")
		Sound.Name = "MacLib_DashMusic"
		Sound.Volume = 0.5
		Sound.Parent = SoundService

		local NowPlaying = Label(MCard, "Nothing playing", 13, 0.2, true)
		NowPlaying.Position = UDim2.fromOffset(14, 64)
		NowPlaying.Size = UDim2.new(1, -28, 0, 18)

		local AssetBox = Instance.new("TextBox")
		AssetBox.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
		AssetBox.BackgroundTransparency = 0.3
		AssetBox.BorderSizePixel = 0
		AssetBox.Size = UDim2.new(1, -28, 0, 32)
		AssetBox.Position = UDim2.fromOffset(14, 92)
		AssetBox.Text = ""
		AssetBox.PlaceholderText = "rbxassetid://123456  or  123456"
		AssetBox.TextSize = 12
		AssetBox.TextColor3 = Color3.fromRGB(255, 255, 255)
		AssetBox.PlaceholderColor3 = Color3.fromRGB(140, 140, 140)
		AssetBox.TextXAlignment = Enum.TextXAlignment.Left
		AssetBox.ClearTextOnFocus = false
		AssetBox.FontFace = Font.new(assets.interFont, Enum.FontWeight.Medium, Enum.FontStyle.Normal)
		AssetBox.Parent = MCard
		Corner(AssetBox, 6)
		local APad = Instance.new("UIPadding")
		APad.PaddingLeft = UDim.new(0, 10)
		APad.Parent = AssetBox

		local function PlayAsset(Id)
			Id = tostring(Id):gsub("rbxassetid://", ""):gsub("%s", "")
			if Id == "" or not tonumber(Id) then
				Notify("Music", "Invalid asset id")
				return
			end
			Sound:Stop()
			Sound.SoundId = "rbxassetid://" .. Id
			Sound:Play()
			NowPlaying.Text = "Playing: " .. Id
			Notify("Music", "Playing " .. Id)
		end

		ActionBtn(MCard, "Play", 0, 136, 0.33, function()
			PlayAsset(AssetBox.Text)
		end)
		ActionBtn(MCard, "Pause", 0.33, 136, 0.33, function()
			if Sound.IsPlaying then
				Sound:Pause()
				NowPlaying.Text = "Paused"
			else
				Sound:Resume()
				NowPlaying.Text = "Playing"
			end
		end)
		ActionBtn(MCard, "Stop", 0.66, 136, 0.34, function()
			Sound:Stop()
			NowPlaying.Text = "Stopped"
		end)

		-- Volume
		local VolLabel = Label(MCard, "Volume: 50%", 11, 0.35, false)
		VolLabel.Position = UDim2.fromOffset(14, 180)
		VolLabel.Size = UDim2.new(1, -28, 0, 16)

		local VolBar = Instance.new("TextButton")
		VolBar.BackgroundColor3 = Color3.fromRGB(40, 40, 44)
		VolBar.BorderSizePixel = 0
		VolBar.AutoButtonColor = false
		VolBar.Text = ""
		VolBar.Size = UDim2.new(1, -28, 0, 10)
		VolBar.Position = UDim2.fromOffset(14, 200)
		VolBar.Parent = MCard
		Corner(VolBar, 4)

		local VolFill = Instance.new("Frame")
		VolFill.BackgroundColor3 = Color3.fromRGB(100, 160, 255)
		VolFill.BorderSizePixel = 0
		VolFill.Size = UDim2.fromScale(0.5, 1)
		VolFill.Parent = VolBar
		Corner(VolFill, 4)

		local VolDragging = false
		VolBar.InputBegan:Connect(function(inp)
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
				VolDragging = true
			end
		end)
		table.insert(Connections, UserInputService.InputEnded:Connect(function(inp)
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
				VolDragging = false
			end
		end))
		table.insert(Connections, UserInputService.InputChanged:Connect(function(inp)
			if VolDragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
				local Rel = math.clamp((inp.Position.X - VolBar.AbsolutePosition.X) / math.max(VolBar.AbsoluteSize.X, 1), 0, 1)
				VolFill.Size = UDim2.fromScale(Rel, 1)
				Sound.Volume = Rel
				VolLabel.Text = ("Volume: %d%%"):format(math.floor(Rel * 100))
			end
		end))

		Dashboard.Music = {
			Play = PlayAsset,
			Stop = function() Sound:Stop() end,
			Sound = Sound,
		}
	end

	SelectPage("Details")

	-- Live updates
	local StartedAt = os.clock()
	local FrameTimes = {}
	local Acc = 0

	local RenderConn = RunService.RenderStepped:Connect(function(dt)
		if not Root.Parent then return end
		local Now = os.clock()
		for i = #FrameTimes, 1, -1 do
			if FrameTimes[i] < Now - 1 then table.remove(FrameTimes, i) end
		end
		table.insert(FrameTimes, Now)

		Acc += dt
		if Acc < 0.5 then return end
		Acc = 0

		Clock.Text = GetClockText()
		DateLabel.Text = GetDateText()
		if not IdentityHidden then
			Username.Text = GetGreeting() .. "  ·  @" .. LocalPlayer.Name
		end

		StatPlayers.Text = tostring(#Players:GetPlayers()) .. " playing"
		StatCap.Text = tostring(Players.MaxPlayers)
		StatFPS.Text = tostring(#FrameTimes) .. " fps"
		StatRegion.Text = tostring(Region)

		local Elapsed = Now - StartedAt
		if Elapsed < 60 then StatRuntime.Text = math.floor(Elapsed) .. "s"
		elseif Elapsed < 3600 then StatRuntime.Text = math.floor(Elapsed / 60) .. "m"
		else StatRuntime.Text = math.floor(Elapsed / 3600) .. "h" end

		local PingMs = 0
		pcall(function() PingMs = LocalPlayer:GetNetworkPing() * 1000 end)
		StatPing.Text = math.floor(PingMs + 0.5) .. "ms"
		GPing.Text = math.floor(PingMs + 0.5) .. "ms"
		GPing.TextColor3 = StatusColor(PingMs, 100, 200)

		GSession.Text = FormatDuration(Elapsed)
		GUptime.Text = FormatDuration(workspace.DistributedGameTime)

		local Mem = 0
		pcall(function() Mem = StatsService:GetTotalMemoryUsageMb() end)
		GMemory.Text = math.floor(Mem + 0.5) .. " MB"
		GMemory.TextColor3 = StatusColor(Mem, 1500, 2500)
	end)
	table.insert(Connections, RenderConn)

	function Dashboard:Destroy()
		for _, C in Connections do
			pcall(function() C:Disconnect() end)
		end
		if Root and Root.Parent then Root:Destroy() end
	end

	function Dashboard:GetRoot()
		return Root
	end

	Dashboard.Root = Root
	Dashboard.HopServer = HopServer
	Dashboard.HideIdentity = function(H)
		IdentityHidden = H
		RefreshIdentity()
	end

	return Dashboard
end

--[[
	Helper: inject dashboard into an existing MacLib Tab.
	Usage:

	local Window = MacLib:Window({...})
	local TabGroup = Window:TabGroup()
	local DashTab = TabGroup:Tab({ Name = "Dashboard" })

	local Dash = require(...MacLib_Dashboard)
	local Dashboard = Dash:Create(Window, {
		DiscordInvite = "yourcode",
		ShowMusic = true,
	})
	-- Parent Root into the tab content manually, or use the helper below.
]]

function DashboardExt:InjectIntoTab(TabFunctions, WindowFunctions, Config)
	local Dashboard = DashboardExt:Create(WindowFunctions, Config)
	-- TabFunctions doesn't expose the content frame directly in public API.
	-- User should parent Dashboard.Root to the active tab content,
	-- or we return Root and let them place it.
	return Dashboard
end

if getgenv then
	getgenv().MacLibDashboard = DashboardExt
end

return DashboardExt
