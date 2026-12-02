-- Flying Waypoint Controller V15 - Fast Flight
-- LocalScript for an authorized Roblox Studio experience.
local Players = game:GetService('Players')
local RunService = game:GetService('RunService')
local HttpService = game:GetService('HttpService')
local UserInputService = game:GetService('UserInputService')
local player = Players.LocalPlayer
local parent = player:WaitForChild('PlayerGui')
local previous = parent:FindFirstChild('FlyingWaypoints')
if previous then previous:Destroy() end
local points = {}
local token = 0
local running = false
local activeRoot, originalAnchored
local avoidance, landing = true, true
local gui = Instance.new('ScreenGui')
gui.Name = 'FlyingWaypoints'
gui.ResetOnSpawn = false
gui.Parent = parent
-- Fixed header and reminder stay visible while the content scrolls.
local window = Instance.new('Frame')
window.Size = UDim2.new(.9,0,.8,0)
window.AnchorPoint = Vector2.new(.5,.5)
window.Position = UDim2.fromScale(.5,.5)
window.BackgroundColor3 = Color3.fromRGB(24,26,32)
window.ClipsDescendants = true
window.Parent = gui
local constraint = Instance.new('UISizeConstraint',window)
constraint.MaxSize = Vector2.new(340,650)
local dragBar = Instance.new('TextButton')
dragBar.Text = 'V15  |  DRAG TO MOVE'
dragBar.Font = Enum.Font.GothamBold
dragBar.TextSize = 14
dragBar.TextColor3 = Color3.new(1,1,1)
dragBar.BackgroundColor3 = Color3.fromRGB(48,54,70)
dragBar.Size = UDim2.new(1,0,0,36)
dragBar.Parent = window
local panel = Instance.new('ScrollingFrame')
panel.Position = UDim2.fromOffset(0,72)
panel.Size = UDim2.new(1,0,1,-72)
panel.BackgroundTransparency = 1
panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
panel.CanvasSize = UDim2.new()
panel.ScrollBarThickness = 5
panel.Parent = window
local dragInput, dragStart, startPosition
dragBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragInput = input
        dragStart = input.Position
        startPosition = window.Position
    end
end)
local dragMove = UserInputService.InputChanged:Connect(function(input)
    if not dragInput then return end
    if input ~= dragInput and not (dragInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then return end
    local delta = input.Position - dragStart
    local viewport = gui.AbsoluteSize
    local half = window.AbsoluteSize/2
    local x = startPosition.X.Scale*viewport.X + startPosition.X.Offset + delta.X
    local y = startPosition.Y.Scale*viewport.Y + startPosition.Y.Offset + delta.Y
    window.Position = UDim2.fromOffset(math.clamp(x,half.X,math.max(half.X,viewport.X-half.X)),math.clamp(y,half.Y,math.max(half.Y,viewport.Y-half.Y)))
end)
local dragEnd = UserInputService.InputEnded:Connect(function(input)
    if input == dragInput then dragInput = nil end
end)
local layout = Instance.new('UIListLayout',panel)
layout.Padding = UDim.new(0,5)
local padding = Instance.new('UIPadding',panel)
padding.PaddingLeft = UDim.new(0,8)
padding.PaddingRight = UDim.new(0,8)
padding.PaddingTop = UDim.new(0,8)
-- Create a GUI control.
local function control(class,text,height,container)
    local item = Instance.new(class)
    item.Size = UDim2.new(1,-5,0,height or 32)
    item.BackgroundColor3 = Color3.fromRGB(48,54,70)
    item.TextColor3 = Color3.new(1,1,1)
    item.TextSize = 14
    item.Font = Enum.Font.Gotham
    item.Text = text
    item.Parent = container or panel
    Instance.new('UICorner',item)
    return item
end
local function button(text,callback)
    local b = control('TextButton',text)
    b.Activated:Connect(callback)
    return b
end
-- Create a named numeric setting.
local function setting(name,default)
    control('TextLabel',name,24).BackgroundTransparency = 1
    local b = control('TextBox',tostring(default))
    b.ClearTextOnFocus = false
    return b
end
local function number(box,default,lo,hi)
    local n = tonumber(box.Text)
    if not n or n ~= n or math.abs(n)==math.huge then n=default end
    return math.clamp(n,lo,hi)
end
control('TextLabel','FLYING WAYPOINTS V15 - Fast Flight',36)
local speed = setting('Flight speed (studs/sec)',1000)
local delayBox = setting('Ground / waypoint wait (seconds)',0.5)
local clearance = setting('Side clearance (studs)',1)
local takeoff = setting('Takeoff height (studs)',12)
local status = control('TextLabel','Idle',42)
status.TextWrapped = true
-- Optional idle reminder for Studio; does not simulate player input.
local idleReminder = false
local idleButton
idleButton = control('TextButton','IDLE REMINDER: OFF',36,window)
idleButton.Size = UDim2.new(1,0,0,36)
idleButton.Position = UDim2.fromOffset(0,36)
idleButton.Activated:Connect(function()
    idleReminder = not idleReminder
    idleButton.Text = 'IDLE REMINDER: '..(idleReminder and 'ON' or 'OFF')
end)
local idleConnection = player.Idled:Connect(function()
    if idleReminder then
        pcall(function()
            game:GetService('StarterGui'):SetCore('SendNotification',{Title='Waypoint controller',Text='You are idle. Interact with the game to remain active.',Duration=8})
        end)
    end
end)
-- Restore original character physics and cancel the current run.
local function stop(message)
    token += 1
    running = false
    if activeRoot and activeRoot.Parent then
        activeRoot.Anchored = originalAnchored
        activeRoot.AssemblyLinearVelocity = Vector3.zero
    end
    activeRoot = nil
    status.Text = message or 'Stopped'
end
local avoidButton, landButton
avoidButton = button('OBSTACLE AVOIDANCE: ON',function()
    stop()
    avoidance = not avoidance
    avoidButton.Text = 'OBSTACLE AVOIDANCE: '..(avoidance and 'ON' or 'OFF')
end)
landButton = button('AUTOMATIC LANDING: ON',function()
    stop()
    landing = not landing
    landButton.Text = 'AUTOMATIC LANDING: '..(landing and 'ON' or 'OFF')
end)
local function characterParts()
    local c = player.Character
    return c and c:FindFirstChild('HumanoidRootPart'), c and c:FindFirstChildOfClass('Humanoid')
end
local rows = Instance.new('Frame')
rows.BackgroundTransparency = 1
rows.Size = UDim2.new(1,-5,0,0)
rows.AutomaticSize = Enum.AutomaticSize.Y
local rowLayout = Instance.new('UIListLayout',rows)
rowLayout.Padding = UDim.new(0,3)
-- Rebuild the waypoint list with individual delete buttons.
local function refresh()
    for _,child in ipairs(rows:GetChildren()) do
        if child:IsA('TextButton') then child:Destroy() end
    end
    for i,p in ipairs(points) do
        local index = i
        local b = control('TextButton',string.format('%d: %.1f, %.1f, %.1f  [Delete]',i,p.X,p.Y,p.Z),30,rows)
        b.Activated:Connect(function() stop(); table.remove(points,index); refresh() end)
    end
end
button('ADD CURRENT WAYPOINT',function()
    local root = characterParts()
    if root then stop(); table.insert(points,root.Position); refresh(); status.Text='Added waypoint '..#points end
end)
rows.Parent = panel
-- Build collision query parameters excluding the character.
local function params(root)
    local p = RaycastParams.new()
    p.FilterType = Enum.RaycastFilterType.Exclude
    p.FilterDescendantsInstances = {root.Parent}
    p.RespectCanCollide = true
    p.CollisionGroup = root.CollisionGroup
    return p
end
-- Estimate root height above the feet, including R6 rigs.
local function footHeight(root,humanoid)
    local h = root.Size.Y/2 + humanoid.HipHeight
    if humanoid.RigType == Enum.HumanoidRigType.R6 then
        local leg = root.Parent:FindFirstChild('Left Leg')
        h += leg and leg.Size.Y or 2
    end
    return math.max(h,1)
end
-- Sweep a character-sized box along a segment. A small sole gap
-- avoids treating ordinary floor contact as a wall.
local function clear(root,humanoid,a,b,force)
    if not avoidance and not force then return true end
    local d = b-a
    if d.Magnitude < .001 then return true end
    local h = footHeight(root,humanoid)
    local extra = number(clearance,1,0,8)
    local size = Vector3.new(math.max(2,root.Size.X)+extra, math.max(1,h*2-.4), math.max(2,root.Size.Z)+extra)
    local length = d.Magnitude
    local covered = 0
    local query = params(root)
    while covered < length do
        local step = math.min(200,length-covered)
        if workspace:Blockcast(CFrame.new(a+d.Unit*covered),size,d.Unit*step,query) then return false end
        covered += step
    end
    return true
end
-- Search progressively wider collision-checked detours.
local function route(root,humanoid,target,id,force)
    local a = root.Position
    if clear(root,humanoid,a,target,force) then return {target} end
    local delta = target-a
    local flat = Vector3.new(delta.X,0,delta.Z)
    local side = flat.Magnitude > .001 and Vector3.new(-flat.Z,0,flat.X).Unit or Vector3.new(1,0,0)
    local up = Vector3.new(0,1,0)
    local directions = {up,side,-side,(up+side).Unit,(up-side).Unit, -up,(-up+side).Unit,(-up-side).Unit}
    for _,distance in ipairs({6,12,24,48,96,192,384,768}) do
        for _,direction in ipairs(directions) do
            if not running or token ~= id or not root.Parent then return nil end
            local b,c = a+direction*distance,target+direction*distance
            if clear(root,humanoid,a,b,force) and clear(root,humanoid,b,c,force) and clear(root,humanoid,c,target,force) then
                return {b,c,target}
            end
        end
        task.wait()
    end
    return nil
end
local function valid(root,id)
    return running and token==id and root.Parent~=nil
end
-- Move in small frame-timed increments and rescan each increment.
local function segment(root,humanoid,target,id,force)
    while valid(root,id) do
        local d=target-root.Position
        if d.Magnitude<=.05 then return true end
        local dt=RunService.Heartbeat:Wait()
        if not valid(root,id) then return false end
        d=target-root.Position
        if d.Magnitude<=.05 then return true end
        local step=math.min(d.Magnitude,number(speed,1000,1,3000)*math.min(dt,.1),200)
        local nextPos=root.Position+d.Unit*step
        if not clear(root,humanoid,root.Position,nextPos,force) then return false end
        root.CFrame=CFrame.new(nextPos)*root.CFrame.Rotation
    end
    return false
end
-- Retry blocked paths until a clear detour is available or the user stops.
local function fly(root,humanoid,target,id,force)
    while valid(root,id) do
        local path=route(root,humanoid,target,id,force)
        if path then
            local complete=true
            if #path>1 then status.Text='Flying around obstacle...' end
            for _,p in ipairs(path) do
                if not segment(root,humanoid,p,id,force) then complete=false; break end
            end
            if complete then return true end
        end
        if not valid(root,id) then return false end
        status.Text='Blocked - searching for another route...'
        task.wait(.25)
    end
    return false
end
-- Detect the first walkable surface below the recorded position.
local function ground(root,humanoid,point)
    local hit=workspace:Raycast(point+Vector3.new(0,.5,0),Vector3.new(0,-500,0),params(root))
    if not hit or hit.Normal.Y<.65 then return nil end
    return hit.Position+Vector3.new(0,footHeight(root,humanoid)+.2,0)
end
-- Wait while checking cancellation and optionally ground contact.
local function pause(root,humanoid,id,seconds,requireGround)
    local elapsed=0
    repeat
        local dt=RunService.Heartbeat:Wait()
        if not valid(root,id) then return false end
        if not requireGround or humanoid.FloorMaterial~=Enum.Material.Air then elapsed+=dt else return false end
    until elapsed>=seconds
    return true
end
-- Land, release anchoring, confirm physical floor contact, and dwell.
local function land(root,humanoid,point,id)
    local destination=ground(root,humanoid,point)
    if not destination then return false,'No walkable ground below waypoint' end
    local above=destination+Vector3.new(0,number(takeoff,12,2,100),0)
    if not fly(root,humanoid,above,id) then return false,'Landing approach blocked' end
    status.Text='Descending...'
    if not fly(root,humanoid,destination,id,true) then return false,'Descent cancelled' end
    if not valid(root,id) then return false,'Stopped' end
    root.AssemblyLinearVelocity=Vector3.zero
    root.Anchored=false
    local elapsed=0
    repeat
        elapsed+=RunService.Heartbeat:Wait()
        if not valid(root,id) then return false,'Stopped' end
        if elapsed>3 then return false,'Could not confirm ground contact' end
    until humanoid.FloorMaterial~=Enum.Material.Air
    -- Remain grounded for 0.3 seconds before performing one normal jump.
    status.Text='Settling before jump...'
    local stableTime, settleElapsed = 0, 0
    while stableTime < .3 do
        local dt = RunService.Heartbeat:Wait()
        if not valid(root,id) then return false,'Stopped' end
        settleElapsed += dt
        if humanoid.FloorMaterial ~= Enum.Material.Air
            and math.abs(root.AssemblyLinearVelocity.Y) < .5
            and humanoid:GetState() ~= Enum.HumanoidStateType.Freefall
            and humanoid:GetState() ~= Enum.HumanoidStateType.Jumping then
            stableTime += dt
        else
            stableTime = 0
        end
        if settleElapsed >= 5 then return false,'Could not stabilize landing' end
    end
    -- Request a normal humanoid jump after the character has settled.
    if root.Anchored then return false,'Cannot jump: character anchored' end
    if not humanoid:GetStateEnabled(Enum.HumanoidStateType.Jumping) then
        return false,'Cannot jump: jumping disabled'
    end
    status.Text='Jumping...'
    humanoid.Jump = true
    humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
    local airborne, rose = false, false
    local jumpElapsed = 0
    local startY = root.Position.Y
    repeat
        jumpElapsed += RunService.Heartbeat:Wait()
        if not valid(root,id) then humanoid.Jump=false; return false,'Stopped' end
        if root.AssemblyLinearVelocity.Y > 1 or root.Position.Y > startY + .15 then rose=true end
        if humanoid.FloorMaterial == Enum.Material.Air then airborne=true end
        if rose or airborne then humanoid.Jump=false end
        if jumpElapsed >= 1 and not airborne then
            humanoid.Jump=false
            return false,'Jump failed to leave ground'
        end
        if jumpElapsed >= 5 then
            humanoid.Jump=false
            return false,'Jump failed to land'
        end
    until airborne and humanoid.FloorMaterial ~= Enum.Material.Air and root.AssemblyLinearVelocity.Y <= .5
    humanoid.Jump = false
    status.Text='Landed - waiting...'
    if not pause(root,humanoid,id,number(delayBox,0.5,0,60),true) then return false,'Ground contact lost' end
    if not valid(root,id) then return false,'Stopped' end
    root.Anchored=true
    root.AssemblyLinearVelocity=Vector3.zero
    status.Text='Taking off...'
    local lift=root.Position+Vector3.new(0,number(takeoff,12,2,100),0)
    if not fly(root,humanoid,lift,id,true) then return false,'Takeoff blocked' end
    return true
end
-- Start the continuous waypoint loop.
local function start()
    if running or #points==0 then return end
    local root,humanoid=characterParts()
    if not root or not humanoid then return end
    if root.Anchored then status.Text='Character already anchored'; return end
    running=true; token+=1
    local id=token
    activeRoot=root; originalAnchored=root.Anchored
    root.Anchored=true
    task.spawn(function()
        local ok,err=pcall(function()
            if landing then
                local lift=root.Position+Vector3.new(0,number(takeoff,12,2,100),0)
                if not fly(root,humanoid,lift,id,true) then if token==id then stop('Initial takeoff blocked') end; return end
            end
            while valid(root,id) do
                for i,p in ipairs(points) do
                    if not valid(root,id) then return end
                    status.Text='Waypoint '..i..' / '..#points
                    local success,reason
                    if landing then
                        success,reason=land(root,humanoid,p,id)
                    else
                        success=fly(root,humanoid,p,id)
                        if success then success=pause(root,humanoid,id,number(delayBox,0.5,0,60),false) end
                        reason='No clear route'
                    end
                    if not success then if token==id then stop(reason) end; return end
                end
            end
        end)
        if not ok and token==id then stop('Flight error'); warn(err) end
    end)
end
button('START LOOP',start)
button('STOP',function() stop() end)
local export=control('TextBox','',42)
export.PlaceholderText='Route JSON: copy or paste here'
export.ClearTextOnFocus=false
-- Export coordinates as portable JSON; no executor APIs required.
button('SAVE / EXPORT ROUTE',function()
    local data={}
    for _,p in ipairs(points) do table.insert(data,{x=p.X,y=p.Y,z=p.Z}) end
    export.Text=HttpService:JSONEncode(data)
    status.Text='Copy JSON to keep the route'
end)
-- Import and validate a previously exported route.
button('LOAD / IMPORT ROUTE',function()
    local ok,data=pcall(function()
        local raw=HttpService:JSONDecode(export.Text)
        assert(type(raw)=='table' and #raw<=1000)
        local loaded={}
        for _,p in ipairs(raw) do
            for _,n in ipairs({p.x,p.y,p.z}) do assert(type(n)=='number' and n==n and math.abs(n)<1000000) end
            assert(type(p.x)=='number' and type(p.y)=='number' and type(p.z)=='number')
            table.insert(loaded,Vector3.new(p.x,p.y,p.z))
        end
        return loaded
    end)
    if ok then stop(); points=data; refresh(); status.Text='Route loaded' else status.Text='Invalid route JSON' end
end)
button('CLEAR WAYPOINTS',function() stop(); points={}; refresh() end)
button('CLOSE',function() gui:Destroy() end)
local connection=player.CharacterRemoving:Connect(function() stop('Character respawned') end)
gui.Destroying:Connect(function() stop(); connection:Disconnect(); dragMove:Disconnect(); dragEnd:Disconnect(); idleConnection:Disconnect() end)
refresh()
