-- =====================================================================
-- Roxy Companion  v2.0  (anime / Roblox skin look)
-- Ejecuta en tu executor. Uso:
--   getgenv().RoxyConfig = { Scale = 0.85, Hair = Color3.fromRGB(...) , ... }
-- =====================================================================
local Players      = game:GetService("Players")
local RunService   = game:GetService("RunService")
local Workspace    = game:GetService("Workspace")
local HttpService  = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
local env         = getgenv()

if env.RoxyCompanion then pcall(env.RoxyCompanion.Destroy) end

local Cfg = env.RoxyConfig or {}
local SC       = Cfg.Scale  or 0.85
local OFFSET   = Cfg.Offset or Vector3.new(3.4, 0, 3.0)
local COL = {
    Skin     = Cfg.Skin     or Color3.fromRGB(252, 229, 215),
    Hair     = Cfg.Hair     or Color3.fromRGB(112, 190, 245),   -- azul más brillante
    HairDark = Cfg.HairDark or Color3.fromRGB( 62, 132, 200),
    Eye      = Cfg.Eye      or Color3.fromRGB( 60, 155, 245),
    EyeDark  = Cfg.EyeDark  or Color3.fromRGB( 24,  60, 140),
    Cloak    = Cfg.Cloak    or Color3.fromRGB(112,  74,  48),
    Dress    = Cfg.Dress    or Color3.fromRGB(250, 248, 244),
    Skirt    = Cfg.Skirt    or Color3.fromRGB( 34,  32,  44),
    Blue     = Cfg.Trim     or Color3.fromRGB( 84, 152, 228),
    Boot     = Cfg.Boot     or Color3.fromRGB(242, 242, 246),
    Hat      = Cfg.Hat      or Color3.fromRGB( 38,  34,  48),
    Wood     = Color3.fromRGB(128, 86, 52),
    Gold     = Color3.fromRGB(226, 184, 92),
    Water    = Cfg.Water    or Color3.fromRGB( 96, 186, 255),
    Blush    = Color3.fromRGB(255, 150, 160),
    Lip      = Color3.fromRGB(214, 120, 126),
    White    = Color3.fromRGB(255, 255, 255),
}

local V3, CF, ANG, PI = Vector3.new, CFrame.new, CFrame.Angles, math.pi
local NSK = NumberSequenceKeypoint
local HIDE = CF(0, -5000, 0)
local K2 = SC * 2

local model = Instance.new("Model")
model.Name  = HttpService:GenerateGUID(false)
local parts, cfs, count = {}, {}, 0

-- =====================================================================
--  Helpers
-- =====================================================================
local function mk(class, size, color, material, kind, trans)
    local p = Instance.new(class)
    p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Massless =
        true, false, false, false, true
    p.Color    = color
    p.Material = material or Enum.Material.SmoothPlastic
    p.Transparency = trans or 0
    if kind == "C" then
        p.Shape = Enum.PartType.Cylinder
    elseif kind == "E" then
        local m = Instance.new("SpecialMesh")
        m.MeshType = Enum.MeshType.Sphere
        m.Parent = p
    end
    p.Size = size * SC
    p.CastShadow = math.max(size.X, size.Y, size.Z) * SC > 0.9
    p.Parent = model
    count += 1
    parts[count] = p
    cfs[count]   = HIDE
    return count, p
end

-- FIX: safe lookAt (evita error si dir||up)
local function between(idx, a, b, up)
    local d = b - a
    if d.Magnitude < 1e-4 then cfs[idx] = CF(a); return end
    local u = up or V3(0, 1, 0)
    if math.abs(d.Unit:Dot(u.Unit)) > 0.999 then
        u = math.abs(d.Unit.Y) > 0.9 and V3(0, 0, 1) or V3(0, 1, 0)
    end
    cfs[idx] = CFrame.lookAt((a + b) * 0.5, b, u)
end

local function angDiff(a, b) return ((a - b + PI) % (2 * PI)) - PI end
local function smooth(x)
    x = math.clamp(x, 0, 1); return x * x * (3 - 2 * x)
end

local function solve(pts, rests, sp, kf, dt, fresh)
    for i = 1, #rests do
        local r = rests[i]
        local p = fresh and r or pts[i]:Lerp(r, 1 - math.exp(-dt * kf(i)))
        local d = p - pts[i - 1]
        if d.Magnitude < 1e-4 then d = r - pts[i - 1] end
        pts[i] = pts[i - 1] + d.Unit * sp
    end
end

local function ik(S, Tg, l1, l2, pole)
    local v   = Tg - S
    local dir = v.Magnitude > 1e-4 and v.Unit or V3(0, -1, 0)
    local d   = math.clamp(v.Magnitude, 0.05, l1 + l2 - 0.01)
    local a   = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
    local h   = math.sqrt(math.max(l1 * l1 - a * a, 0))
    local pv  = pole - dir * pole:Dot(dir)
    pv        = pv.Magnitude > 1e-4 and pv.Unit or V3(0, 0, 1)
    return S + dir * a + pv * h
end

-- =====================================================================
--  Legs
-- =====================================================================
local legs = {}
for _, s in ipairs({1, -1}) do
    local l = {side = s}
    l.th  = mk("Part", V3(0.62, 0.98, 0.64), COL.Boot, Enum.Material.SmoothPlastic, "E")
    l.sh  = mk("Part", V3(0.56, 1.00, 0.58), COL.Boot, nil, "E")
    l.ft  = mk("Part", V3(0.58, 0.34, 0.95), COL.Boot, nil, "E")
    l.bd  = mk("Part", V3(0.10, 0.68, 0.68), COL.Blue, nil, "C")
    legs[#legs + 1] = l
end

-- =====================================================================
--  Torso  (material Fabric para ropa)
-- =====================================================================
local tor = {}
tor.waist  = mk("Part", V3(0.95, 0.70, 0.72), COL.Dress, Enum.Material.Fabric, "E")
tor.chest  = mk("Part", V3(1.20, 1.25, 0.88), COL.Dress, Enum.Material.Fabric, "E")
tor.skirt  = mk("Part", V3(1.60, 0.80, 1.45), COL.Skirt, Enum.Material.Fabric, "E")
tor.hem    = mk("Part", V3(0.10, 1.52, 1.40), COL.Dress, Enum.Material.Fabric, "C")
tor.trim   = mk("Part", V3(0.06, 1.62, 1.52), COL.Blue,  Enum.Material.SmoothPlastic, "C")
tor.neck   = mk("Part", V3(0.50, 0.55, 0.50), COL.Skin,  nil, "E")
tor.bowK   = mk("Part", V3(0.16, 0.16, 0.12), COL.Blue,  nil, "E")
tor.bowL   = mk("Part", V3(0.34, 0.20, 0.10), COL.Blue,  nil, "E")
tor.bowR   = mk("Part", V3(0.34, 0.20, 0.10), COL.Blue,  nil, "E")
tor.mantle = mk("Part", V3(1.95, 0.85, 1.45), COL.Cloak, Enum.Material.Fabric, "E")

-- =====================================================================
--  Arms
-- =====================================================================
local arms = {}
for si = 1, 2 do
    local a = {}
    a.up = mk("Part", V3(0.64, 0.64, 1.00), COL.Cloak, Enum.Material.Fabric, "E")
    a.lo = mk("Part", V3(0.76, 0.76, 1.00), COL.Cloak, Enum.Material.Fabric, "E")
    a.hd = mk("Part", V3(0.36, 0.36, 0.36), COL.Skin,  nil, "E")
    arms[si] = a
end

-- =====================================================================
--  Head  (proporciones + ojos anime)
-- =====================================================================
local hd = {}
hd.head = mk("Part", V3(1.85, 1.72, 1.78), COL.Skin, nil, "E")
hd.cap  = mk("Part", V3(2.05, 1.86, 1.96), COL.Hair, Enum.Material.SmoothPlastic, "E")
hd.back = mk("Part", V3(1.85, 1.72, 1.00), COL.Hair, nil, "E")

local bx = {-0.78, -0.39, 0, 0.39, 0.78}
local by = { 0.50,  0.60, 0.64, 0.60, 0.50}
local bz = {-0.50, -0.60,-0.64,-0.60,-0.50}
hd.bang = {}
for k = 1, 5 do
    hd.bang[k] = mk("Part", V3(0.55, 0.66, 0.32), COL.Hair, nil, "E")
end

hd.mid, hd.side, hd.ear, hd.tie = {}, {}, {}, {}
hd.scl, hd.iris, hd.pup, hd.glint, hd.glint2,
    hd.lid, hd.lash, hd.brow, hd.blush = {}, {}, {}, {}, {}, {}, {}, {}, {}

for si = 1, 2 do
    hd.mid[si]   = mk("Part", V3(0.16, 0.85, 0.18), COL.HairDark, nil, "E")
    hd.side[si]  = mk("Part", V3(0.36, 1.60, 0.40), COL.Hair,     nil, "E")  -- más largo
    hd.ear[si]   = mk("Part", V3(0.20, 0.34, 0.20), COL.Skin,     nil, "E")
    hd.tie[si]   = mk("Part", V3(0.30, 0.30, 0.30), COL.Blue,     nil, "E")

    -- Ojos anime (más grandes)
    hd.scl[si]   = mk("Part", V3(0.48, 0.62, 0.16), COL.White, nil, "E")
    hd.iris[si]  = mk("Part", V3(0.40, 0.54, 0.13), COL.Eye,    nil, "E")
    hd.pup[si]   = mk("Part", V3(0.20, 0.30, 0.07), COL.EyeDark,nil, "E")
    hd.glint[si] = mk("Part", V3(0.15, 0.15, 0.06), COL.White, Enum.Material.Neon, "E")
    hd.glint2[si]= mk("Part", V3(0.08, 0.08, 0.06), COL.White, Enum.Material.Neon, "E")
    hd.lid[si]   = mk("Part", V3(0.50, 0.44, 0.20), COL.Skin,     nil, "E")
    hd.lash[si]  = mk("Part", V3(0.52, 0.09, 0.20), COL.EyeDark,  nil, "E")
    hd.brow[si]  = mk("Part", V3(0.38, 0.055,0.10), COL.EyeDark,  nil, "E")
    hd.blush[si] = mk("Part", V3(0.38, 0.20, 0.08), COL.Blush,    nil, "E", 0.35)
end
hd.mouth = mk("Part", V3(0.20, 0.07, 0.08), COL.Lip, nil, "E")

-- =====================================================================
--  Hat
-- =====================================================================
local hat = {tip = {}}
hat.brim = mk("Part", V3(0.10, 2.90, 2.90), COL.Hat, nil, "C")
hat.band = mk("Part", V3(0.14, 1.82, 1.82), COL.Blue, nil, "C")
hat.c1   = mk("Part", V3(1.75, 1.10, 1.75), COL.Hat, nil, "E")
hat.c2   = mk("Part", V3(1.30, 0.95, 1.30), COL.Hat, nil, "E")
hat.c3   = mk("Part", V3(0.95, 0.80, 0.95), COL.Hat, nil, "E")

local TP_N, TP_SP = 3, 0.42
local tipW = {0.72, 0.52, 0.36}
for i = 1, TP_N do
    hat.tip[i] = mk("Part", V3(tipW[i], tipW[i], TP_SP * 1.9), COL.Hat, nil, "E")
end

-- =====================================================================
--  Braids
-- =====================================================================
local BR_N, BR_SP = 6, 0.34
local braids = {}
for si = 1, 2 do
    local b = {seg = {}}
    for i = 1, BR_N do
        local w = i % 2 == 1 and 0.40 or 0.34
        b.seg[i] = mk("Part", V3(w, w * 0.95, BR_SP * 1.9),
            i % 2 == 1 and COL.Hair or COL.HairDark, nil, "E")
    end
    b.tie  = mk("Part", V3(0.28, 0.28, 0.28), COL.Blue, nil, "E")
    b.tuft = mk("Part", V3(0.30, 0.30, 0.46), COL.Hair, nil, "E")
    braids[si] = b
end

-- =====================================================================
--  Cloak
-- =====================================================================
local CL_N, CL_SP = 3, 0.62
local cloakBase = {{-0.95, 0.15}, {-0.5, 0.45}, {0, 0.55}, {0.5, 0.45}, {0.95, 0.15}}
local cloak = {}
for k = 1, 5 do
    cloak[k] = {}
    for i = 1, CL_N do
        cloak[k][i] = mk("Part", V3(0.30, 0.85, CL_SP * 1.9),
            COL.Cloak, Enum.Material.Fabric, "E")
    end
end

-- =====================================================================
--  Staff
-- =====================================================================
local stf = {}
stf.shaft = mk("Part", V3(4.30, 0.15, 0.15), COL.Wood, nil, "C")
stf.ring  = mk("Part", V3(0.08, 0.62, 0.62), COL.Gold, nil, "C")
stf.cup   = mk("Part", V3(0.42, 0.44, 0.44), COL.Gold, nil, "C")
stf.gem   = mk("Part", V3(0.50, 0.66, 0.50), COL.Water, Enum.Material.Neon, "E", 0.15)

local orb  = mk("Part", V3(1, 1, 1), COL.Water,               Enum.Material.Glass, "E", 0.4)
parts[orb].Reflectance = 0.1
local core = mk("Part", V3(1, 1, 1), Color3.fromRGB(210,240,255), Enum.Material.Neon, "E", 0.5)

-- =====================================================================
--  Particles & light
-- =====================================================================
local gemPart = parts[stf.gem]
local auraEm  = Instance.new("ParticleEmitter")
auraEm.Texture         = "rbxasset://textures/particles/sparkles_main.dds"
auraEm.Color           = ColorSequence.new(COL.White, COL.Water)
auraEm.LightEmission   = 1
auraEm.Size            = NumberSequence.new({NSK.new(0, 0.14 * K2), NSK.new(1, 0)})
auraEm.Lifetime        = NumberRange.new(1.1, 1.8)
auraEm.Speed           = NumberRange.new(0.4 * K2, 1.2 * K2)
auraEm.SpreadAngle     = Vector2.new(180, 180)
auraEm.Acceleration    = V3(0, 0.6, 0)
auraEm.Rate            = 7
auraEm.Parent          = gemPart

local light        = Instance.new("PointLight")
light.Color        = COL.Water
light.Range        = 10
light.Brightness   = 0.9
light.Parent       = gemPart

local orbEm = Instance.new("ParticleEmitter")
orbEm.Texture       = "rbxasset://textures/particles/sparkles_main.dds"
orbEm.Color         = ColorSequence.new(Color3.fromRGB(220,245,255), COL.Water)
orbEm.LightEmission = 0.8
orbEm.Size          = NumberSequence.new({NSK.new(0, 0.3 * K2), NSK.new(1, 0)})
orbEm.Lifetime      = NumberRange.new(0.5, 0.9)
orbEm.Speed         = NumberRange.new(3 * K2, 7 * K2)
orbEm.SpreadAngle   = Vector2.new(180, 180)
orbEm.Drag          = 1.5
orbEm.Rate          = 0
orbEm.Parent        = parts[orb]

-- Sparkles ligeros alrededor de la cabeza (bonito)
if not Cfg.NoSparkles then
    local headEm = Instance.new("ParticleEmitter")
    headEm.Texture       = "rbxasset://textures/particles/sparkles_main.dds"
    headEm.Color         = ColorSequence.new(COL.White, COL.Hair)
    headEm.LightEmission = 0.7
    headEm.Size          = NumberSequence.new({NSK.new(0, 0.08 * K2), NSK.new(1, 0)})
    headEm.Lifetime      = NumberRange.new(0.8, 1.4)
    headEm.Speed         = NumberRange.new(0.2 * K2, 0.6 * K2)
    headEm.SpreadAngle   = Vector2.new(180, 180)
    headEm.Rate          = 2
    headEm.Parent        = parts[hd.head]
end

-- Outline estilo anime
if not Cfg.NoOutline then
    local hl = Instance.new("Highlight")
    hl.FillColor           = Color3.fromRGB(15, 15, 25)
    hl.FillTransparency    = 1
    hl.OutlineColor        = Color3.fromRGB(15, 15, 25)
    hl.OutlineTransparency = 0.35
    hl.DepthMode           = Enum.HighlightDepthMode.Occluded
    hl.Adornee             = model
    hl.Parent              = model
end

-- =====================================================================
--  Camera parent (con re-parent seguro)
-- =====================================================================
model.Parent = Workspace.CurrentCamera
local camConn = Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    model.Parent = Workspace.CurrentCamera
end)

-- =====================================================================
--  Ground raycast
-- =====================================================================
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
local function ground(x, z, refY)
    local r = Workspace:Raycast(V3(x, refY + 8, z), V3(0, -70, 0), rp)
    return r and r.Position.Y
end

-- =====================================================================
--  Pose helpers
-- =====================================================================
local sides = {1, -1}

local function poseLegs(B, phase, sf)
    for _, l in ipairs(legs) do
        local ph = phase + (l.side == 1 and 0 or PI)
        local a  = math.sin(ph) * 0.55 * sf
        local kb = math.max(0, math.cos(ph)) * 0.8 * sf
        local hip  = B * CF(l.side * 0.36 * SC, 1.78 * SC, 0) * ANG(a, 0, 0)
        cfs[l.th]  = hip * CF(0, -0.44 * SC, 0)
        cfs[l.bd]  = hip * CF(0, -0.10 * SC, 0) * ANG(0, 0, PI / 2)
        local knee = hip * CF(0, -0.86 * SC, 0) * ANG(-kb, 0, 0)
        cfs[l.sh]  = knee * CF(0, -0.45 * SC, 0)
        local foot = knee * CF(0, -0.88 * SC, 0) * ANG(-a + kb, 0, 0)
        cfs[l.ft]  = foot * CF(0, 0.12 * SC, -0.15 * SC)
    end
end

local function poseHead(HC, cover, cast)
    local function h(x, y, z) return HC * CF(x * SC, y * SC, z * SC) end

    cfs[hd.head] = h(0, 0, 0)
    cfs[hd.cap]  = h(0, 0.25, 0.14)
    cfs[hd.back] = h(0, -0.12, 0.74)
    for k = 1, 5 do
        cfs[hd.bang[k]] = h(bx[k], by[k], bz[k]) * ANG(0.3, 0, bx[k] * 0.35)
    end

    for si, s in ipairs(sides) do
        cfs[hd.mid[si]]  = h(s * 0.17,  0.12, -0.72) * ANG(0.1, 0, -s * 0.08)
        cfs[hd.side[si]] = h(s * 0.92, -0.45, -0.20) * ANG(0, 0, s * 0.10)
        cfs[hd.ear[si]]  = h(s * 0.93, -0.10,  0.05)
        cfs[hd.tie[si]]  = h(s * 0.66, -0.50,  0.62)

        local ef = h(s * 0.44, -0.02, -0.72) * ANG(0, -s * 0.20, 0)
        cfs[hd.scl[si]]    = ef
        cfs[hd.iris[si]]   = ef * CF(0, 0, -0.05 * SC)
        cfs[hd.pup[si]]    = ef * CF(0, -0.02 * SC, -0.085 * SC)
        cfs[hd.glint[si]]  = ef * CF( s * 0.09 * SC,  0.15 * SC, -0.11 * SC)
        cfs[hd.glint2[si]] = ef * CF(-s * 0.09 * SC, -0.13 * SC, -0.11 * SC)

        local lower = 0.23 - cover * 0.5
        cfs[hd.lid[si]]  = ef * CF(0, (lower + 0.22) * SC, -0.05 * SC)
        cfs[hd.lash[si]] = ef * CF(0, (lower + 0.02) * SC, -0.05 * SC)
        cfs[hd.brow[si]] = h(s * 0.44, 0.36, -0.70) * ANG(0, -s * 0.2, s * 0.10)
        cfs[hd.blush[si]]= h(s * 0.56,-0.30, -0.60) * ANG(0, -s * 0.5, 0)
    end

    parts[hd.mouth].Size = V3(0.20 - 0.05 * cast, 0.07 + 0.10 * cast, 0.08) * SC
    cfs[hd.mouth] = h(0, -0.50, -0.71)
end

-- =====================================================================
--  State
-- =====================================================================
local t = 0
local phase = 0
local pos, vel = nil, Vector3.zero
local yaw, ay, hyaw, hpitch = 0, 0, 0, 0
local casting, castStart, burstDone, castAt = false, 0, false, 6
local nextBlink, blinkStart = 3, -10
local rcChar
local braidPts  = {{}, {}}
local cloakPts  = {{}, {}, {}, {}, {}}
local tipPts    = {}
local orbRate   = 0

-- =====================================================================
--  Main step
-- =====================================================================
local function step(dt)
    dt = math.min(dt, 0.05)
    local char = LocalPlayer.Character
    local hrp  = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end

    if char ~= rcChar then
        rcChar = char
        rp.FilterDescendantsInstances = {char, model}
    end
    t += dt

    local look = hrp.CFrame.LookVector
    local hy0  = math.atan2(-look.X, -look.Z)
    local fresh = false

    if not pos then
        ay, yaw = hy0, hy0
        local tp0 = hrp.Position + ANG(0, ay, 0) * OFFSET
        local gy0 = ground(tp0.X, tp0.Z, hrp.Position.Y)
        pos   = V3(tp0.X, gy0 or hrp.Position.Y - 3, tp0.Z)
        fresh = true
    end

    ay += angDiff(hy0, ay) * (1 - math.exp(-dt * 2.5))
    local tp  = hrp.Position + ANG(0, ay, 0) * OFFSET
    local to  = V3(tp.X - pos.X, 0, tp.Z - pos.Z)
    local dist = to.Magnitude

    if dist > 55 or math.abs(hrp.Position.Y - 3 - pos.Y) > 40 then
        local gy1 = ground(tp.X, tp.Z, hrp.Position.Y)
        pos   = V3(tp.X, gy1 or hrp.Position.Y - 3, tp.Z)
        vel   = Vector3.zero
        fresh = true
        to    = V3(0, 0, 0)
        dist  = 0
    end

    local pv   = hrp.AssemblyLinearVelocity
    local pspd = V3(pv.X, 0, pv.Z).Magnitude
    local maxSp = math.max(14, pspd * 1.2 + 6)
    local desired = dist > 0.9 and to.Unit * math.min(maxSp, dist * 3.4) or Vector3.zero
    vel = vel:Lerp(desired, 1 - math.exp(-dt * 8))
    local sp = vel.Magnitude

    local np = pos + vel * dt
    local gy = ground(np.X, np.Z, pos.Y)
    if gy then
        np = V3(np.X, pos.Y + (gy - pos.Y) * (1 - math.exp(-dt * 16)), np.Z)
    end
    pos = np

    local moving = sp > 1.2
    local toP    = hrp.Position - pos
    local fd     = moving and vel or V3(toP.X, 0, toP.Z)
    if fd.Magnitude > 0.05 then
        local dy = math.atan2(-fd.X, -fd.Z)
        yaw += angDiff(dy, yaw) * (1 - math.exp(-dt * (moving and 9 or 4)))
    end
    local sf = math.clamp(sp / 9, 0, 1)
    phase += dt * sp * 0.8

    -- Cast
    if not casting and t >= castAt and sp < 4 then
        casting   = true
        castStart = t
        burstDone = false
    end
    local p = 0
    if casting then
        p = (t - castStart) / 3.0
        if p >= 1 then
            casting = false
            castAt  = t + math.random(7, 12)
            p = 0
        end
    end
    local lift = 0
    if casting then
        lift = math.min(smooth(p / 0.2), smooth((1 - p) / 0.15))
    end

    -- Root (con leve sway idle)
    local drop   = 1.74 * (1 - math.cos(0.55 * sf * math.abs(math.sin(phase)))) * SC
    local breath = math.sin(t * 1.8) * 0.02 * SC
    local idleSway = math.sin(t * 1.2) * 0.02 * (1 - sf)
    local B = CF(pos + V3(0, breath - drop, 0))
        * ANG(0, yaw, idleSway)
        * ANG(-0.08 * sf, 0, math.sin(phase) * 0.035 * sf + idleSway * 0.5)
    local right = B.RightVector
    local function rel(x, y, z) return B * CF(x * SC, y * SC, z * SC) end
    local lag = -vel

    poseLegs(B, phase, sf)

    cfs[tor.waist]  = rel(0, 2.05, 0)
    cfs[tor.chest]  = rel(0, 2.52, 0)
    cfs[tor.skirt]  = rel(0, 1.82, 0)
    cfs[tor.hem]    = rel(0, 1.50, 0) * ANG(0, 0, PI / 2)
    cfs[tor.trim]   = rel(0, 1.58, 0) * ANG(0, 0, PI / 2)
    cfs[tor.neck]   = rel(0, 3.00, 0)
    cfs[tor.bowK]   = rel(0, 2.78, -0.47)
    cfs[tor.bowL]   = rel(-0.20, 2.78, -0.47) * ANG(0, 0,  0.35)
    cfs[tor.bowR]   = rel( 0.20, 2.78, -0.47) * ANG(0, 0, -0.35)
    cfs[tor.mantle] = rel(0, 2.95, 0.08)

    -- Staff
    local H = V3(1.0, 2.0, -0.5) + V3(0, 0.05 * math.sin(phase * 2) * sf, -0.12 * math.sin(phase) * sf)
    H = H:Lerp(V3(1.05, 2.7, -0.95), lift)
    local tilt     = 0.06 * sf * math.sin(phase) + lift * 0.45
    local staffCF  = B * CF(H * SC) * ANG(-tilt, 0, -0.04)
    local function st(x, y, z) return staffCF * CF(x * SC, y * SC, z * SC) end
    cfs[stf.shaft] = st(0, 0.28, 0) * ANG(0, 0, PI / 2)
    cfs[stf.ring]  = st(0, 2.30, 0) * ANG(0, 0, PI / 2)
    cfs[stf.cup]   = st(0, 2.50, 0) * ANG(0, 0, PI / 2)
    local gemCF    = st(0, 2.98, 0)
    cfs[stf.gem]   = gemCF
    local cp = gemCF.Position

    -- Arms IK
    local SR = B * (V3( 0.86, 2.8, 0) * SC)
    local WR = staffCF.Position
    local ER = ik(SR, WR, 0.8 * SC, 0.8 * SC,
        B:VectorToWorldSpace(V3(0.8, -0.6, 0.9)))
    between(arms[1].up, SR, ER, right)
    between(arms[1].lo, ER, WR, right)
    cfs[arms[1].hd] = CF(WR)

    local SL = B * (V3(-0.86, 2.8, 0) * SC)
    local aL = math.sin(phase) * 0.6 * sf + lift * 0.9
    local d1 = V3(-0.1, -math.cos(aL), -math.sin(aL)).Unit
    local EL = SL + B:VectorToWorldSpace(d1) * 0.8 * SC
    local bL = 0.3 + math.max(0, math.sin(phase)) * 0.5 * sf + lift * 0.5
    local d2 = V3(-0.06, -math.cos(aL + bL), -math.sin(aL + bL)).Unit
    local WL = EL + B:VectorToWorldSpace(d2) * 0.8 * SC
    between(arms[2].up, SL, EL, right)
    between(arms[2].lo, EL, WL, right)
    cfs[arms[2].hd] = CF(WL)

    -- Blink
    if t >= nextBlink then
        blinkStart = t
        nextBlink  = t + math.random(25, 50) / 10
    end
    local bp = (t - blinkStart) / 0.2
    local blink = (bp >= 0 and bp <= 1) and math.sin(PI * bp) or 0
    local baseCover = 0.42 - 0.30 * lift
    local cover = baseCover + (1 - baseCover) * blink

    -- Head look-at
    local headBase = B * CF(0, 3.62 * SC, 0)
    local hw = headBase.Position
    local tl = hrp.Position + V3(0, 1.5, 0) - hw
    local ld = B:VectorToObjectSpace(tl.Magnitude > 0.1 and tl.Unit or V3(0, 0, -1))
    local lf = moving and 0.35 or 1
    local yawOff   = math.clamp(math.atan2(-ld.X, -ld.Z), -0.9,  0.9)  * lf
    local pitchOff = math.clamp(math.asin(math.clamp(ld.Y, -1, 1)), -0.35, 0.35) * lf
    hyaw   += (yawOff   - hyaw)   * (1 - math.exp(-dt * 5))
    hpitch += (pitchOff - hpitch) * (1 - math.exp(-dt * 5))
    local HC = headBase * ANG(0, hyaw, 0) * ANG(hpitch, 0, 0)
    poseHead(HC, cover, lift)

    -- Hat
    local hatCF = HC * CF(0, 0, 0.05 * SC) * ANG(0.1, 0, 0)
    local function ht(x, y, z) return hatCF * CF(x * SC, y * SC, z * SC) end
    cfs[hat.brim] = ht(0, 0.90, 0) * ANG(0, 0, PI / 2)
    cfs[hat.band] = ht(0, 1.00, 0) * ANG(0, 0, PI / 2)
    cfs[hat.c1]   = ht(0, 1.35, 0)
    cfs[hat.c2]   = ht(0, 1.95, 0.05) * ANG(0.10, 0, 0)
    cfs[hat.c3]   = ht(0, 2.50, 0.12) * ANG(0.20, 0, 0)

    local tipRests = {}
    for i = 1, TP_N do
        tipRests[i] = hatCF * (V3(0, 2.85 + 0.42 * i - 0.02 * i * i, 0.10 * i * i) * SC)
            + lag * 0.03 * i
    end
    tipPts[0] = hatCF * (V3(0, 2.85, 0) * SC)
    solve(tipPts, tipRests, TP_SP * SC, function() return 9 end, dt, fresh)
    for i = 1, TP_N do
        between(hat.tip[i], tipPts[i - 1], tipPts[i], hatCF.RightVector)
    end

    -- Braids
    for si, s in ipairs(sides) do
        local pts  = braidPts[si]
        local base = HC * (V3(s * 0.66, -0.5, 0.62) * SC)
        local rests = {}
        for i = 1, BR_N do
            rests[i] = base + B:VectorToWorldSpace(
                V3(s * 0.06 * i, -0.34 * i, 0.06 * i + 0.3 * (i / BR_N))) * SC
                + lag * 0.035 * i
        end
        pts[0] = base
        solve(pts, rests, BR_SP * SC, function(i) return 9 - i * 0.7 end, dt, fresh)
        local bd = braids[si]
        for i = 1, BR_N do
            between(bd.seg[i], pts[i - 1], pts[i], right)
        end
        cfs[bd.tie] = CF(pts[BR_N])
        local dir = pts[BR_N] - pts[BR_N - 1]
        dir = dir.Magnitude > 1e-4 and dir.Unit or V3(0, -1, 0)
        between(bd.tuft, pts[BR_N], pts[BR_N] + dir * 0.4 * SC, right)
    end

    -- Cloak
    for k = 1, 5 do
        local cb  = cloakBase[k]
        local pts = cloakPts[k]
        local base = B * (V3(cb[1], 2.85, cb[2]) * SC)
        local rests = {}
        for i = 1, CL_N do
            rests[i] = base
                + B:VectorToWorldSpace(V3(cb[1] * 0.12 * i, -CL_SP * i, 0.1 * i)) * SC
                + lag * 0.05 * i
                + right * math.sin(t * 1.5 + cb[1] * 2) * 0.03 * i * SC
        end
        pts[0] = base
        solve(pts, rests, CL_SP * SC, function(i) return 8 - i * 0.8 end, dt, fresh)
        for i = 1, CL_N do
            between(cloak[k][i], pts[i - 1], pts[i], right)
        end
    end

    -- Orb / cast
    local orbOn = casting and p > 0.2 and p < 0.95
    if orbOn then
        local g = smooth((p - 0.2) / 0.35)
        local r = 1.15 * g * SC
        local rise = smooth((p - 0.2) / 0.35) * (r + 0.35 * SC)
        local opos = cp + V3(0, rise, 0)
        if p > 0.75 then
            local q = (p - 0.75) / 0.2
            opos = opos + B.LookVector * (q * 14) + V3(0, -q * q * 1.5, 0)
            r = r * (1 - 0.35 * q)
        end
        local pulse = 1 + math.sin(t * 14) * 0.08
        parts[orb].Size  = V3(r * 2, r * 2, r * 2) * pulse
        parts[core].Size = V3(r * 1.1, r * 1.1, r * 1.1) * pulse
        cfs[orb]  = CF(opos)
        cfs[core] = CF(opos) * ANG(t * 4, t * 3, t * 2)
        orbRate   = 30 * g
    else
        parts[orb].Size  = V3(0.01, 0.01, 0.01)
        parts[core].Size = V3(0.01, 0.01, 0.01)
        cfs[orb]  = HIDE
        cfs[core] = HIDE
        orbRate   = 0
    end
    orbEm.Rate = orbRate

    -- Burst
    if casting and p >= 0.78 and not burstDone then
        burstDone = true
        orbEm:Emit(25)
        auraEm:Emit(20)
    end

    -- Aplicar CFrames
    for i = 1, count do
        parts[i].CFrame = cfs[i]
    end
end

-- =====================================================================
--  Loop + API
-- =====================================================================
local conn = RunService.RenderStepped:Connect(step)

env.RoxyCompanion = {
    Model  = model,
    Parts  = parts,
    Config = Cfg,
    Destroy = function()
        if conn    then conn:Disconnect()    end
        if camConn then camConn:Disconnect() end
        if model   then model:Destroy()      end
        env.RoxyCompanion = nil
    end,
}

return env.RoxyCompanion
