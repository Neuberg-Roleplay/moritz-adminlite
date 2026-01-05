Config = {}

-- Wie oft Player-Blips geupdated werden (ms)
Config.BlipRefreshMs = 5000

-- Noclip Speed Stufen
Config.NoclipSpeeds = {
    [1] = 0.1,   -- ganz langsam
    [2] = 3.5,   -- normal
    [3] = 7.5,   -- schnell
    [4] = 14.0,  -- ultraschnell
}

-- ============================================================
-- PERMISSION: ESX GROUP
-- ============================================================
Config.ESXGroups = {
    mod        = { level = 1, name = 'Mod' },
    admin      = { level = 2, name = 'Admin' },
    superadmin = { level = 3, name = 'Superadmin' },
}

-- ============================================================
-- GHOSTMODE (OneSync Routing Bucket)
-- Beim Ghostmode wird der Admin in einen eigenen Bucket gepackt:
-- bucket = GhostBucketBase + serverId
-- Beim Off wird der alte Bucket wiederhergestellt.
-- ============================================================
Config.Ghost = {
    Enabled = true,
    DefaultBucket = 0,
    GhostBucketBase = 500000,  -- muss hoch genug sein, damit es nicht kollidiert
    SelfAlpha = 180,           -- wie durchsichtig DU dich siehst (0..255)
}

-- ============================================================
-- NOCLIP (OneSync Routing Bucket + Visuals)
-- Damit im Fahrzeug auch das Fahrzeug + Mitfahrer für ALLE anderen unsichtbar werden,
-- packen wir beim Noclip den Driver UND alle Insassen in einen eigenen Bucket:
-- bucket = NoclipBucketBase + serverId (Driver)
-- ============================================================
Config.Noclip = {
    Enabled = true,
    DefaultBucket = 0,
    NoclipBucketBase = 600000, -- muss hoch genug sein, darf nicht mit Ghost kollidieren
}

-- ============================================================
-- Outfits pro Level (1..N)
-- KEINE Weste (bproof wird nicht gesetzt)
-- /moritzadminoutfit male | female | (leer = echtes model)
-- ============================================================
Config.Outfits = {
    [1] = { -- mod
        male   = { pants_1 = 4,  pants_2 = 0, tshirt_1 = 15, tshirt_2 = 0, torso_1 = 55, torso_2 = 0, arms = 0 },
        female = { pants_1 = 6,  pants_2 = 0, tshirt_1 = 14, tshirt_2 = 0, torso_1 = 48, torso_2 = 0, arms = 14 },
    },
    [2] = { -- admin
        male   = { pants_1 = 10, pants_2 = 0, tshirt_1 = 15, tshirt_2 = 0, torso_1 = 58, torso_2 = 0, arms = 0 },
        female = { pants_1 = 11, pants_2 = 0, tshirt_1 = 14, tshirt_2 = 0, torso_1 = 51, torso_2 = 0, arms = 14 },
    },
    [3] = { -- superadmin
        male   = { pants_1 = 25, pants_2 = 0, tshirt_1 = 15, tshirt_2 = 0, torso_1 = 63, torso_2 = 0, arms = 0 },
        female = { pants_1 = 26, pants_2 = 0, tshirt_1 = 14, tshirt_2 = 0, torso_1 = 56, torso_2 = 0, arms = 14 },
    },
}
