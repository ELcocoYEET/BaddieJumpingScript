local CoreGui = game:GetService("CoreGui")
for _,n in ipairs({"BaddieJumpingScript","DIAG"}) do local e=CoreGui:FindFirstChild(n); if e then e:Destroy() end end

local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local VirtualUser = game:GetService("VirtualUser")
local lp = Players.LocalPlayer
local conns = {}

local Remotes = RS.Remotes
local Events = RS.Events
local PetsR = RS.Remotes.Pets
-- Guard game-specific paths: if one moves after an update, the feature that needs it
-- degrades gracefully instead of taking down the whole script (or hanging on WaitForChild).
local function safeRequire(inst)
    if not inst then return nil end
    local ok,mod = pcall(require, inst)
    return ok and mod or nil
end
local RebirthConfig = safeRequire(RS:FindFirstChild("Configs") and RS.Configs:FindFirstChild("Rebirth"))
local JumpBar = safeRequire(RS:FindFirstChild("Modules") and RS.Modules:FindFirstChild("UI") and RS.Modules.UI:FindFirstChild("JumpBar"))
local StateManager = safeRequire(RS:FindFirstChild("Client") and RS.Client:FindFirstChild("StateManager"))
local Varieables = RS:FindFirstChild("Modules") and RS.Modules:FindFirstChild("Varieables")
local EnergysCfg = safeRequire(Varieables and Varieables:FindFirstChild("Energys")) -- baddies
local WingsCfg = safeRequire(Varieables and Varieables:FindFirstChild("Wings"))
local sf
pcall(function()
    local ug = lp.PlayerGui:WaitForChild("UpgradesGUI", 10)
    if ug then sf = ug.Upgrades.Background.ScrollingFrame end
end)

local UPGRADES = {
    {key="upJump",label="Jump Power",frame="JumpPowerUpgrade",col=Color3.fromRGB(255,200,50)},
    {key="upMoney",label="Money",frame="MoneyUpgrade",col=Color3.fromRGB(80,220,120)},
    {key="upChewPow",label="Chew Power",frame="ChewingPowerUpgrade",col=Color3.fromRGB(255,100,100)},
    {key="upChewSpd",label="Chew Speed",frame="ChewingSpeedUpgrade",col=Color3.fromRGB(100,180,255)},
    {key="upPassive",label="Passive Chew",frame="PassiveChewingUpgrade",col=Color3.fromRGB(200,100,255)},
    {key="upRebirth",label="Rebirth Mult",frame="RebirthUpgrade",col=Color3.fromRGB(255,160,40)},
    {key="upDiscount",label="Discount",frame="DiscountUpgrade",col=Color3.fromRGB(60,220,200)},
    {key="upDiamond",label="Diamond Mult",frame="DiamondMultUpgrade",col=Color3.fromRGB(180,100,255)},
}
local COLS={main=Color3.fromRGB(255,180,50),upgrades=Color3.fromRGB(140,100,255),tp=Color3.fromRGB(255,120,200),misc=Color3.fromRGB(80,180,255)}
local toggles={autoClick=false,turboJump=false,autoRebirth=false,autoAscend=false,autoEquipBest=false,autoMerge=false,autoBaddies=false,autoWings=false}
for _,u in UPGRADES do toggles[u.key]=false end
local customSpots={{name="Spot 1",pos=nil},{name="Spot 2",pos=nil},{name="Spot 3",pos=nil}}
local clickDelay=0.05

-- Persist custom TP spots across sessions (executor file API)
local SPOTS_FILE="BaddieJumping_spots.json"
local function saveSpots()
    pcall(function()
        local t={}
        for i,s in ipairs(customSpots) do t[i]=s.pos and {s.pos.X,s.pos.Y,s.pos.Z} or false end
        writefile(SPOTS_FILE, HttpService:JSONEncode(t))
    end)
end
local function loadSpots()
    pcall(function()
        if isfile and isfile(SPOTS_FILE) then
            local t=HttpService:JSONDecode(readfile(SPOTS_FILE))
            for i,v in ipairs(t) do if v and customSpots[i] then customSpots[i].pos=Vector3.new(v[1],v[2],v[3]) end end
        end
    end)
end
loadSpots()

local SUF={{1e33,"Dc"},{1e30,"No"},{1e27,"Oc"},{1e24,"Sp"},{1e21,"Sx"},{1e18,"Qi"},{1e15,"Qa"},{1e12,"T"},{1e9,"B"},{1e6,"M"},{1e3,"K"}}
local function fmtNum(n) n=tonumber(n) or 0; for _,s in ipairs(SUF) do if n>=s[1] then return string.format("%.2f%s",n/s[1],s[2]) end end; return tostring(math.floor(n)) end
local function getHRP() local c=lp.Character; return c and c:FindFirstChild("HumanoidRootPart") end
local function isOnGround() local h=getHRP(); return h and math.abs(h.AssemblyLinearVelocity.Y)<=5 end
local function statVal(name) local ls=lp:FindFirstChild("leaderstats"); local v=ls and ls:FindFirstChild(name); return v and v.Value end
local function getPower() return statVal("Power") or 0 end
local function getMoney() return lp:GetAttribute("Money") or 0 end
local function getWins() return lp:GetAttribute("Wins") or 0 end
local function getRebirth() return statVal("Rebirth") or 0 end
local function getAscend() return lp:GetAttribute("Ascend") or statVal("Ascend") or 0 end
local function getRebirthCost() local d=RebirthConfig.GetData(); return math.floor(d.BaseCost*d.GrowthFactor^getRebirth()) end

local function tpTo(pos) local hrp=getHRP(); if hrp and pos then hrp.CFrame=CFrame.new(pos+Vector3.new(0,4,0)) end end
local function getWorldPos(name)
    local wf=workspace:FindFirstChild("Worlds"); if not wf then return nil end
    local w=wf:FindFirstChild(name); if not w then return nil end
    local portal=w:FindFirstChild("Portal")
    if portal then
        local tp=portal:FindFirstChild("Teleport") or portal:FindFirstChild("UIPartTp") or portal:FindFirstChild("UIPart")
        if tp and tp:IsA("BasePart") then return tp.Position end
        if portal:IsA("Model") and portal.PrimaryPart then return portal.PrimaryPart.Position end
    end
    for _,d in ipairs(w:GetDescendants()) do if d:IsA("BasePart") then return d.Position end end
    return nil
end
local function stopJump()
    local hrp=getHRP(); if not hrp then return end
    pcall(function() Events.Stop:FireServer() end)
    hrp.AssemblyLinearVelocity=Vector3.new(0,-1,0); task.wait(0.4)
    hrp=getHRP(); if hrp then hrp.CFrame=CFrame.new(hrp.CFrame.X,15,hrp.CFrame.Z) end
end

-- AUTO MERGE: merge 3 matching duplicate pets (skip Locked + Equipped). 3 base->Big, 3 Big->Huge.
local function petSig(p) return tostring(p.Model).."|"..tostring(p.Rarity).."|"..tostring(p.Golden).."|"..tostring(p.Rainbow).."|"..tostring(p.Big).."|"..tostring(p.Huge) end
local function autoMergeOnce()
    local ok,data = pcall(function() return StateManager.GetData() end)
    if not ok or not data or not data.Pets then return false end
    local groups={}
    for uuid,p in pairs(data.Pets) do
        if type(p)=="table" and not p.Locked and not p.Equipped and not p.Huge then
            local id=p.UUID or uuid
            local sig=petSig(p)
            groups[sig]=groups[sig] or {}
            table.insert(groups[sig], id)
        end
    end
    for _,ids in pairs(groups) do
        if #ids>=3 then
            local list={ids[1],ids[2],ids[3]}
            pcall(function() PetsR.UpgradePetEvolve:FireServer(list[1], list) end)
            return true
        end
    end
    return false
end

-- AUTO BADDIES / WINGS: buy the best affordable Money item you don't own yet, then equip the
-- strongest one you own. Baddies (internally "Energy") reset on Ascend, so this re-buys + re-equips.
local function autoGear(cfg, ownedField, buyRemote, equipRemote, equippedAttr)
    if not cfg then return end
    local ok,data = pcall(function() return StateManager.GetData() end)
    if not ok or not data then return end
    local owned = data[ownedField]; if type(owned)~="table" then return end
    local have={}
    for _,name in ipairs(owned) do have[name]=true end
    -- find the strongest affordable Money item overall (the one we actually want equipped);
    -- only buy it if we don't already own it (avoids wasting money on weaker ones)
    local money=getMoney()
    local targetName, targetPow = nil, -1
    for name,info in pairs(cfg) do
        if info.Currency=="Money" and money>=(info.Cost or math.huge) and (info.Power or 0)>targetPow then
            targetPow=info.Power or 0; targetName=name
        end
    end
    if targetName and not have[targetName] then pcall(function() buyRemote:FireServer(targetName) end); have[targetName]=true end
    -- equip the strongest owned item by Power
    local bestName, bestPow = nil, -1
    for name in pairs(have) do
        local pow=(cfg[name] and cfg[name].Power) or 0
        if pow>bestPow then bestPow=pow; bestName=name end
    end
    if bestName and lp:GetAttribute(equippedAttr)~=bestName then
        pcall(function() equipRemote:FireServer(bestName) end)
    end
end

local function Corner(p,r) local c=Instance.new("UICorner",p); c.CornerRadius=UDim.new(0,r or 8); return c end
local function Stroke(p,col,th) local s=Instance.new("UIStroke",p); s.Color=col; s.Thickness=th or 1; return s end
local function F(par,sz,pos,bg,a) local f=Instance.new("Frame",par); f.Size=sz; f.Position=pos or UDim2.new(0,0,0,0); f.BackgroundColor3=bg or Color3.fromRGB(14,14,24); f.BackgroundTransparency=a or 0; f.BorderSizePixel=0; return f end
local function L(par,txt,sz,pos,col,ts,font,xa) local l=Instance.new("TextLabel",par); l.Text=txt; l.Size=sz; l.Position=pos or UDim2.new(0,0,0,0); l.BackgroundTransparency=1; l.TextColor3=col or Color3.new(1,1,1); l.TextSize=ts or 12; l.Font=font or Enum.Font.GothamBold; l.TextXAlignment=xa or Enum.TextXAlignment.Left; l.BorderSizePixel=0; return l end
local function B(par,txt,sz,pos,bg,tc) local b=Instance.new("TextButton",par); b.Text=txt; b.Size=sz; b.Position=pos or UDim2.new(0,0,0,0); b.BackgroundColor3=bg or Color3.fromRGB(30,30,50); b.TextColor3=tc or Color3.new(1,1,1); b.TextSize=12; b.Font=Enum.Font.GothamBold; b.BorderSizePixel=0; return b end

local W,H=360,560
local sg=Instance.new("ScreenGui"); sg.Name="BaddieJumpingScript"; sg.ResetOnSpawn=false; sg.ZIndexBehavior=Enum.ZIndexBehavior.Sibling; sg.DisplayOrder=999; sg.Parent=CoreGui
local main=F(sg,UDim2.new(0,W,0,H),UDim2.new(0,20,0.5,-H/2),Color3.fromRGB(10,10,16)); main.ClipsDescendants=true; Corner(main,12)
local bgG=Instance.new("UIGradient",main); bgG.Color=ColorSequence.new{ColorSequenceKeypoint.new(0,Color3.fromRGB(15,15,26)),ColorSequenceKeypoint.new(1,Color3.fromRGB(8,8,14))}; bgG.Rotation=135
local rgbS=Stroke(main,Color3.fromRGB(80,120,255),2.5)

local tb=F(main,UDim2.new(1,0,0,48),nil,Color3.fromRGB(14,14,24)); Corner(tb,12)
F(tb,UDim2.new(1,0,0.5,0),UDim2.new(0,0,0.5,0),Color3.fromRGB(14,14,24))
local aL=F(tb,UDim2.new(1,0,0,2),UDim2.new(0,0,1,-2),Color3.new(1,1,1))
local aG=Instance.new("UIGradient",aL); aG.Color=ColorSequence.new{ColorSequenceKeypoint.new(0,Color3.fromRGB(80,120,255)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(200,80,255)),ColorSequenceKeypoint.new(1,Color3.fromRGB(80,220,255))}
local dot=F(tb,UDim2.new(0,9,0,9),UDim2.new(0,13,0.5,-4),Color3.fromRGB(80,200,255)); Corner(dot,5)
local tLbl=L(tb,"Baddie Jumping Script",UDim2.new(1,-100,0,28),UDim2.new(0,30,0,4),nil,17)
local tG=Instance.new("UIGradient",tLbl); tG.Color=ColorSequence.new{ColorSequenceKeypoint.new(0,Color3.fromRGB(200,220,255)),ColorSequenceKeypoint.new(1,Color3.fromRGB(100,150,255))}
L(tb,"made by Claude with Love",UDim2.new(1,-100,0,14),UDim2.new(0,30,0,30),Color3.fromRGB(70,90,160),10,Enum.Font.Gotham)
local minB=B(tb,"-",UDim2.new(0,28,0,28),UDim2.new(1,-62,0.5,-14),Color3.fromRGB(28,28,46),Color3.fromRGB(160,160,255)); Corner(minB,6)
local clsB=B(tb,"X",UDim2.new(0,28,0,28),UDim2.new(1,-30,0.5,-14),Color3.fromRGB(150,28,28),Color3.new(1,1,1)); Corner(clsB,6)
clsB.MouseButton1Click:Connect(function()
    for _,c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    sg:Destroy()
end)
local minimized=false
minB.MouseButton1Click:Connect(function()
    minimized=not minimized; minB.Text=minimized and "+" or "-"
    TweenService:Create(main,TweenInfo.new(0.22,Enum.EasingStyle.Quad),{Size=UDim2.new(0,W,0,minimized and 48 or H)}):Play()
end)
local dg,dS,dP=false
tb.InputBegan:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then dg=true;dS=i.Position;dP=main.Position end end)
table.insert(conns, UIS.InputEnded:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then dg=false end end))
table.insert(conns, UIS.InputChanged:Connect(function(i) if dg and i.UserInputType==Enum.UserInputType.MouseMovement then local d=i.Position-dS; main.Position=UDim2.new(dP.X.Scale,dP.X.Offset+d.X,dP.Y.Scale,dP.Y.Offset+d.Y) end end))

-- Anti-AFK: defeat the 20-minute idle kick
table.insert(conns, lp.Idled:Connect(function()
    pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton2(Vector2.new()) end)
end))
-- Toggle GUI visibility with RightShift
table.insert(conns, UIS.InputBegan:Connect(function(i,gp)
    if gp then return end
    if i.KeyCode==Enum.KeyCode.RightShift then main.Visible=not main.Visible end
end))

local body=F(main,UDim2.new(1,0,1,-48),UDim2.new(0,0,0,48),Color3.new(0,0,0),1)
local sB=F(body,UDim2.new(1,-16,0,58),UDim2.new(0,8,0,8),Color3.fromRGB(14,14,24)); Corner(sB,8); Stroke(sB,Color3.fromRGB(28,28,50))
local function chip(lbl,i,col)
    local c=F(sB,UDim2.new(0.2,-6,1,-10),UDim2.new(0.2*i,3,0,5),Color3.fromRGB(17,17,30)); Corner(c,6); Stroke(c,col)
    L(c,lbl,UDim2.new(1,0,0.42,0),UDim2.new(0,0,0,4),Color3.fromRGB(90,90,130),9,Enum.Font.GothamBold,Enum.TextXAlignment.Center)
    return L(c,"...",UDim2.new(1,0,0.5,0),UDim2.new(0,0,0.46,0),col,12,Enum.Font.GothamBold,Enum.TextXAlignment.Center)
end
local sPwr=chip("POWER",0,Color3.fromRGB(255,180,50))
local sMon=chip("MONEY",1,Color3.fromRGB(80,220,120))
local sReb=chip("REBIRTH",2,Color3.fromRGB(120,160,255))
local sAsc=chip("ASCEND",3,Color3.fromRGB(200,80,255))
local sWin=chip("WINS",4,Color3.fromRGB(255,215,80))

local tabBar=F(body,UDim2.new(1,-16,0,30),UDim2.new(0,8,0,74),Color3.fromRGB(14,14,24)); Corner(tabBar,8)
local TABS={"MAIN","UPGRADES","TP","MISC"}; local tBtns={}
for i,n in ipairs(TABS) do
    local b=B(tabBar,n,UDim2.new(0.25,-5,1,-6),UDim2.new((i-1)*0.25,3,0,3),Color3.fromRGB(18,18,30),Color3.fromRGB(100,100,130))
    Corner(b,6); b.TextSize=11; tBtns[n]=b
end
local cnt=F(body,UDim2.new(1,-16,1,-112),UDim2.new(0,8,0,112),Color3.new(0,0,0),1); cnt.ClipsDescendants=true
local pages={}
for _,n in TABS do local p=F(cnt,UDim2.new(1,0,1,0),nil,Color3.new(0,0,0),1); p.Visible=n=="MAIN"; pages[n]=p end
local function tabKey(n) return (n=="TP") and "tp" or n:lower() end
local function switchTab(name)
    for n,p in pages do p.Visible=n==name end
    for n,b in tBtns do local on=n==name; local col=COLS[tabKey(n)]
        TweenService:Create(b,TweenInfo.new(0.15),{BackgroundColor3=on and(col or Color3.fromRGB(50,80,180))or Color3.fromRGB(18,18,30),TextColor3=on and Color3.new(1,1,1)or Color3.fromRGB(100,100,130)}):Play()
    end
end
for n,b in tBtns do b.MouseButton1Click:Connect(function() switchTab(n) end) end
switchTab("MAIN")

local function tRow(par,lbl,sub,key,yp,col)
    local row=F(par,UDim2.new(1,0,0,50),UDim2.new(0,0,0,yp),Color3.fromRGB(14,14,24)); Corner(row,8)
    local rs=Stroke(row,Color3.fromRGB(24,24,42))
    local bar=F(row,UDim2.new(0,3,0.65,0),UDim2.new(0,0,0.175,0),col); Corner(bar,2)
    L(row,lbl,UDim2.new(1,-92,0,22),UDim2.new(0,12,0,8),Color3.fromRGB(225,225,235),14)
    L(row,sub,UDim2.new(1,-92,0,14),UDim2.new(0,12,0,29),Color3.fromRGB(65,65,95),10,Enum.Font.Gotham)
    local track=F(row,UDim2.new(0,54,0,26),UDim2.new(1,-64,0.5,-13),Color3.fromRGB(28,28,46)); Corner(track,13)
    local ts=Stroke(track,Color3.fromRGB(45,45,72))
    local knob=F(track,UDim2.new(0,20,0,20),UDim2.new(0,3,0.5,-10),Color3.fromRGB(70,70,100)); Corner(knob,10)
    local cb=B(track,"",UDim2.new(1,0,1,0),nil,Color3.new(0,0,0),Color3.new(0,0,0)); cb.BackgroundTransparency=1
    cb.MouseButton1Click:Connect(function()
        toggles[key]=not toggles[key]; local on=toggles[key]; local tw=TweenInfo.new(0.18)
        TweenService:Create(knob,tw,{Position=on and UDim2.new(0,31,0.5,-10)or UDim2.new(0,3,0.5,-10),BackgroundColor3=on and Color3.new(1,1,1)or Color3.fromRGB(70,70,100)}):Play()
        TweenService:Create(track,tw,{BackgroundColor3=on and col or Color3.fromRGB(28,28,46)}):Play()
        TweenService:Create(ts,tw,{Color=on and col or Color3.fromRGB(45,45,72)}):Play()
        TweenService:Create(rs,tw,{Color=on and col or Color3.fromRGB(24,24,42)}):Play()
    end)
end

-- MAIN + click-delay slider
tRow(pages.MAIN,"Auto Gain Power","Gain Power","autoClick",0,COLS.main)
local minD,maxD=0.0001,1
local function d2a(d) return math.log(d/minD)/math.log(maxD/minD) end
local function a2d(a) return minD*(maxD/minD)^a end
local sRow=F(pages.MAIN,UDim2.new(1,0,0,46),UDim2.new(0,0,0,54),Color3.fromRGB(14,14,24)); Corner(sRow,8); Stroke(sRow,Color3.fromRGB(24,24,42))
L(sRow,"CLICK DELAY",UDim2.new(0.55,0,0,18),UDim2.new(0,12,0,6),Color3.fromRGB(200,200,215),12)
local valLbl=L(sRow,string.format("%.4fs",clickDelay),UDim2.new(0.45,-12,0,18),UDim2.new(0.55,0,0,6),COLS.main,12,Enum.Font.GothamBold,Enum.TextXAlignment.Right)
local strack=F(sRow,UDim2.new(1,-24,0,6),UDim2.new(0,12,0,32),Color3.fromRGB(34,34,54)); Corner(strack,3)
local fill=F(strack,UDim2.new(d2a(clickDelay),0,1,0),nil,COLS.main); Corner(fill,3)
local knob=F(strack,UDim2.new(0,15,0,15),UDim2.new(d2a(clickDelay),-7,0.5,-7),Color3.new(1,1,1)); Corner(knob,8); Stroke(knob,COLS.main,1)
local hit=B(sRow,"",UDim2.new(1,-24,0,24),UDim2.new(0,12,0,23),Color3.new(0,0,0),Color3.new(0,0,0)); hit.BackgroundTransparency=1
local sliding=false
local function applyAlpha(a) a=math.clamp(a,0,1); clickDelay=a2d(a); fill.Size=UDim2.new(a,0,1,0); knob.Position=UDim2.new(a,-7,0.5,-7); valLbl.Text=string.format("%.4fs",clickDelay) end
hit.MouseButton1Down:Connect(function() sliding=true; local mx=UIS:GetMouseLocation().X; applyAlpha((mx-strack.AbsolutePosition.X)/strack.AbsoluteSize.X) end)
table.insert(conns, UIS.InputEnded:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then sliding=false end end))
table.insert(conns, UIS.InputChanged:Connect(function(i) if sliding and i.UserInputType==Enum.UserInputType.MouseMovement then applyAlpha((i.Position.X-strack.AbsolutePosition.X)/strack.AbsoluteSize.X) end end))
tRow(pages.MAIN,"Auto JUMP","Jump > stop at peak > rejump","turboJump",104,Color3.fromRGB(80,220,255))
tRow(pages.MAIN,"AUTO REBIRTH","Auto Rebirth every 0.1s","autoRebirth",156,Color3.fromRGB(120,160,255))
tRow(pages.MAIN,"AUTO ASCEND","Auto Ascend when Rebirth count reached","autoAscend",208,Color3.fromRGB(200,80,255))

-- UPGRADES
local uScr=Instance.new("ScrollingFrame",pages.UPGRADES)
uScr.Size=UDim2.new(1,0,1,0); uScr.BackgroundTransparency=1; uScr.BorderSizePixel=0; uScr.ScrollBarThickness=3; uScr.CanvasSize=UDim2.new(0,0,0,#UPGRADES*54); uScr.ScrollBarImageColor3=Color3.fromRGB(140,100,255)
for i,u in ipairs(UPGRADES) do tRow(uScr,u.label,"Auto buy when affordable",u.key,(i-1)*54,u.col) end

-- TP
local tpPage=pages.TP
L(tpPage,"WORLDS",UDim2.new(1,0,0,16),UDim2.new(0,2,0,0),Color3.fromRGB(255,120,200),11,Enum.Font.GothamBold)
local wDest={{"Golden",Color3.fromRGB(255,200,50)},{"Lava",Color3.fromRGB(255,90,50)},{"Forest",Color3.fromRGB(80,220,120)},{"Frozen",Color3.fromRGB(120,200,255)},{"Twilight Vale",Color3.fromRGB(180,120,255)},{"Spawn",Color3.fromRGB(200,200,200)}}
for i,d in ipairs(wDest) do
    local col=(i-1)%2; local rowi=math.floor((i-1)/2)
    local b=B(tpPage,d[1]=="Twilight Vale" and "Twilight" or d[1],UDim2.new(0.5,-5,0,34),UDim2.new(col*0.5,col==0 and 0 or 10,0,20+rowi*40),Color3.fromRGB(18,18,30),d[2])
    Corner(b,7); Stroke(b,d[2],1); b.TextSize=13
    b.MouseButton1Click:Connect(function()
        TweenService:Create(b,TweenInfo.new(0.1),{BackgroundColor3=d[2]}):Play()
        task.spawn(function()
            if d[1]=="Spawn" then local sp=workspace:FindFirstChild("SpawnLocation"); if sp then tpTo(sp.Position) end
            else local pos=getWorldPos(d[1]); if pos then tpTo(pos) end end
            task.wait(0.15); TweenService:Create(b,TweenInfo.new(0.1),{BackgroundColor3=Color3.fromRGB(18,18,30)}):Play()
        end)
    end)
end
L(tpPage,"CUSTOM SPOTS  (eg. walk to a machine, hit SET)",UDim2.new(1,0,0,16),UDim2.new(0,2,0,148),Color3.fromRGB(255,120,200),10,Enum.Font.GothamBold)
for i,spot in ipairs(customSpots) do
    local y=168+(i-1)*40
    local row=F(tpPage,UDim2.new(1,0,0,34),UDim2.new(0,0,0,y),Color3.fromRGB(16,16,28)); Corner(row,7)
    local nm=L(row,spot.name..(spot.pos and "  (saved)" or "  (empty)"),UDim2.new(0.5,-6,1,0),UDim2.new(0,10,0,0),spot.pos and Color3.fromRGB(120,220,150) or Color3.fromRGB(150,150,180),12)
    local setB=B(row,"SET",UDim2.new(0.22,-4,0.74,0),UDim2.new(0.52,0,0.13,0),Color3.fromRGB(40,40,70),Color3.fromRGB(200,200,255)); Corner(setB,5); setB.TextSize=12
    local goB=B(row,"GO",UDim2.new(0.22,-4,0.74,0),UDim2.new(0.76,0,0.13,0),Color3.fromRGB(30,80,120),Color3.fromRGB(180,220,255)); Corner(goB,5); goB.TextSize=12
    setB.MouseButton1Click:Connect(function()
        local hrp=getHRP(); if hrp then spot.pos=hrp.Position; nm.Text=spot.name.."  (saved)"; nm.TextColor3=Color3.fromRGB(120,220,150); saveSpots()
            TweenService:Create(setB,TweenInfo.new(0.1),{BackgroundColor3=Color3.fromRGB(40,140,70)}):Play(); task.wait(0.15); TweenService:Create(setB,TweenInfo.new(0.15),{BackgroundColor3=Color3.fromRGB(40,40,70)}):Play()
        end
    end)
    goB.MouseButton1Click:Connect(function()
        if spot.pos then tpTo(spot.pos); TweenService:Create(goB,TweenInfo.new(0.1),{BackgroundColor3=Color3.fromRGB(40,140,200)}):Play(); task.wait(0.15); TweenService:Create(goB,TweenInfo.new(0.15),{BackgroundColor3=Color3.fromRGB(30,80,120)}):Play() end
    end)
end

-- MISC (+ AUTO MERGE)
tRow(pages.MISC,"EQUIP BEST PETS","Auto equip strongest pets","autoEquipBest",0,Color3.fromRGB(200,80,255))
tRow(pages.MISC,"AUTO MERGE PETS","Auto Merge","autoMerge",54,Color3.fromRGB(120,255,180))
tRow(pages.MISC,"AUTO BADDIES","Buy & equip best (re-buys after ascend)","autoBaddies",108,Color3.fromRGB(255,120,200))
tRow(pages.MISC,"AUTO WINGS","Buy & equip best for jump power","autoWings",162,Color3.fromRGB(120,200,255))

-- ====== LOOPS ======
-- RGB border (only thing on Heartbeat for performance)
local hue=0
table.insert(conns, RunService.Heartbeat:Connect(function(dt)
    if not sg or not sg.Parent then return end
    hue=(hue+dt*0.4)%1; rgbS.Color=Color3.fromHSV(hue,1,1); dot.BackgroundColor3=Color3.fromHSV(hue,0.7,1)
end))
-- Stats
task.spawn(function() while sg and sg.Parent do
    sPwr.Text=fmtNum(getPower()); sMon.Text=fmtNum(getMoney()); sReb.Text=fmtNum(getRebirth()); sAsc.Text=fmtNum(getAscend()); sWin.Text=fmtNum(getWins())
    task.wait(0.5) end end)
-- Auto Click (uses slider delay)
task.spawn(function() while sg and sg.Parent do if toggles.autoClick then pcall(function() Remotes.Bubble:FireServer() end); task.wait(clickDelay) else task.wait(0.1) end end end)
-- Turbo Jump: Deploy > climb while the per-second altitude gain stays high > Stop when it drops > repeat
-- Reads the in-game "Current altitude" label and watches how much it gains each second.
-- Stops once the gain falls below TURBO_RATEFRAC of the best gain seen (for TURBO_SLOW secs),
-- or the altitude stops rising, or the safety cap TURBO_MAXSEC is reached.
local TURBO_RATEFRAC=0.9   -- "no longer effective": gain dropped below 90% of peak gain
local TURBO_SLOW=3         -- consecutive slow seconds before stopping
local TURBO_MAXSEC=120     -- safety cap per jump (high-power accounts climb a long time)
local ALT_UNIT={m=1,km=1e3,Mm=1e6,Gm=1e9,Tm=1e12,Pm=1e15,Em=1e18}
local function readAlt()
    local m=lp.PlayerGui:FindFirstChild("Main"); if not m then return nil end
    local ok,lbl=pcall(function() return m.Top.Frame.CurrentJump.CurrentJumpLabel end)
    if not ok or not lbl then return nil end
    local num,unit=tostring(lbl.Text):match("([%d%.]+)%s*(%a+)")
    if not num then return nil end
    return tonumber(num)*(ALT_UNIT[unit] or 1)
end
task.spawn(function() while sg and sg.Parent do
    if toggles.turboJump and isOnGround() then
        task.spawn(function() pcall(function() JumpBar:Deploy() end) end)
        task.wait(1.2) -- let the jump get going
        local last=readAlt() or 0
        local maxRate=0; local slow=0; local t0=tick()
        while toggles.turboJump and (tick()-t0<TURBO_MAXSEC) do
            task.wait(1)
            local a=readAlt() or last
            local rate=a-last; last=a
            if rate<=0 then break end                          -- altitude no longer rising -> stop
            if rate>maxRate then maxRate=rate end
            if maxRate>0 and rate<maxRate*TURBO_RATEFRAC then slow=slow+1 else slow=0 end
            if slow>=TURBO_SLOW then break end                 -- gain dropped -> no longer effective -> stop
        end
        stopJump(); task.wait(0.35)
    else task.wait(0.2) end
end end)
-- Auto Rebirth
task.spawn(function() local lastR=0; while sg and sg.Parent do
    if toggles.autoRebirth then local now=tick(); if isOnGround() and now-lastR>=0.3 then
        local ok,cost=pcall(getRebirthCost); if ok and getMoney()>=cost then pcall(function() Events.Rebirth:FireServer() end); lastR=now end
    end end; task.wait(0.1) end end)
-- Auto Upgrades
task.spawn(function() while sg and sg.Parent do pcall(function()
    for _,u in UPGRADES do if toggles[u.key] then local fr=sf:FindFirstChild(u.frame); if fr then local btn=fr.Bg.UpgradeButton; if btn and btn.Visible then Events.Upgrade:FireServer(btn) end end end end
end); task.wait(0.3) end end)
-- Auto Ascend
task.spawn(function() while sg and sg.Parent do if toggles.autoAscend then pcall(function()
    if isOnGround() and getRebirth()>=(8+getAscend()*3) then Events.Ascend:FireServer() end
end) end; task.wait(1) end end)
-- Auto Equip Best
task.spawn(function() while sg and sg.Parent do if toggles.autoEquipBest then pcall(function() Remotes.Pets.EquipBestPets:FireServer() end) end; task.wait(5) end end)
-- Auto Merge (one merge per tick, re-reads state)
task.spawn(function() while sg and sg.Parent do
    if toggles.autoMerge then local did=autoMergeOnce(); task.wait(did and 0.6 or 2) else task.wait(0.5) end
end end)
-- Auto Baddies (re-buys + re-equips strongest; baddies reset on ascend)
task.spawn(function() while sg and sg.Parent do
    if toggles.autoBaddies then pcall(function() autoGear(EnergysCfg,"Energys",Events.BuyEnergy,Events.EquipEnergy,"Energy") end) end
    task.wait(2)
end end)
-- Auto Wings (buy & equip strongest for jump power)
task.spawn(function() while sg and sg.Parent do
    if toggles.autoWings then pcall(function() autoGear(WingsCfg,"Wings",Events.BuyWing,Events.EquipWing,"Wing") end) end
    task.wait(2)
end end)

warn("Baddie Jumping Script loaded!")
