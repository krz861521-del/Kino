--[[ BLR · Auto Dribble v7 · cliente
	Descubre el remote Dribble, aprende qué estado del personaje cambia al dribblear y lo mantiene
	re-disparando el remote solo cuando el servidor lo acepta (la animación no se repite).
	F7 on/off · F9 panel · getgenv().AutoDribbleSettings.report() copia el informe de diagnóstico ]]

-- 1) SERVICIOS, JANITOR Y LOG ---------------------------------------------------------------------
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local L = Players.LocalPlayer or Players.PlayerAdded:Wait()
local ENV = getgenv and getgenv() or _G
local dead = false

local errs, trash, ctrash = {}, {}, {}
local function guard(tag, f, ...)
	local ok, e = pcall(f, ...)
	if not ok then
		errs[tag] = (errs[tag] or 0) + 1
		if errs[tag] <= 3 then warn("[AutoDribble] " .. tag .. ": " .. tostring(e)) end
	end
	return ok, e
end
local function keep(x) trash[#trash + 1] = x return x end
local function ckeep(x) ctrash[#ctrash + 1] = x return x end
local function sweep(list)
	for i = #list, 1, -1 do
		local x = list[i]
		list[i] = nil
		guard("limpieza", function()
			local t = typeof(x)
			if t == "RBXScriptConnection" then x:Disconnect()
			elseif t == "Instance" then x:Destroy()
			elseif t == "function" then x() end
		end)
	end
end

-- 2) AJUSTES Y PERSISTENCIA -----------------------------------------------------------------------
local S = ENV.AutoDribbleSettings
if type(S) ~= "table" then
	S = {}
	ENV.AutoDribbleSettings = S
end
if type(S.unload) == "function" then guard("previo", S.unload)
elseif type(S.stop) == "function" then guard("previo", S.stop) end

local DEF = {
	Enabled = true,
	range = 30,        -- distancia máx. a la que se vigila una barrida
	cooldown = 0.3,    -- seg. mínimos entre dribbles iniciados por el script
	approach = true,   -- solo reacciona si la barrida viene hacia ti
	window = 0.45,     -- tiempo máx. al impacto para disparar (se acorta si el efecto aprendido dura menos)
	near = 8,          -- dentro de esta distancia la barrida ya cuenta como amenaza
	hit = 7,           -- distancia mínima de paso para considerarla impacto
	extend = 2,        -- segundos extra de efecto
	chain = true,      -- mantiene el efecto re-disparando el remote cuando el servidor lo acepta
	manual = true,     -- también extiende los dribbles que haces tú
	blind = false,     -- sin estado visible: encadena a ciegas cada blindGap s (último recurso)
	blindGap = 1,
	key = Enum.KeyCode.F7,
	panelKey = Enum.KeyCode.F9,
	cancelOn = { "shoot", "pass", "kick", "dive", "tackle", "slide", "steal", "cross", "volley" },
	file = "BLR_AutoDribble.json",
}
for k, v in pairs(DEF) do
	if S[k] == nil then S[k] = v end
end

local SAVEB = { "Enabled", "chain", "manual", "approach", "collapsed" }
local SAVEN = { extend = { 0, 5 }, range = { 5, 80 } }
local function loadCfg()
	if not (isfile and readfile and isfile(S.file)) then return end
	local ok, d = pcall(function() return HttpService:JSONDecode(readfile(S.file)) end)
	if not ok or type(d) ~= "table" then return end -- archivo corrupto: se queda con los valores por defecto
	for _, k in ipairs(SAVEB) do
		if type(d[k]) == "boolean" then S[k] = d[k] end
	end
	for k, lim in pairs(SAVEN) do
		if type(d[k]) == "number" then S[k] = math.clamp(d[k], lim[1], lim[2]) end
	end
end
local function saveCfg()
	if not writefile then return end
	local d = {}
	for _, k in ipairs(SAVEB) do d[k] = S[k] end
	for k in pairs(SAVEN) do d[k] = S[k] end
	guard("guardar", function() writefile(S.file, HttpService:JSONEncode(d)) end)
end
loadCfg()

-- 3) ESTADO COMPARTIDO ----------------------------------------------------------------------------
local LR = { hits = {}, lat = {}, fires = 0, acc = 0, rej = 0 } -- lo aprendido (solo en memoria)
local state, onAt, dur, meta = {}, {}, {}, {}                    -- eventos booleanos del personaje
local char, root, hum, hbCache, tracks = nil, nil, nil, nil, {}
local remote, rparent, dribbles, busy
local chain, selfFiring, lastAuto = nil, false, -1e9
local pingV, pingAt = 0, -1e9
local refresh, unload

local function flagKey() return S.flag or LR.flag end
local function ping()
	local now = os.clock()
	if now - pingAt > 1 then
		pingAt = now
		local ok, p = pcall(L.GetNetworkPing, L)
		if ok and type(p) == "number" then pingV = math.clamp(p, 0, 0.25) end
	end
	return pingV
end
local function waitTime() return 0.55 + ping() end
local function endChain(why)
	if chain then LR.last = why end
	chain = nil
end

-- 4) DESCUBRIMIENTO: remote, módulo de animaciones y balón -----------------------------------------
local function bfs(start, test, cap)
	local q, h, n = { start }, 1, 0
	while q[h] do
		local o = q[h]
		h = h + 1
		local ok, kids = pcall(o.GetChildren, o)
		if ok then
			for _, c in ipairs(kids) do
				n = n + 1
				if n > cap then return nil end
				if test(c) then return c end
				q[#q + 1] = c
			end
		end
		if h % 300 == 0 then task.wait() end
	end
	return nil
end
local function isDribble(o, strict)
	if not (o:IsA("RemoteEvent") or o:IsA("RemoteFunction")) then return false end
	if not string.find(string.lower(o.Name), "dribble", 1, true) then return false end
	return (not strict) or string.find(string.lower(o:GetFullName()), "ball", 1, true) ~= nil
end
local function isAnims(o)
	if o:IsA("ModuleScript") and o.Name == "Animations" then
		local ok, t = pcall(require, o)
		if ok and type(t) == "table" and type(t.Dribbles) == "table" then
			dribbles = t.Dribbles
			return true
		end
	end
	return false
end
local function discover()
	if busy or dead then return end
	busy = true
	task.spawn(function()
		guard("descubrir", function()
			for _ = 1, 6 do
				if dead then return end
				if not (remote and remote.Parent) then
					remote = bfs(RS, function(o) return isDribble(o, true) end, 25000)
						or bfs(RS, function(o) return isDribble(o, false) end, 25000)
					rparent = remote and remote.Parent or nil
				end
				if not dribbles then bfs(RS, isAnims, 25000) end
				if remote and dribbles then return end
				task.wait(3)
			end
		end)
		busy = false
	end)
end
local ballC, ballAt = nil, -1e9
local function ball()
	if ballC and ballC.Parent then return ballC end
	local now = os.clock()
	if now - ballAt < 1 then return nil end
	ballAt = now
	local f = workspace:FindFirstChild("Football") or workspace:FindFirstChild("Football", true)
	ballC = f and (f:IsA("BasePart") and f or f:FindFirstChild("Hitbox") or f:FindFirstChildWhichIsA("BasePart", true)) or nil
	return ballC
end

-- 5) PERSONAJE Y EVENTOS --------------------------------------------------------------------------
local function hasBall()
	if not (hbCache and hbCache.Parent) then
		local v = char and char:FindFirstChild("Values")
		hbCache = v and v:FindFirstChild("HasBall") or nil
	end
	return hbCache ~= nil and hbCache.Value == true
end
local function alive()
	return char ~= nil and hum ~= nil and root ~= nil and hum.Parent ~= nil and root.Parent ~= nil and hum.Health > 0
end
local function badState()
	if hum.PlatformStand then return true end
	local s = hum:GetState()
	return s == Enum.HumanoidStateType.Dead or s == Enum.HumanoidStateType.Ragdoll
		or s == Enum.HumanoidStateType.FallingDown
end
local function onEvent(k, name, cls, p, v)
	if dead or state[k] == v then return end
	state[k] = v
	if not meta[k] then meta[k] = { name = name, cls = cls, p = p } end
	local now = os.clock()
	if v then
		onAt[k] = now
		if chain and k == flagKey() then chain.nextOK = 0 end -- el servidor aceptó: ya se puede re-disparar al caer
	elseif onAt[k] then
		local d = now - onAt[k]
		dur[k] = d
		if k == flagKey() then LR.natural = LR.natural and (LR.natural + d) / 2 or d end
	end
end
local function watchValue(v)
	if not v:IsA("BoolValue") then return end
	local k = "V:" .. v.Name
	state[k] = v.Value
	meta[k] = { name = v.Name, p = 3 }
	ckeep(v.Changed:Connect(function(val) onEvent(k, v.Name, nil, 3, val == true) end))
end
local function watch(c)
	ckeep(c.AttributeChanged:Connect(function(n)
		local val = c:GetAttribute(n)
		if type(val) == "boolean" then onEvent("A:" .. n, n, nil, 2, val) end
	end))
	ckeep(c.DescendantAdded:Connect(function(d)
		onEvent("I:" .. d.ClassName .. ":" .. d.Name, d.Name, d.ClassName, 1, true)
	end))
	ckeep(c.DescendantRemoving:Connect(function(d)
		onEvent("I:" .. d.ClassName .. ":" .. d.Name, d.Name, d.ClassName, 1, false)
	end))
	task.spawn(function()
		local vf = c:WaitForChild("Values", 10)
		if not vf or dead or char ~= c then return end
		for _, v in ipairs(vf:GetChildren()) do watchValue(v) end
		ckeep(vf.ChildAdded:Connect(watchValue))
	end)
end
local function bindChar(c)
	sweep(ctrash)
	endChain("reaparición")
	char, root, hum, hbCache = nil, nil, nil, nil
	tracks, state, onAt, dur, meta = {}, {}, {}, {}, {}
	local r = c:WaitForChild("HumanoidRootPart", 10)
	local h = c:WaitForChild("Humanoid", 10)
	if dead or not (r and h) or L.Character ~= c then return end
	char, root, hum = c, r, h
	watch(c)
end

-- 6) APRENDIZAJE: qué cambia tras un dribble y cuánto dura ----------------------------------------
local SKIPN = { hasball = true, isinenemybox = true, goalie = true, sliding = true, stamina = true }
local SKIPC = { Sound = true, Animation = true, Weld = true, WeldConstraint = true, Motor6D = true,
	Attachment = true, Accessory = true, Decal = true, Texture = true }
local function skip(k)
	local m = meta[k]
	return m == nil or SKIPN[string.lower(m.name)] == true or (m.cls ~= nil and SKIPC[m.cls] == true)
end
local function learn(r)
	local lim = r.t + waitTime()
	for k, at in pairs(onAt) do
		if at >= r.t - 0.02 and at <= lim and not skip(k) then
			LR.hits[k] = (LR.hits[k] or 0) + 1
			LR.lat[k] = at - r.t
		end
	end
	if not S.flag then
		local best, bs
		for k, h in pairs(LR.hits) do
			local m = meta[k]
			local sc = h * 100 + (m and m.p or 0) * 10 - (LR.lat[k] or 1)
			if not bs or sc > bs then best, bs = k, sc end
		end
		LR.flag = best
	end
	local f = flagKey()
	if f and not LR.natural and dur[f] then LR.natural = dur[f] end
end
local function evaluate(r) -- ¿el servidor aceptó este disparo? (el estado se encendió justo después)
	local f = flagKey()
	if not f or r.wasOn then return end
	local at = onAt[f]
	if at ~= nil and at >= r.t - 0.02 and at <= r.t + waitTime() then
		LR.acc = LR.acc + 1
		if LR.lastAcc then LR.cdMax = math.min(LR.cdMax or 1e9, r.t - LR.lastAcc) end
		LR.lastAcc = r.t
		if chain then chain.miss = 0 end
	else
		LR.rej = LR.rej + 1
		local c = chain
		if c then
			c.miss = c.miss + 1
			c.gap = math.min(c.gap * 1.8 + 0.1, 4)
			c.nextOK = math.max(c.nextOK, r.t + c.gap)
			if c.miss >= 3 then
				LR.blockedUntil = os.clock() + 20
				endChain("el servidor rechaza el encadenado")
			end
		end
	end
end
local function noteFire(t0, mine)
	local f = flagKey()
	local r = { t = t0, mine = mine, wasOn = f ~= nil and state[f] == true }
	LR.fires = LR.fires + 1
	task.delay(waitTime() + 0.02, function()
		if dead then return end
		guard("aprender", learn, r)
		guard("evaluar", evaluate, r)
	end)
	return r
end

-- 7) DISPARO Y CADENA -----------------------------------------------------------------------------
local function fireNow()
	if not (remote and remote.Parent) then
		discover() -- re-descubrimiento si el remote desapareció o aún no se encontró
		return nil
	end
	local t0 = os.clock()
	selfFiring = true
	local ok = guard("disparo", function()
		if remote:IsA("RemoteFunction") then
			task.spawn(guard, "invoke", function() remote:InvokeServer() end)
		else
			remote:FireServer()
		end
	end)
	selfFiring = false
	if not ok then return nil end
	return noteFire(t0, true)
end
local function startChain(r)
	if chain or not S.chain or S.extend <= 0 then return end
	if LR.blockedUntil and os.clock() < LR.blockedUntil then return end
	if not flagKey() and not S.blind then return end
	chain = { deadline = r.t + (LR.natural or 0.8) + S.extend + ping(), nextOK = r.t + waitTime(), gap = 0.15, miss = 0 }
end
local function chainStep(now)
	local c = chain
	if not c then return end
	if not S.chain then return endChain("desactivada") end
	if now >= c.deadline then return endChain("completada") end
	if not alive() or badState() then return endChain("personaje no apto") end
	if hasBall() then
		c.lost = nil
	else
		c.lost = c.lost or now
		if now - c.lost > 0.35 then return endChain("sin balón") end
		return
	end
	local f = flagKey()
	if f then
		if state[f] == true or now < c.nextOK then return end
	elseif now < c.nextOK then
		return
	end
	if fireNow() then
		c.nextOK = now + (f and math.max(c.gap, waitTime()) or S.blindGap)
	end
end

-- 8) ESPÍA DEL REMOTE (hook de __namecall) ---------------------------------------------------------
local function onManual(t0, sig)
	if dead then return end
	LR.sig = sig
	local r = noteFire(t0, false)
	if S.manual and S.chain then
		if chain then
			chain.deadline = math.max(chain.deadline, t0 + (LR.natural or 0.8) + S.extend + ping())
		else
			startChain(r)
		end
	end
end
-- Corre dentro del hook: sin métodos de Instance (pisarían el namecall); lo pesado va a task.defer
local function spy(self, m, ...)
	if selfFiring then return end
	if self == remote then
		local sig = {}
		for i = 1, select("#", ...) do sig[i] = typeof((select(i, ...))) end
		task.defer(onManual, os.clock(), table.concat(sig, ","))
	elseif remote and rparent and self.Parent == rparent then
		local ln = string.lower(self.Name)
		for _, w in ipairs(S.cancelOn) do
			if string.find(ln, w, 1, true) then
				if chain then
					LR.last = "cancelada por " .. self.Name
					chain = nil
				end
				break
			end
		end
	end
end
local function hookFn(self, m, ...) guard("espia", spy, self, m, ...) end
local HK = ENV.__ADHook
if not (type(HK) == "table" and HK.dm == game) then
	HK = nil
	if hookmetamethod and newcclosure and getnamecallmethod then
		local h = { dm = game }
		local ok = guard("hook", function()
			local old
			old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
				local f = h.fn
				if f then
					local m = getnamecallmethod()
					if m == "FireServer" or m == "InvokeServer" then f(self, m, ...) end
				end
				return old(self, ...)
			end))
		end)
		if ok then
			HK = h
			ENV.__ADHook = h
		end
	end
end
if HK then HK.fn = hookFn end

-- 9) DETECCIÓN DE BARRIDAS Y DRIBBLE AUTOMÁTICO ----------------------------------------------------
local function enemy(p)
	return p ~= L and L.Team ~= nil and p.Team ~= nil and L.Team ~= p.Team
end
local function sliding(p)
	local c = p.Character
	if not c then return false end
	local vals = c:FindFirstChild("Values")
	local sv = vals and vals:FindFirstChild("Sliding")
	if sv and sv.Value then return true end
	local h = c:FindFirstChildOfClass("Humanoid")
	return h ~= nil and h.MoveDirection.Magnitude > 0 and h.WalkSpeed == 0
end
local function closest(r) -- distancia, tiempo al punto de mayor aproximación y distancia de paso
	local o = r.Position - root.Position
	local d = o.Magnitude
	local v = r.AssemblyLinearVelocity - root.AssemblyLinearVelocity
	local vv = v:Dot(v)
	if vv < 1 then return d, math.huge, d end
	local t = -o:Dot(v) / vv
	if t < 0 then return d, math.huge, d end
	return d, t, (o + v * t).Magnitude
end
local function playAnim(d)
	if not (dribbles and hum) then return end
	local st = L:FindFirstChild("PlayerStats")
	local sv = st and st:FindFirstChild("Style")
	local style = sv and sv.Value
	local id = style and dribbles[style]
	if type(id) ~= "string" then return end
	local t = tracks[style]
	if not t then
		local a = Instance.new("Animation")
		a.AnimationId = id
		t = (hum:FindFirstChildOfClass("Animator") or hum):LoadAnimation(a)
		tracks[style] = t
	end
	if t.IsPlaying then t:Stop(0) end
	t.Priority = Enum.AnimationPriority.Action
	t:Play(0)
	t:AdjustSpeed(math.clamp(1 + (10 - d) / 10, 1, 2))
end
local function placeBall()
	local b = ball()
	if not b then return end
	b.AssemblyLinearVelocity = Vector3.new()
	b.AssemblyAngularVelocity = Vector3.new()
	b.CFrame = root.CFrame * CFrame.new(0, -2.5, 0)
end
local function dribble(d)
	local r = fireNow()
	if not r then return end
	guard("animacion", playAnim, d) -- la animación solo se reproduce aquí, nunca en los re-disparos
	guard("balon", placeBall)
	startChain(r)
end
local function scan(now)
	if not S.Enabled or chain or now - lastAuto < S.cooldown then return end
	if not alive() or badState() or not hasBall() then return end
	local w = S.window
	if LR.natural then w = math.min(w, math.max(LR.natural * 0.75, 0.15)) end
	w = w + ping()
	local bestD, bestS
	for _, p in ipairs(Players:GetPlayers()) do
		if enemy(p) and sliding(p) then
			local c = p.Character
			local r = c and c:FindFirstChild("HumanoidRootPart")
			if r then
				local d, t, m = closest(r)
				if d < S.range and (not S.approach or (m <= S.hit and (t <= w or d <= S.near))) then
					local sc = math.min(t, 9) + d * 0.001
					if not bestS or sc < bestS then bestD, bestS = d, sc end
				end
			end
		end
	end
	if bestD then
		lastAuto = now
		dribble(bestD)
	end
end
local acc, uiAcc = 0, 0
local function onBeat(dt)
	local now = os.clock()
	chainStep(now)
	acc = acc + dt
	if acc >= 0.03 then
		acc = 0
		scan(now)
	end
	uiAcc = uiAcc + dt
	if uiAcc >= 0.25 then
		uiAcc = 0
		if refresh then refresh() end
	end
end

-- 10) DIAGNÓSTICO ---------------------------------------------------------------------------------
local function verdict()
	if not remote then return "remote inexistente: el juego lo renombró, relanza para re-descubrir" end
	if LR.fires == 0 then return "sin datos: dribblea o pulsa Calibrar" end
	if not flagKey() then
		if LR.sig and LR.sig ~= "" then
			return "tu dribble manual envía argumentos (" .. LR.sig .. "): forma de args distinta a la del script"
		end
		return "ningún estado visible cambió tras el dribble: el servidor lo rechaza o no lo expone (prueba blind = true)"
	end
	if LR.blockedUntil and os.clock() < LR.blockedUntil then return "el servidor no encadena: cooldown mayor que el efecto" end
	if LR.rej > 0 and LR.acc == 0 then return "el servidor rechaza todos los disparos" end
	return "ok"
end
local function report()
	local function f2(x) return x and string.format("%.2fs", x) or "?" end
	local lines = {
		"[AutoDribble] informe",
		"remote: " .. (remote and remote:GetFullName() or "NO ENCONTRADO")
			.. " | hook: " .. ((HK and HK.fn) and "activo" or "no disponible"),
		"firma de tus dribbles: " .. (LR.sig and ("(" .. LR.sig .. ")") or "sin muestra"),
		"estado: " .. tostring(flagKey() or "sin aprender") .. " | dura " .. f2(LR.natural),
		string.format("disparos %d | aceptados %d | rechazados %d | cooldown <= %s", LR.fires, LR.acc, LR.rej, f2(LR.cdMax)),
	}
	local keys = {}
	for k in pairs(LR.hits) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return LR.hits[a] > LR.hits[b] end)
	for i = 1, math.min(#keys, 6) do
		local k = keys[i]
		lines[#lines + 1] = string.format("  candidato %s x%d lat %s dur %s", k, LR.hits[k], f2(LR.lat[k]), f2(dur[k]))
	end
	lines[#lines + 1] = "última cadena: " .. tostring(LR.last or "-")
	lines[#lines + 1] = "veredicto: " .. verdict()
	local text = table.concat(lines, "\n")
	print(text)
	if setclipboard then guard("portapapeles", setclipboard, text) end
	return text
end
local function calibrate() -- un dribble de prueba (con balón) para aprender el estado y su duración
	if not alive() then
		LR.last = "calibrar: sin personaje"
		return
	end
	if not hasBall() then
		LR.last = "calibrar: necesitas el balón"
		return
	end
	LR.last = fireNow() and "calibrando… espera ~2 s" or "calibrar: remote no disponible"
end
local function statusText()
	local f = flagKey()
	local l1
	if not remote then
		l1 = "Buscando remote…"
	elseif f then
		l1 = f .. " · " .. (LR.natural and string.format("%.2fs", LR.natural) or "?")
	else
		l1 = "Aprendiendo: dribblea o pulsa Calibrar"
	end
	return l1 .. "\n" .. (chain and "Cadena activa" or (LR.last or (LR.last or "Listo"))
    end

-- 11) INTERFAZ ------------------------------------------------------------------------------------
local COL = {
	bg = Color3.fromRGB(14, 16, 26), card = Color3.fromRGB(30, 33, 48), txt = Color3.fromRGB(235, 238, 248),
	mut = Color3.fromRGB(140, 146, 170), acc = Color3.fromRGB(60, 120, 255), off = Color3.fromRGB(58, 62, 84),
}
local W, HEAD, BODY = 236, 30, 180
local function mk(cls, props, parent)
	local o = Instance.new(cls)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local function round(o, r)
	mk("UICorner", { CornerRadius = UDim.new(0, r) }, o)
	return o
end
local gui = keep(mk("ScreenGui", { Name = "BLRAutoDribble", ResetOnSpawn = false, DisplayOrder = 40 }))
local panel = round(mk("Frame", {
	Size = UDim2.fromOffset(W, S.collapsed and HEAD or HEAD + BODY), Position = UDim2.new(0, 12, 0.5, -90),
	BackgroundColor3 = COL.bg, BorderSizePixel = 0, Active = true, ClipsDescendants = true }, gui), 12)
mk("UIStroke", { Color = COL.acc, Thickness = 1.5, Transparency = 0.4 }, panel)
local head = mk("Frame", { Size = UDim2.new(1, 0, 0, HEAD), BackgroundTransparency = 1, Active = true }, panel)
mk("TextLabel", { Text = "Auto Dribble", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = COL.txt,
	TextXAlignment = Enum.TextXAlignment.Left, BackgroundTransparency = 1,
	Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -80, 1, 0) }, head)
local body = mk("Frame", { Position = UDim2.fromOffset(0, HEAD), Size = UDim2.new(1, 0, 0, BODY),
	BackgroundTransparency = 1, Visible = not S.collapsed }, panel)

local function hbtn(text, x, cb)
	local b = round(mk("TextButton", { Text = text, Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = COL.mut,
		BackgroundColor3 = COL.card, Size = UDim2.fromOffset(26, 22), Position = UDim2.new(1, x, 0, 4) }, head), 6)
	keep(b.Activated:Connect(cb))
	return b
end
local colBtn
local function applyCollapse()
	body.Visible = not S.collapsed
	panel.Size = UDim2.fromOffset(W, S.collapsed and HEAD or HEAD + BODY)
	colBtn.Text = S.collapsed and "+" or "–"
end
colBtn = hbtn("–", -64, function()
	S.collapsed = not S.collapsed
	applyCollapse()
	saveCfg()
end)
hbtn("✕", -34, function() unload() end)
applyCollapse()

local function drag(handle, target) -- arrastrar con dedo o ratón
	local on, s0, p0 = false, nil, nil
	keep(handle.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			on, s0, p0 = true, i.Position, target.Position
			local cn
			cn = i.Changed:Connect(function()
				if i.UserInputState == Enum.UserInputState.End then
					cn:Disconnect()
					on = false
				end
			end)
		end
	end))
	keep(UIS.InputChanged:Connect(function(i)
		if on and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - s0
			target.Position = UDim2.new(p0.X.Scale, p0.X.Offset + d.X, p0.Y.Scale, p0.Y.Offset + d.Y)
		end
	end))
end
drag(head, panel)

local paints = {}
local function card(y)
	return round(mk("Frame", { Size = UDim2.new(1, -12, 0, 28), Position = UDim2.fromOffset(6, y),
		BackgroundColor3 = COL.card, BorderSizePixel = 0 }, body), 8)
end
local function rowLabel(parent, w)
	return mk("TextLabel", { Text = "", Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = COL.txt,
		TextXAlignment = Enum.TextXAlignment.Left, BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, w, 1, 0) }, parent)
end
local function toggleRow(y, text, key)
	local r = card(y)
	rowLabel(r, -64).Text = text
	local sw = round(mk("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.fromOffset(38, 18),
		Position = UDim2.new(1, -46, 0.5, -9), BackgroundColor3 = COL.off }, r), 9)
	local knob = round(mk("Frame", { Size = UDim2.fromOffset(14, 14), BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0 }, sw), 7)
	paints[#paints + 1] = function()
		sw.BackgroundColor3 = S[key] and COL.acc or COL.off
		knob.Position = UDim2.fromOffset(S[key] and 22 or 2, 2)
	end
	keep(sw.Activated:Connect(function()
		S[key] = not S[key]
		saveCfg()
		refresh()
	end))
end
toggleRow(4, "Auto Dribble", "Enabled")
toggleRow(36, "Extender efecto", "chain")

local stepRow = card(68)
local stepLbl = rowLabel(stepRow, -80)
local function stepBtn(text, x, delta)
	local b = round(mk("TextButton", { Text = text, Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = COL.mut,
		BackgroundColor3 = COL.card, Size = UDim2.fromOffset(26, 22), Position = UDim2.new(1, x, 0, 4) }, head), 6)
	keep(b.Activated:Connect(cb))
	return b
end
local colBtn
local function applyCollapse()
	body.Visible = not S.collapsed
	panel.Size = UDim2.fromOffset(W, S.collapsed and HEAD or HEAD + BODY)
	colBtn.Text = S.collapsed and "+" or "–"
end
colBtn = hbtn("–", -64, function()
	S.collapsed = not S.collapsed
	applyCollapse()
	saveCfg()
end)
hbtn("✕", -34, function() unload() end)
applyCollapse()

local function drag(handle, target) -- arrastrar con dedo o ratón
	local on, s0, p0 = false, nil, nil
	keep(handle.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			on, s0, p0 = true, i.Position, target.Position
			local cn
			cn = i.Changed:Connect(function()
				if i.UserInputState == Enum.UserInputState.End then
					cn:Disconnect()
					on = false
				end
			end)
		end
	end))
	keep(UIS.InputChanged:Connect(function(i)
		if on and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - s0
			target.Position = UDim2.new(p0.X.Scale, p0.X.Offset + d.X, p0.Y.Scale, p0.Y.Offset + d.Y)
		end
	end))
end
drag(head, panel)

local paints = {}
local function card(y)
	return round(mk("Frame", { Size = UDim2.new(1, -12, 0, 28), Position = UDim2.fromOffset(6, y),
		BackgroundColor3 = COL.card, BorderSizePixel = 0 }, body), 8)
end
local function rowLabel(parent, w)
	return mk("TextLabel", { Text = "", Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = COL.txt,
		TextXAlignment = Enum.TextXAlignment.Left, BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, w, 1, 0) }, parent)
end
local function toggleRow(y, text, key)
	local r = card(y)
	rowLabel(r, -64).Text = text
	local sw = round(mk("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.fromOffset(38, 18),
		Position = UDim2.new(1, -46, 0.5, -9), BackgroundColor3 = COL.off }, r), 9)
	local knob = round(mk("Frame", { Size = UDim2.fromOffset(14, 14), BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0 }, sw), 7)
	paints[#paints + 1] = function()
		sw.BackgroundColor3 = S[key] and COL.acc or COL.off
		knob.Position = UDim2.fromOffset(S[key] and 22 or 2, 2)
	end
	keep(sw.Activated:Connect(function()
		S[key] = not S[key]
		saveCfg()
		refresh()
	end))
end
toggleRow(4, "Auto Dribble", "Enabled")
toggleRow(36, "Extender efecto", "chain")

local stepRow = card(68)
local stepLbl = rowLabel(stepRow, -80)
local function stepBtn(text, x, delta)
	local b = round(mk("TextButton", { Text = text, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = COL.txt,
		BackgroundColor3 = COL.off, Size = UDim2.fromOffset(28, 20), Position = UDim2.new(1, x, 0.5, -10) }, stepRow), 6)
	keep(b.Activated:Connect(function()
		S.extend = math.clamp(S.extend + delta, 0, 5)
		saveCfg()
		refresh()
	end))
end
stepBtn("-", -68, -0.5)
stepBtn("+", -36, 0.5)

local function actBtn(pos, text, cb)
	local b = round(mk("TextButton", { Text = text, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = COL.txt,
		BackgroundColor3 = COL.card, Size = UDim2.new(0.5, -9, 0, 28), Position = pos }, body), 8)
	keep(b.Activated:Connect(cb))
end
actBtn(UDim2.new(0, 6, 0, 100), "Calibrar", calibrate)
actBtn(UDim2.new(0.5, 3, 0, 100), "Informe", report)
local status = mk("TextLabel", { Text = "", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = COL.mut,
	TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
	BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 134), Size = UDim2.new(1, -24, 0, 42) }, body)

refresh = function()
	for _, p in ipairs(paints) do p() end
	stepLbl.Text = string.format("Extra: %.1f s", S.extend)
	local t = statusText()
	if status.Text ~= t then status.Text = t end
end

keep(UIS.InputBegan:Connect(function(i, gp)
	if gp then return end
	if i.KeyCode == S.key then
		S.Enabled = not S.Enabled
		saveCfg()
		refresh()
	elseif i.KeyCode == S.panelKey then
		gui.Enabled = not gui.Enabled
	end
end))

local okp = guard("gui", function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not okp or not gui.Parent then gui.Parent = L:WaitForChild("PlayerGui", 10) end

-- 12) DESCARGA Y ARRANQUE -------------------------------------------------------------------------
unload = function()
	if dead then return end
	dead = true
	chain = nil
	if HK and HK.fn == hookFn then HK.fn = nil end -- el hook queda inerte (paso directo) sin pisar hooks de otros scripts
	sweep(ctrash)
	for _, t in pairs(tracks) do guard("limpieza", function() t:Stop() end) end
	sweep(trash)
	print("[AutoDribble] descargado")
end
S.unload, S.stop, S.report, S.calibrate = unload, unload, report, calibrate

keep(RunService.Heartbeat:Connect(function(dt) guard("latido", onBeat, dt) end))
keep(L.CharacterAdded:Connect(function(c) task.spawn(bindChar, c) end))
if L.Character then task.spawn(bindChar, L.Character) end
discover()
refresh()
print("[AutoDribble] listo · F7 on/off · F9 panel · AutoDribbleSettings.report()")
            
