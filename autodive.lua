--!nonstrict
--[[
    ROXY COMPANION v2  ·  compañera chibi estilo anime
    Solo la ves tú (todo es del lado del cliente). Funciona en executor (getgenv)
    o como LocalScript.

    Config opcional ANTES de ejecutar (todo es opcional):
        getgenv().RoxyConfig = {
            Scale     = 0.85,                      -- tamaño
            Offset    = Vector3.new(3.4, 0, 3.0),  -- dónde se para (X = derecha, Z = atrás)
            Outline   = true,                      -- contorno estilo anime
            Hop       = true,                      -- brinca cuando tú brincas
            Sparkles  = true,                      -- brillitos al caminar
            CastEvery = {7, 12},                   -- cada cuántos seg. hace magia / saluda
            Skin = Color3.fromRGB(252, 229, 215), Hair = Color3.fromRGB(92, 170, 228),
            Eye  = Color3.fromRGB(70, 150, 235),  Cloak = Color3.fromRGB(112, 74, 48),
            Trim = Color3.fromRGB(84, 152, 228),  Hat  = Color3.fromRGB(38, 34, 48),
            Water = Color3.fromRGB(96, 186, 255),
        }
    Para quitarla:  getgenv().RoxyCompanion.Destroy()
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G

if env.RoxyCompanion then
    pcall(env.RoxyCompanion.Destroy)
end

local Cfg = env.RoxyConfig or {}
local SC = Cfg.Scale or 0.85
local OFFSET = Cfg.Offset or Vector3.new(3.4, 0, 3.0)
local OUTLINE = Cfg.Outline ~= false
local HOP = Cfg.Hop ~= false
local SPARKLES = Cfg.Sparkles ~= false
local CAST_MIN = (Cfg.CastEvery and Cfg.CastEvery[1]) or 7
local CAST_MAX = (Cfg.CastEvery and Cfg.CastEvery[2]) or 12

local COL = {
    Skin = Cfg.Skin or Color3.fromRGB(252, 229, 215),
    SkinShade = Color3.fromRGB(238, 200, 188),
    Hair = Cfg.Hair or Color3.fromRGB(92, 170, 228),
    HairDark = Color3.fromRGB(62, 132, 200),
    HairLight = Color3.fromRGB(146, 204, 246),
    Eye = Cfg.Eye or Color3.fromRGB(70, 150, 235),
    EyeDark = Color3.fromRGB(30, 74, 160),
    EyeLight = Color3.fromRGB(150, 224, 255),
    Pupil = Color3.fromRGB(16, 30, 84),
    Lash = Color3.fromRGB(30, 34, 86),
    Cloak = Cfg.Cloak or Color3.fromRGB(112, 74, 48),
    Dress = Color3.fromRGB(246, 243, 238),
    Skirt = Color3.fromRGB(34, 32, 44),
    Blue = Cfg.Trim or Color3.fromRGB(84, 152, 228),
    Boot = Color3.fromRGB(242, 242, 246),
    Hat = Cfg.Hat or Color3.fromRGB(38, 34, 48),
    Wood = Color3.fromRGB(128, 86, 52),
    Gold = Color3.fromRGB(226, 184, 92),
    Water = Cfg.Water or Color3.fromRGB(96, 186, 255),
    Blush = Color3.fromRGB(255, 140, 156),
    Lip = Color3.fromRGB(206, 104, 116),
    Mouth = Color3.fromRGB(150, 56, 78),
    White = Color3.fromRGB(255, 255, 255),
    Outline = Cfg.OutlineColor or Color3.fromRGB(34, 26, 62),
}

local V3, CF, ANG, PI = Vector3.new, CFrame.new, CFrame.Angles, math.pi
local NSK = NumberSequenceKeypoint
local HIDE = CF(0, -5000, 0)
local K2 = SC * 2
local sides = {1, -1}

-- ═══════════════ modelo (todas las piezas son anchored, se mueven con BulkMoveTo) ═══════════════
local model = Instance.new("Model")
model.Name = HttpService:GenerateGUID(false)
local body = Instance.new("Model") -- lo que lleva contorno
body.Name = "B"
body.Parent = model
local fx = Instance.new("Folder") -- efectos (sin contorno)
fx.Name = "F"
fx.Parent = model

local parts, cfs, count = {}, {}, 0

-- kind: "E" = elipsoide (por defecto), "C" = cilindro
local function mk(size, color, material, kind, trans, parent)
    local p = Instance.new("Part")
    p.Anchored = true
    p.CanCollide = false
    p.CanQuery = false
    p.CanTouch = false
    p.Massless = true
    p.Color = color
    p.Material = material or Enum.Material.SmoothPlastic
    p.Transparency = trans or 0
    if kind == "C" then
        p.Shape = Enum.PartType.Cylinder
    else
        local m = Instance.new("SpecialMesh")
        m.MeshType = Enum.MeshType.Sphere
        m.Parent = p
    end
    p.Size = V3(math.max(size.X * SC, 0.05), math.max(size.Y * SC, 0.05), math.max(size.Z * SC, 0.05))
    p.CastShadow = math.max(size.X, size.Y, size.Z) * SC > 0.9
    p.Parent = parent or body
    count += 1
    parts[count] = p
    cfs[count] = HIDE
    return count, p
end

local function setSize(idx, v)
    parts[idx].Size = V3(math.max(v.X * SC, 0.05), math.max(v.Y * SC, 0.05), math.max(v.Z * SC, 0.05))
end

local function between(idx, a, b, up)
    if (b - a).Magnitude > 1e-4 then
        cfs[idx] = CFrame.lookAt((a + b) / 2, b, up)
    end
end

local function angDiff(a, b)
    return ((a - b + PI) % (2 * PI)) - PI
end

local function smooth(x)
    x = math.clamp(x, 0, 1)
    return x * x * (3 - 2 * x)
end

-- cadena que sigue a un punto (trenzas, capa, punta del sombrero)
local function solve(pts, rests, sp, kf, dt, fresh)
    for i = 1, #rests do
        local r = rests[i]
        local p = fresh and r or pts[i]:Lerp(r, 1 - math.exp(-dt * kf[i]))
        local d = p - pts[i - 1]
        if d.Magnitude < 1e-4 then
            d = r - pts[i - 1]
        end
        if d.Magnitude < 1e-4 then
            d = V3(0, -1, 0)
        end
        pts[i] = pts[i - 1] + d.Unit * sp
    end
end

-- IK de 2 huesos (brazo)
local function ik(S, Tg, l1, l2, pole)
    local v = Tg - S
    local dir = v.Magnitude > 1e-4 and v.Unit or V3(0, -1, 0)
    local d = math.clamp(v.Magnitude, 0.05, l1 + l2 - 0.01)
    local a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
    local h = math.sqrt(math.max(l1 * l1 - a * a, 0))
    local pv = pole - dir * pole:Dot(dir)
    pv = pv.Magnitude > 1e-4 and pv.Unit or V3(0, 0, 1)
    return S + dir * a + pv * h
end

-- ═══════════════ cuerpo ═══════════════
local legs = {}
for _, s in ipairs(sides) do
    local l = {side = s}
    l.th = mk(V3(0.62, 0.98, 0.64), COL.Boot)
    l.sh = mk(V3(0.56, 1.0, 0.58), COL.Boot)
    l.ft = mk(V3(0.58, 0.34, 0.95), COL.Boot)
    l.bd = mk(V3(0.1, 0.68, 0.68), COL.Blue, nil, "C")
    legs[#legs + 1] = l
end

local tor = {}
tor.waist = mk(V3(0.95, 0.7, 0.72), COL.Dress)
tor.chest = mk(V3(1.2, 1.25, 0.88), COL.Dress)
tor.skirt = mk(V3(1.6, 0.8, 1.45), COL.Skirt)
tor.hem = mk(V3(0.1, 1.52, 1.4), COL.Dress, nil, "C")
tor.trim = mk(V3(0.06, 1.62, 1.52), COL.Blue, nil, "C")
tor.neck = mk(V3(0.5, 0.55, 0.5), COL.Skin)
tor.bowK = mk(V3(0.16, 0.16, 0.12), COL.Blue)
tor.bowL = mk(V3(0.34, 0.2, 0.1), COL.Blue)
tor.bowR = mk(V3(0.34, 0.2, 0.1), COL.Blue)
tor.mantle = mk(V3(1.95, 0.85, 1.45), COL.Cloak)
tor.clasp = mk(V3(0.2, 0.2, 0.1), COL.Gold)

local arms = {}
for si = 1, 2 do
    local a = {}
    a.up = mk(V3(0.64, 0.64, 1.0), COL.Cloak)
    a.lo = mk(V3(0.76, 0.76, 1.0), COL.Cloak)
    a.cuff = mk(V3(0.52, 0.52, 0.26), COL.Dress)
    a.hd = mk(V3(0.36, 0.36, 0.36), COL.Skin)
    arms[si] = a
end

-- ═══════════════ cabeza ═══════════════
-- La cabeza es un elipsoide de semiejes HA, HB, HZ. Todo lo de la cara se pega SOBRE su
-- superficie (con la normal apuntando hacia afuera) para que nada quede enterrado.
local HA, HB, HZ = 0.925, 0.86, 0.89

local function surf(x, y, lift)
    local zz = -HZ * math.sqrt(math.max(1 - (x / HA) ^ 2 - (y / HB) ^ 2, 0.02))
    local n = V3(x / (HA * HA), y / (HB * HB), zz / (HZ * HZ)).Unit
    local p = V3(x, y, zz) + n * (lift or 0)
    return CF(p * SC) * CFrame.lookAt(V3(0, 0, 0), n)
end

local hd = {}
hd.head = mk(V3(1.85, 1.72, 1.78), COL.Skin)
hd.cap = mk(V3(2.0, 1.75, 1.9), COL.Hair)
hd.back = mk(V3(1.75, 1.6, 0.9), COL.Hair)

-- piezas estáticas respecto a la cabeza: {índice, CFrame local}
local statIdx, statCF = {}, {}
local function stat(idx, cf)
    statIdx[#statIdx + 1] = idx
    statCF[#statCF + 1] = cf
end
stat(hd.head, CF(0, 0, 0))
stat(hd.cap, CF(0, 0.25 * SC, 0.14 * SC))
stat(hd.back, CF(0, -0.12 * SC, 0.72 * SC))

-- flequillo
local BANG = {
    {-0.76, 0.40, 0.11, 0.44, 0.72},
    {-0.42, 0.53, 0.12, 0.46, 0.70},
    {0.0, 0.59, 0.12, 0.46, 0.64},
    {0.42, 0.53, 0.12, 0.46, 0.70},
    {0.76, 0.40, 0.11, 0.44, 0.72},
}
for _, b in ipairs(BANG) do
    local idx = mk(V3(b[4], b[5], 0.3), COL.Hair)
    stat(idx, surf(b[1], b[2], b[3]) * ANG(0.25, 0, b[1] * 0.4))
end

hd.mid, hd.side, hd.ear, hd.tie = {}, {}, {}, {}
hd.eye, hd.lash, hd.wing, hd.brow, hd.blush, hd.mL = {}, {}, {}, {}, {}, {}
for si, s in ipairs(sides) do
    hd.mid[si] = mk(V3(0.17, 0.9, 0.2), COL.HairDark)
    stat(hd.mid[si], surf(s * 0.2, 0.17, 0.1) * ANG(0.12, 0, -s * 0.08))
    hd.side[si] = mk(V3(0.34, 1.25, 0.36), COL.Hair)
    stat(hd.side[si], CF(s * 0.92 * SC, -0.3 * SC, -0.2 * SC) * ANG(0, 0, s * 0.1))
    hd.ear[si] = mk(V3(0.2, 0.34, 0.2), COL.Skin)
    stat(hd.ear[si], CF(s * 0.93 * SC, -0.1 * SC, 0.05 * SC))
    hd.tie[si] = mk(V3(0.3, 0.3, 0.3), COL.Blue)
    stat(hd.tie[si], CF(s * 0.66 * SC, -0.5 * SC, 0.62 * SC))
    hd.blush[si] = mk(V3(0.38, 0.19, 0.05), COL.Blush, nil, nil, 0.42)
    stat(hd.blush[si], surf(s * 0.68, -0.33, 0) * ANG(0, 0, s * 0.12))
end
hd.nose = mk(V3(0.09, 0.07, 0.07), COL.SkinShade)
stat(hd.nose, surf(0, -0.29, 0.015))

-- ojos grandes de anime, en capas (de atrás hacia adelante). oz = qué tanto sale de la cara.
-- {ancho, alto, fondo, color, ox, oy, oz, material, cuánto sigue la mirada}
local NEON = Enum.Material.Neon
local EYE_L = {
    {0.66, 0.82, 0.12, COL.Lash, 0, 0.03, -0.01, nil, 0},      -- contorno oscuro del ojo
    {0.56, 0.70, 0.14, COL.White, 0, 0, 0.0, nil, 0},         -- esclerótica
    {0.50, 0.64, 0.10, COL.EyeDark, 0, -0.01, 0.050, nil, 1}, -- iris (borde oscuro)
    {0.45, 0.55, 0.10, COL.Eye, 0, -0.07, 0.068, nil, 1},     -- iris (color)
    {0.34, 0.24, 0.08, COL.EyeLight, 0, -0.20, 0.086, nil, 1},-- brillo inferior (degradado)
    {0.18, 0.32, 0.07, COL.Pupil, 0, -0.03, 0.104, nil, 1},   -- pupila
    {0.17, 0.19, 0.05, COL.White, 0.11, 0.14, 0.124, NEON, 0.3},-- brillo grande
    {0.08, 0.08, 0.04, COL.White, -0.11, -0.17, 0.124, NEON, 0.3},-- brillo chico
}
local FACE = {eye = {}, brow = {}, mouthL = {}}
for si, s in ipairs(sides) do
    FACE.eye[si] = surf(s * 0.47, -0.10, 0)
    FACE.brow[si] = surf(s * 0.50, 0.42, 0.03)
    FACE.mouthL[si] = surf(s * 0.075, -0.53, 0.01)
    hd.eye[si] = {}
    for k, L in ipairs(EYE_L) do
        hd.eye[si][k] = mk(V3(L[1], L[2], L[3]), L[4], L[8])
    end
    hd.lash[si] = mk(V3(0.64, 0.11, 0.16), COL.Lash)
    hd.wing[si] = mk(V3(0.22, 0.07, 0.12), COL.Lash)
    hd.brow[si] = mk(V3(0.38, 0.07, 0.10), COL.EyeDark)
    hd.mL[si] = mk(V3(0.15, 0.05, 0.06), COL.Lip)
end
FACE.mouthO = surf(0, -0.54, 0.01)
hd.mO = mk(V3(0.16, 0.08, 0.07), COL.Mouth)
local eyeO = {-1, -1} -- apertura actual de cada ojo (para solo reescalar cuando cambia)

-- ═══════════════ sombrero ═══════════════
local hat = {tip = {}}
hat.brim = mk(V3(0.1, 2.9, 2.9), COL.Hat, nil, "C")
hat.band = mk(V3(0.14, 1.82, 1.82), COL.Blue, nil, "C")
hat.buckle = mk(V3(0.34, 0.3, 0.1), COL.Gold)
hat.c1 = mk(V3(1.75, 1.1, 1.75), COL.Hat)
hat.c2 = mk(V3(1.3, 0.95, 1.3), COL.Hat)
hat.c3 = mk(V3(0.95, 0.8, 0.95), COL.Hat)
local TP_N, TP_SP = 4, 0.38
local tipW = {0.76, 0.58, 0.42, 0.28}
local KF_TIP = {9, 9, 9, 9}
for i = 1, TP_N do
    hat.tip[i] = mk(V3(tipW[i], tipW[i], TP_SP * 1.9), COL.Hat)
end

-- ═══════════════ trenzas ═══════════════
local BR_N, BR_SP = 6, 0.34
local KF_BR = {}
for i = 1, BR_N do
    KF_BR[i] = 9 - i * 0.7
end
local braids = {}
for si = 1, 2 do
    local b = {seg = {}}
    for i = 1, BR_N do
        local w = i % 2 == 1 and 0.4 or 0.34
        b.seg[i] = mk(V3(w, w * 0.95, BR_SP * 1.9), i % 2 == 1 and COL.Hair or COL.HairDark)
    end
    b.tie = mk(V3(0.28, 0.28, 0.28), COL.Blue)
    b.tuft = mk(V3(0.3, 0.3, 0.46), COL.Hair)
    braids[si] = b
end

-- ═══════════════ capa ═══════════════
local CL_N, CL_SP = 3, 0.62
local KF_CL = {}
for i = 1, CL_N do
    KF_CL[i] = 8 - i * 0.8
end
local cloakBase = {{-0.95, 0.15}, {-0.5, 0.45}, {0, 0.55}, {0.5, 0.45}, {0.95, 0.15}}
local cloak = {}
for k = 1, 5 do
    cloak[k] = {}
    for i = 1, CL_N do
        cloak[k][i] = mk(V3(0.3, 0.85, CL_SP * 1.9), COL.Cloak)
    end
end

-- ═══════════════ bastón y magia (sin contorno) ═══════════════
local stf = {}
stf.shaft = mk(V3(4.3, 0.15, 0.15), COL.Wood, nil, "C")
stf.ring = mk(V3(0.08, 0.62, 0.62), COL.Gold, nil, "C")
stf.cup = mk(V3(0.42, 0.44, 0.44), COL.Gold, nil, "C")
stf.gem = mk(V3(0.5, 0.66, 0.5), COL.Water, NEON, nil, 0.15, fx)

local orb = mk(V3(1, 1, 1), COL.Water, Enum.Material.Glass, nil, 0.4, fx)
parts[orb].Reflectance = 0.1
local core = mk(V3(1, 1, 1), Color3.fromRGB(210, 240, 255), NEON, nil, 0.5, fx)
local trail = mk(V3(0.3, 0.3, 0.3), COL.White, nil, nil, 1, fx)

local gemPart = parts[stf.gem]
local auraEm = Instance.new("ParticleEmitter")
auraEm.Texture = "rbxasset://textures/particles/sparkles_main.dds"
auraEm.Color = ColorSequence.new(COL.White, COL.Water)
auraEm.LightEmission = 1
auraEm.Size = NumberSequence.new({NSK.new(0, 0.14 * K2), NSK.new(1, 0)})
auraEm.Lifetime = NumberRange.new(1.1, 1.8)
auraEm.Speed = NumberRange.new(0.4 * K2, 1.2 * K2)
auraEm.SpreadAngle = Vector2.new(180, 180)
auraEm.Acceleration = V3(0, 0.6, 0)
auraEm.Rate = 7
auraEm.Parent = gemPart

local light = Instance.new("PointLight")
light.Color = COL.Water
light.Range = 10
light.Brightness = 0.9
light.Parent = gemPart

local orbEm = Instance.new("ParticleEmitter")
orbEm.Texture = "rbxasset://textures/particles/sparkles_main.dds"
orbEm.Color = ColorSequence.new(Color3.fromRGB(220, 245, 255), COL.Water)
orbEm.LightEmission = 0.8
orbEm.Size = NumberSequence.new({NSK.new(0, 0.3 * K2), NSK.new(1, 0)})
orbEm.Lifetime = NumberRange.new(0.5, 0.9)
orbEm.Speed = NumberRange.new(3 * K2, 7 * K2)
orbEm.SpreadAngle = Vector2.new(180, 180)
orbEm.Drag = 1.5
orbEm.Rate = 0
orbEm.Parent = parts[orb]

-- brillitos al caminar
local stepEm = Instance.new("ParticleEmitter")
stepEm.Texture = "rbxasset://textures/particles/sparkles_main.dds"
stepEm.Color = ColorSequence.new(COL.White, COL.Water)
stepEm.LightEmission = 1
stepEm.Size = NumberSequence.new({NSK.new(0, 0.2 * K2), NSK.new(1, 0)})
stepEm.Lifetime = NumberRange.new(0.5, 0.9)
stepEm.Speed = NumberRange.new(0.2 * K2, 0.8 * K2)
stepEm.SpreadAngle = Vector2.new(180, 180)
stepEm.Acceleration = V3(0, 1.4, 0)
stepEm.Rate = 0
stepEm.Parent = parts[trail]

-- contorno estilo anime (solo silueta)
if OUTLINE then
    local hl = Instance.new("Highlight")
    hl.Adornee = body
    hl.FillTransparency = 1
    hl.OutlineColor = COL.Outline
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.Occluded
    hl.Parent = model
end

local function attach()
    model.Parent = Workspace.CurrentCamera or Workspace
end
attach()

-- ═══════════════ suelo / colisiones ═══════════════
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
rp.RespectCanCollide = true -- ignora partes sin colisión (triggers, invisibles)
rp.IgnoreWater = true

local function refreshFilter()
    local list = {model}
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl.Character then
            list[#list + 1] = pl.Character
        end
    end
    rp.FilterDescendantsInstances = list
end

local function groundAt(x, z, fromY)
    local r = Workspace:Raycast(V3(x, fromY, z), V3(0, -60, 0), rp)
    return r and r.Position.Y
end

-- ═══════════════ poses ═══════════════
local function poseLegs(B, phase, sf, tuck)
    for _, l in ipairs(legs) do
        local ph = phase + (l.side == 1 and 0 or PI)
        local a = math.sin(ph) * 0.55 * sf + tuck * 0.35
        local kb = math.max(0, math.cos(ph)) * 0.8 * sf + tuck * 0.9
        local hip = B * CF(l.side * 0.36 * SC, 1.78 * SC, 0) * ANG(a, 0, 0)
        cfs[l.th] = hip * CF(0, -0.44 * SC, 0)
        cfs[l.bd] = hip * CF(0, -0.1 * SC, 0) * ANG(0, 0, PI / 2)
        local knee = hip * CF(0, -0.86 * SC, 0) * ANG(-kb, 0, 0)
        cfs[l.sh] = knee * CF(0, -0.45 * SC, 0)
        local foot = knee * CF(0, -0.88 * SC, 0) * ANG(-a + kb, 0, 0)
        cfs[l.ft] = foot * CF(0, 0.12 * SC, -0.15 * SC)
    end
end

-- o: apertura de cada ojo (0.06 cerrado … 1 abierto) · mo: boca abierta · brow: cejas arriba
-- ex, ey: mirada (movimiento chiquito del iris)
local function poseHead(HC, o, mo, brow, ex, ey)
    for n = 1, #statIdx do
        cfs[statIdx[n]] = HC * statCF[n]
    end
    for si, s in ipairs(sides) do
        local op = o[si]
        local eb = HC * FACE.eye[si]
        local lay = hd.eye[si]
        if math.abs(op - eyeO[si]) > 0.003 then
            eyeO[si] = op
            for k, L in ipairs(EYE_L) do
                setSize(lay[k], V3(L[1], L[2] * op, L[3]))
            end
            setSize(hd.lash[si], V3(0.64, 0.11 * (0.55 + 0.45 * op), 0.16))
        end
        for k, L in ipairs(EYE_L) do
            local f = L[9]
            cfs[lay[k]] = eb * CF((L[5] + ex * f) * SC, (L[6] * op + ey * f) * SC, -L[7] * SC)
        end
        cfs[hd.lash[si]] = eb * CF(0, 0.355 * op * SC, -0.13 * SC) * ANG(0, 0, s * 0.1)
        cfs[hd.wing[si]] = eb * CF(s * 0.31 * SC, (0.33 * op + 0.015) * SC, -0.12 * SC) * ANG(0, 0, s * 0.5)
        cfs[hd.brow[si]] = HC * FACE.brow[si] * CF(0, brow * SC, 0) * ANG(0, 0, -s * (0.1 + brow * 0.6))
    end
    if mo < 0.06 then
        for si, s in ipairs(sides) do
            cfs[hd.mL[si]] = HC * FACE.mouthL[si] * ANG(0, 0, s * 0.35)
        end
        cfs[hd.mO] = HIDE
    else
        for si = 1, 2 do
            cfs[hd.mL[si]] = HIDE
        end
        setSize(hd.mO, V3(0.14 + 0.1 * mo, 0.05 + 0.17 * mo, 0.07))
        cfs[hd.mO] = HC * FACE.mouthO
    end
end

-- ═══════════════ estado ═══════════════
local t, phase = 0, 0
local pos, vel = nil, Vector3.zero
local yaw, ay, hyaw, hpitch = 0, 0, 0, 0
local emote, emoteStart, emoteDur, nextEmote = nil, 0, 3, 6
local burstDone, orbWasOn = false, false
local nextBlink, blinkStart = 3, -10
local rcChar, filterT = nil, 0
local braidPts = {{}, {}}
local cloakPts = {{}, {}, {}, {}, {}}
local tipPts = {}
local hopY, hopV, wasJump = 0, 0, false
local eyeX, eyeY, eyeTX, eyeTY, nextGlance = 0, 0, 0, 0, 2
local roll = 0

local function step(dt)
    dt = math.min(dt, 0.05)
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return
    end
    t += dt
    if char ~= rcChar or t - filterT > 3 then
        rcChar = char
        filterT = t
        refreshFilter()
    end

    local hp = hrp.Position
    local look = hrp.CFrame.LookVector
    local hy0 = math.atan2(-look.X, -look.Z)
    local feetY = hp.Y - 3
    local fresh = false
    if not pos then
        ay, yaw = hy0, hy0
        local tp0 = hp + ANG(0, ay, 0) * OFFSET
        pos = V3(tp0.X, groundAt(tp0.X, tp0.Z, hp.Y) or feetY, tp0.Z)
        fresh = true
    end

    -- ── a dónde debe ir ──
    ay += angDiff(hy0, ay) * (1 - math.exp(-dt * 2.2))
    local tp = hp + ANG(0, ay, 0) * OFFSET
    local flat = V3(tp.X - hp.X, 0, tp.Z - hp.Z)
    if flat.Magnitude > 0.5 then
        -- si hay una pared entre tú y ese punto, se queda más cerca de ti
        local hit = Workspace:Raycast(hp, flat, rp)
        if hit then
            tp = hp + flat.Unit * math.max(hit.Distance - 1.6, 1.2)
        end
    end
    local to = V3(tp.X - pos.X, 0, tp.Z - pos.Z)
    local dist = to.Magnitude
    if dist > 55 or math.abs(feetY - pos.Y) > 40 then
        -- teletransporte / caída al vacío: reaparece a tu lado
        pos = V3(tp.X, groundAt(tp.X, tp.Z, hp.Y) or feetY, tp.Z)
        vel = Vector3.zero
        fresh = true
        to, dist = Vector3.zero, 0
    end

    -- ── movimiento ──
    local pv = hrp.AssemblyLinearVelocity
    local pspd = V3(pv.X, 0, pv.Z).Magnitude
    local maxSp = math.max(14, pspd * 1.2 + 6)
    local desired = dist > 0.9 and to.Unit * math.min(maxSp, dist * 3.2) or Vector3.zero
    vel = vel:Lerp(desired, 1 - math.exp(-dt * 7))
    local sp = vel.Magnitude
    local np = pos + vel * dt
    local gy = groundAt(np.X, np.Z, math.max(pos.Y + 3.5, hp.Y)) -- el rayo sale desde poco arriba (no atravie
    np = V3(np.X, pos.Y + ((gy or feetY) - pos.Y) * (1 - math.exp(-dt * 16)), np.Z)
    pos = np

    local moving = sp > 1.2
    local toP = hp - pos
    local fd = moving and vel or V3(toP.X, 0, toP.Z)
    if fd.Magnitude > 0.05 then
        local dy = math.atan2(-fd.X, -fd.Z)
        yaw += angDiff(dy, yaw) * (1 - math.exp(-dt * (moving and 9 or 4)))
    end
    local sf = math.clamp(sp / 9, 0, 1)
    phase = (phase + dt * sp * 0.8) % (2 * PI)

    -- ── brinquito cuando tú brincas ──
    local hum = char:FindFirstChildOfClass("Humanoid")
    local jumping = hum ~= nil and hum:GetState() == Enum.HumanoidStateType.Jumping
    if HOP and jumping and not wasJump and hopY <= 0 then
        hopV = 15
    end
    wasJump = jumping
    if hopV ~= 0 or hopY > 0 then
        hopV -= 70 * dt
        hopY += hopV * dt
        if hopY <= 0 then
            hopY, hopV = 0, 0
        end
    end
    local air = math.clamp(hopY / 1.0, 0, 1)

    -- ── emotes: magia con el bastón o saludo ──
    if not emote and t >= nextEmote and sp < 4 then
        emote = math.random() < 0.65 and "cast" or "wave"
        emoteStart = t
        emoteDur = emote == "cast" and 3.0 or 2.4
        burstDone = false
    end
    local p = 0
    if emote then
        p = (t - emoteStart) / emoteDur
        if p >= 1 or sp > 6 then
            emote = nil
            nextEmote = t + CAST_MIN + math.random() * math.max(CAST_MAX - CAST_MIN, 0)
            p = 0
        end
    end
    local isCast, isWave = emote == "cast", emote == "wave"
    local lift = isCast and math.min(smooth(p / 0.2), smooth((1 - p) / 0.15)) or 0
    local wv = isWave and math.min(smooth(p / 0.15), smooth((1 - p) / 0.15)) or 0
    local lift2 = math.max(lift, air * 0.6)

    -- ── base del cuerpo ──
    local drop = 1.74 * (1 - math.cos(0.55 * sf * math.abs(math.sin(phase)))) * SC
    local breath = math.sin(t * 1.8) * 0.02 * SC
    local B = CF(pos + V3(0, breath - drop + hopY, 0)) * ANG(0, yaw, 0) * ANG(-0.08 * sf, 0, math.sin(phase) * 0.035 * sf)
    local right = B.RightVector
    local function rel(x, y, z)
        return B * CF(x * SC, y * SC, z * SC)
    end
    local lag = -vel

    poseLegs(B, phase, sf, air)

    cfs[tor.waist] = rel(0, 2.05, 0)
    cfs[tor.chest] = rel(0, 2.52, 0)
    cfs[tor.skirt] = rel(0, 1.82, 0) * ANG(math.sin(phase) * 0.05 * sf, 0, math.sin(phase + 1.2) * 0.04 * sf)
    cfs[tor.hem] = rel(0, 1.5, 0) * ANG(0, 0, PI / 2)
    cfs[tor.trim] = rel(0, 1.58, 0) * ANG(0, 0, PI / 2)
    cfs[tor.neck] = rel(0, 3.0, 0)
    cfs[tor.bowK] = rel(0, 2.78, -0.47)
    cfs[tor.bowL] = rel(-0.2, 2.78, -0.47) * ANG(0, 0, 0.35)
    cfs[tor.bowR] = rel(0.2, 2.78, -0.47) * ANG(0, 0, -0.35)
    cfs[tor.mantle] = rel(0, 2.95, 0.08)
    cfs[tor.clasp] = rel(0, 2.56, -0.5)

    -- ── bastón (mano derecha) ──
    local H = V3(1.0, 2.0, -0.5) + V3(0, 0.05 * math.sin(phase * 2) * sf, -0.12 * math.sin(phase) * sf)
    H = H:Lerp(V3(1.05, 2.7, -0.95), lift2)
    local tilt = 0.06 * sf * math.sin(phase) + lift2 * 0.45
    local staffCF = B * CF(H * SC) * ANG(-tilt, 0, -0.04)
    local function st(x, y, z)
        return staffCF * CF(x * SC, y * SC, z * SC)
    end
    cfs[stf.shaft] = st(0, 0.28, 0) * ANG(0, 0, PI / 2)
    cfs[stf.ring] = st(0, 2.3, 0) * ANG(0, 0, PI / 2)
    cfs[stf.cup] = st(0, 2.5, 0) * ANG(0, 0, PI / 2)
    local gemCF = st(0, 2.98, 0)
    cfs[stf.gem] = gemCF
    local cp = gemCF.Position

    local SR = B * (V3(0.86, 2.8, 0) * SC)
    local WR = staffCF.Position
    local ER = ik(SR, WR, 0.8 * SC, 0.8 * SC, B:VectorToWorldSpace(V3(0.8, -0.6, 0.9)))
    between(arms[1].up, SR, ER, right)
    between(arms[1].lo, ER, WR, right)
    cfs[arms[1].hd] = CF(WR)
    local fr = (WR - ER)
    fr = fr.Magnitude > 1e-4 and fr.Unit or V3(0, -1, 0)
    between(arms[1].cuff, WR - fr * 0.22 * SC, WR - fr * 0.02 * SC, right)

    -- ── mano izquierda (camina / levanta / saluda) ──
    local SL = B * (V3(-0.86, 2.8, 0) * SC)
    local aL = math.sin(phase) * 0.6 * sf + lift2 * 0.9
    local d1 = V3(-0.1, -math.cos(aL), -math.sin(aL)).Unit
    local bL = 0.3 + math.max(0, math.sin(phase)) * 0.5 * sf + lift2 * 0.5
    local d2 = V3(-0.06, -math.cos(aL + bL), -math.sin(aL + bL)).Unit
    if wv > 0 then
        local w = math.sin(t * 11) * 0.4
        d1 = d1:Lerp(V3(-0.76, 0.5, -0.25).Unit, wv).Unit
        d2 = d2:Lerp(V3(-0.25 + w, 0.95, -0.12).Unit, wv).Unit
    end
    local EL = SL + B:VectorToWorldSpace(d1) * 0.8 * SC
    local WL = EL + B:VectorToWorldSpace(d2) * 0.8 * SC
    between(arms[2].up, SL, EL, right)
    between(arms[2].lo, EL, WL, right)
    cfs[arms[2].hd] = CF(WL)
    local fl = B:VectorToWorldSpace(d2)
    between(arms[2].cuff, WL - fl * 0.22 * SC, WL - fl * 0.02 * SC, right)

    -- ── cara: parpadeo, ojitos, boca ──
    if t >= nextBlink then
        blinkStart = t
        nextBlink = t + 2.5 + math.random() * 2.5
    end
    local bp = (t - blinkStart) / 0.2
    local blink = (bp >= 0 and bp <= 1) and math.sin(PI * bp) or 0
    local openAmt = 1 - wv * 0.3
    local o1 = math.max(0.06, openAmt * (1 - blink))
    local o2 = o1
    if isWave and p > 0.2 and p < 0.85 then
        o2 = math.max(0.06, o1 * (1 - 0.95 * wv)) -- guiño mientras saluda
    end

    if t >= nextGlance then
        nextGlance = t + 1.2 + math.random() * 2.5
        eyeTX = (math.random() - 0.5) * 0.04
        eyeTY = (math.random() - 0.5) * 0.04
    end
    local gy2 = lift * 0.03 + eyeTY
    eyeX += (eyeTX - eyeX) * (1 - math.exp(-dt * 8))
    eyeY += (gy2 - eyeY) * (1 - math.exp(-dt * 8))

    local headBase = B * CF(0, 3.62 * SC, 0)
    local hw = headBase.Position
    local tl = hp + V3(0, 1.5, 0) - hw
    local ld = B:VectorToObjectSpace(tl.Magnitude > 0.1 and tl.Unit or V3(0, 0, -1))
    local lf = moving and 0.35 or 1
    local yawOff = math.clamp(math.atan2(-ld.X, -ld.Z), -0.9, 0.9) * lf
    local pitchOff = math.clamp(math.asin(math.clamp(ld.Y, -1, 1)), -0.35, 0.35) * lf
    hyaw += (yawOff - hyaw) * (1 - math.exp(-dt * 5))
    hpitch += (pitchOff - hpitch) * (1 - math.exp(-dt * 5))
    -- cabecita ladeada cuando está quieta (más al saludar)
    local rollT = (1 - sf) * (0.05 * math.sin(t * 0.9) + 0.03) + wv * 0.1
    roll += (rollT - roll) * (1 - math.exp(-dt * 4))
    local HC = headBase * ANG(0, hyaw, 0) * ANG(hpitch, 0, 0) * ANG(0, 0, roll)
    local mouthOpen = math.max(lift * 0.9, wv * 0.45)
    poseHead(HC, {o1, o2}, mouthOpen, lift * 0.07 + wv * 0.03 + air * 0.04, eyeX, eyeY)

    -- ── sombrero ──
    local hatCF = HC * CF(0, 0, 0.05 * SC) * ANG(0.1, 0, 0)
    local function ht(x, y, z)
        return hatCF * CF(x * SC, y * SC, z * SC)
    end
    cfs[hat.brim] = ht(0, 0.9, 0) * ANG(0, 0, PI / 2)
    cfs[hat.band] = ht(0, 1.0, 0) * ANG(0, 0, PI / 2)
    cfs[hat.buckle] = ht(0, 1.0, -0.93)
    cfs[hat.c1] = ht(0, 1.35, 0)
    cfs[hat.c2] = ht(0, 1.95, 0.05) * ANG(0.1, 0, 0)
    cfs[hat.c3] = ht(0, 2.5, 0.12) * ANG(0.2, 0, 0)
    local tipRests = {}
    for i = 1, TP_N do
        tipRests[i] = hatCF * (V3(0, 2.85 + 0.4 * i - 0.02 * i * i, 0.1 * i * i) * SC) + lag * 0.03 * i
    end
    tipPts[0] = hatCF * (V3(0, 2.85, 0) * SC)
    solve(tipPts, tipRests, TP_SP * SC, KF_TIP, dt, fresh)
    for i = 1, TP_N do
        between(hat.tip[i], tipPts[i - 1], tipPts[i], hatCF.RightVector)
    end

    -- ── trenzas ──
    for si, s in ipairs(sides) do
        local pts = braidPts[si]
        local base = HC * (V3(s * 0.66, -0.5, 0.62) * SC)
        local rests = {}
        for i = 1, BR_N do
            rests[i] = base + B:VectorToWorldSpace(V3(s * 0.06 * i, -0.34 * i, 0.06 * i + 0.3 * (i / BR_N))) * SC + lag * 0.035 * i
        end
        pts[0] = base
        solve(pts, rests, BR_SP * SC, KF_BR, dt, fresh)
        local bd = braids[si]
        for i = 1, BR_N do
            between(bd.seg[i], pts[i - 1], pts[i], right)
        end
        cfs[bd.tie] = CF(pts[BR_N])
        local dir = pts[BR_N] - pts[BR_N - 1]
        dir = dir.Magnitude > 1e-4 and dir.Unit or V3(0, -1, 0)
        between(bd.tuft, pts[BR_N], pts[BR_N] + dir * 0.4 * SC, right)
    end

    -- ── capa ──
    for k = 1, 5 do
        local cb = cloakBase[k]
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
        solve(pts, rests, CL_SP * SC, KF_CL, dt, fresh)
        for i = 1, CL_N do
            between(cloak[k][i], pts[i - 1], pts[i], right)
        end
    end

    -- ── magia: bola de agua que crece y sale disparada ──
    local orbOn = isCast and p > 0.2 and p < 0.95
    if orbOn then
        local g = smooth((p - 0.2) / 0.35)
        local r = 1.15 * g * SC
        local opos = cp + V3(0, r + 0.35 * SC, 0)
        local flying = p > 0.75
        if flying then
            local q = (p - 0.75) / 0.2
            opos = opos + B.LookVector * (q * 14) + V3(0, -q * q * 1.5, 0)
            r = r * (1 - 0.35 * q)
            if not burstDone then
                burstDone = true
                orbEm:Emit(18)
            end
        end
        orbEm.Rate = flying and 70 or 0
        parts[orb].Size = V3(math.max(r * 2, 0.06), math.max(r * 2, 0.06), math.max(r * 2, 0.06))
        parts[core].Size = V3(math.max(r * 1.1, 0.06), math.max(r * 1.1, 0.06), math.max(r * 1.1, 0.06))
        cfs[orb] = CF(opos)
        cfs[core] = CF(opos)
    else
        if orbWasOn then
            orbEm.Rate = 0
            orbEm:Emit(26) -- salpicadura al terminar (antes de esconder la bola)
        end
        cfs[orb] = HIDE
        cfs[core] = HIDE
    end
    orbWasOn = orbOn
    light.Brightness = 0.9 + lift * 1.3
    auraEm.Rate = 7 + 28 * lift

    -- brillitos al caminar
    cfs[trail] = CF(pos + V3(0, 0.3, 0))
    stepEm.Rate = SPARKLES and (14 * sf) or 0

    Workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

-- ═══════════════ arranque / limpieza ═══════════════
local conns = {}
local errs = 0
local Companion = {Model = model}

local function Destroy()
    for i = #conns, 1, -1 do
        conns[i]:Disconnect()
        conns[i] = nil
    end
    model:Destroy()
    if env.RoxyCompanion == Companion then
        env.RoxyCompanion = nil
    end
end
Companion.Destroy = Destroy

conns[#conns + 1] = Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(attach)
conns[#conns + 1] = RunService.RenderStepped:Connect(function(dt)
    local ok, err = pcall(step, dt)
    if ok then
        errs = 0
    else
        errs += 1
        if errs == 1 then
            warn("[Roxy] " .. tostring(err))
        end
        if errs >= 30 then
            Destroy()
        end
    end
end)

env.RoxyCompanion = Companion
