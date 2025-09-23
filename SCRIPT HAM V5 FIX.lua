-- ====== BLOKIR PACKAGE TERLARANG ======
local blacklist = {
  "com.google.android.hmal",
  "me.hd.hookgg"
}

for _, pkg in ipairs(blacklist) do
  if gg.isPackageInstalled(pkg) then
    os.exit() -- langsung keluar tanpa notif
  end
end

gg.setVisible(false)

-- ====== IDENTITAS ======
local SCRIPT_NAME = "🔥 SCRIPT V5 🔥"
local DEV_NAME = "ILHAM"
local running = true
local EXPIRED_DATE = "Unknown"

-- Versi lokal script (ubah tiap kali release)
local SCRIPT_VERSION = 5

-- ====== FIREBASE CONFIG ======
local FIREBASE_URL = "https://anjai-ef2b8-default-rtdb.firebaseio.com/keys.json"
local FIREBASE_BASE = "https://anjai-ef2b8-default-rtdb.firebaseio.com/keys/"
-- endpoint yang menyimpan info update: { "version": 5, "url": "https://..." }
local FIREBASE_UPDATE_URL = "https://anjai-ef2b8-default-rtdb.firebaseio.com/update.json"

-- ====== WAKTU ======
local function getDateTime()
  return os.date("%Y-%m-%d %H:%M")
end

local function toEpoch(str)
  local y, m, d, H, M = str:match("(%d+)%-(%d+)%-(%d+) (%d+):(%d+)")
  if y then
    return os.time({year=tonumber(y), month=tonumber(m), day=tonumber(d), hour=tonumber(H), min=tonumber(M), sec=0})
  end
  local y2, m2, d2 = str:match("(%d+)%-(%d+)%-(%d+)")
  if y2 then
    return os.time({year=tonumber(y2), month=tonumber(m2), day=tonumber(d2), hour=23, min=59, sec=59})
  end
  return 0
end

-- ====== TOAST ======
local function fancyToast(msg)
  gg.toast("✨ " .. msg .. " ✨", false)
end

-- ====== XOR ENCRYPT ======
local function xorCrypt(str, key)
  local res = {}
  for i = 1, #str do
    local c = str:byte(i) ~ key
    table.insert(res, string.char(c))
  end
  return table.concat(res)
end

-- ====== HASH ======
local function simpleHash(str)
  local hash = 0
  for i = 1, #str do
    hash = (hash * 31 + str:byte(i)) % 1000000007
  end
  return tostring(hash)
end

-- ====== DEVICE ID ======
local function getDeviceID()
  local filePath = gg.EXT_STORAGE .. "/.sys_cache"
  local key = 123

  local f = io.open(filePath, "rb")
  if f then
    local enc = f:read("*a")
    f:close()
    if enc and enc ~= "" then
      return xorCrypt(enc, key)
    end
  end

  local raw = gg.EXT_STORAGE .. gg.getTargetPackage() .. os.time() .. math.random(1000,9999)
  local newID = simpleHash(raw)

  local f2 = io.open(filePath, "wb")
  f2:write(xorCrypt(newID, key))
  f2:close()

  return newID
end

-- ====== KEY CACHE ======
local function getKeyFilePath()
  return gg.EXT_STORAGE .. "/.key_cache"
end

local function loadSavedKey()
  local f = io.open(getKeyFilePath(), "rb")
  if f then
    local keyEnc = f:read("*a")
    f:close()
    if keyEnc and keyEnc ~= "" then
      return xorCrypt(keyEnc, 99)
    end
  end
  return nil
end

local function saveKey(key)
  local f = io.open(getKeyFilePath(), "wb")
  f:write(xorCrypt(key, 99))
  f:close()
end

local function deleteSavedKey()
  os.remove(getKeyFilePath())
end

-- ====== FIREBASE PATCH ======
local function firebasePatch(url, jsonData)
  return gg.makeRequest(url, nil, jsonData, "PATCH")
end

-- ====== CEK EXPIRED (untuk fitur/menu) ======
local function cekExpired()
  if EXPIRED_DATE == "Unknown" then return end
  local expEpoch = toEpoch(EXPIRED_DATE)
  if expEpoch < os.time() then
    print("⏰ Key expired pada: " .. EXPIRED_DATE)
    print("❌ Script otomatis keluar.")
    os.exit()
  end
end

-- ====== VALIDASI KEY ======
local function validateKey(keyInput)
  local http = gg.makeRequest(FIREBASE_URL)
  if not http or not http.content then
    gg.alert("❌ Tidak bisa konek ke Firebase.")
    os.exit()
  end

  local data = http.content
  local keyID, foundKey, expiredDate, deviceLimit = nil, nil, nil, nil

  for id, devLimit, exp, k in string.gmatch(
    data,
    '"([%w%-]+)"%s*:%s*{.-"device_limit"%s*:%s*(%d+).-"expired"%s*:%s*"([^"]+)".-"key"%s*:%s*"([^"]+)"'
  ) do
    if k == keyInput then
      keyID = id
      foundKey = k
      expiredDate = exp
      deviceLimit = tonumber(devLimit)
      break
    end
  end

  if not foundKey then
    gg.alert("❌ Key salah / tidak terdaftar.")
    return false
  end

  local expEpoch = toEpoch(expiredDate)
  if expEpoch < os.time() then
    gg.alert("❌ Key expired pada " .. expiredDate)
    os.exit()
  end

  local devicesURL = FIREBASE_BASE .. keyID .. "/devices.json"
  local devReq = gg.makeRequest(devicesURL)
  local deviceID = getDeviceID()

  local deviceCount = 0
  if devReq and devReq.content and devReq.content ~= "null" then
    for _ in string.gmatch(devReq.content, 'true') do
      deviceCount = deviceCount + 1
    end
  end

  local isRegistered = string.match(devReq.content or "", '"' .. deviceID .. '":%s*(%a+)')

  if isRegistered then
    if isRegistered == "true" then
      -- aman
    else
      gg.alert("❌ Device kamu diblokir admin.")
      return false
    end
  else
    if deviceLimit and deviceCount >= deviceLimit then
      gg.alert("❌ Device limit tercapai! ("..deviceLimit..")")
      return false
    end
    local body = string.format('{"%s": true}', deviceID)
    firebasePatch(devicesURL, body)
    deviceCount = deviceCount + 1
  end

  EXPIRED_DATE = expiredDate
  gg.alert("✅ KEY VALID!\n\n📅 Expired: " .. expiredDate .. "\n📱 Terdaftar: " .. deviceCount .. "/" .. deviceLimit)
  return true
end

-- ====== CEK UPDATE dari FIREBASE ======
local function checkForUpdate()
  -- ambil info update dari FIREBASE_UPDATE_URL
  local res = gg.makeRequest(FIREBASE_UPDATE_URL)
  if not res or not res.content then
    -- silent fail (jangan ganggu UX)
    return
  end

  local body = res.content
  -- cari versi dan url (toleran terhadap spacing)
  local remoteVersion = tonumber(string.match(body, '"version"%s*:%s*(%d+)')) or tonumber(string.match(body, "'version'%s*:%s*(%d+)"))
  local remoteUrl = string.match(body, '"url"%s*:%s*"([^"]+)"') or string.match(body, "'url'%s*:%s*'([^']+)'")

  if not remoteVersion then
    return
  end

  if remoteVersion > SCRIPT_VERSION then
    -- kasih notifikasi & pilihan
    local msg = string.format(
      "Update tersedia!\nVersi: %d -> %d\nMau download sekarang?",
      SCRIPT_VERSION, remoteVersion
    )
    local pilih = gg.choice({ "✅ Ya, download", "❌ Nanti aja" }, nil, msg)
    if pilih == 1 then
      if not remoteUrl then
        gg.alert("❌ Info URL update tidak ditemukan di Firebase.")
        return
      end
      local dl = gg.makeRequest(remoteUrl)
      if not dl or not dl.content then
        gg.alert("❌ Gagal download file update.")
        return
      end
      -- simpan ke sdcard Download
      local savePath = gg.EXT_STORAGE .. "/Download/script_v" .. remoteVersion .. ".lua"
      local f = io.open(savePath, "wb")
      if not f then
        gg.alert("❌ Gagal menyimpan update. Periksa izin storage.")
        return
      end
      f:write(dl.content)
      f:close()
      gg.alert("✅ Update tersimpan di:\n" .. savePath .. "\nJangan lupa jalankan file baru jika mau pakai versi terbaru.")
    else
      fancyToast("Update di-skip untuk sekarang.")
    end
  else
    -- versi sama atau sudah lebih baru -> nggak tampil notif
    -- (opsional: kecilkan notifikasi)
    -- fancyToast("Script sudah versi terbaru.")
  end
end

-- ====== CEK KEY ======
local function checkKey()
  gg.toast("🚀 Loading script...")
  gg.sleep(1200)
  gg.toast("🔥 BY " .. DEV_NAME .. " 🔥")
  gg.sleep(1000)

  local savedKey = loadSavedKey()
  local keyInput = nil

  if savedKey then
    local pilih = gg.choice(
      {"🔑 Gunakan key tersimpan", "♻️ Reset & masukkan key baru"},
      nil,
      "✨ Selamat Datang ✨\n\nKey tersimpan ditemukan.\n\nPilih opsi:"
    )

    if pilih == 1 then
      keyInput = savedKey
      if not validateKey(keyInput) then
        deleteSavedKey()
        gg.alert("❌ Key tersimpan tidak valid.\nMasukkan key baru.")
        local input = gg.prompt({"🔑 Masukkan KEY Online"}, {""}, {"text"})
        if not input then os.exit() end
        keyInput = input[1]
        if validateKey(keyInput) then saveKey(keyInput) else os.exit() end
      end
    elseif pilih == 2 then
      deleteSavedKey()
      local input = gg.prompt({"🔑 Masukkan KEY Online"}, {""}, {"text"})
      if not input then os.exit() end
      keyInput = input[1]
      if validateKey(keyInput) then saveKey(keyInput) else os.exit() end
    else
      os.exit()
    end
  else
    gg.alert([[
━━━━━━━━━━━━━━━━━━━━━━
     🔥 SCRIPT V5 🔥
━━━━━━━━━━━━━━━━━━━━━━

👨‍💻 Developer: ]] .. DEV_NAME .. [[
⏰ ]] .. getDateTime() .. [[
]])

    local input = gg.prompt({"🔑 Masukkan KEY Online"}, {""}, {"text"})
    if not input then os.exit() end
    keyInput = input[1]
    if validateKey(keyInput) then saveKey(keyInput) else os.exit() end
  end
end

-- Soso
local speed = false
local camera = false
-- ====== FITUR ======
local function fastSwitch()
  cekExpired()
  -- Fast Switch Super Cepat
  gg.setRanges(gg.REGION_ANONYMOUS | gg.REGION_CODE_APP)
  gg.searchNumber("h B4 42 96 00 00 00 00 00 00 00 00 00 00 3F 00 00 80 3E 00 00 00 00 04 00 00 00 00 00 80 3F 00 00 20 41 00 00 34 42 01")
  gg.getResults(5000)
  gg.editAll("h B4 42 96 00 00 00 00 00 00 00 00 00 00 3B 00 00 29 3D 00 00 00 00 04 00 00 00 00 00 80 3F 00 00 20 41 00 00 34 42 01", gg.TYPE_BYTE)
  gg.clearResults()
  gg.searchNumber("h 9A 99 19 3F 00 00 80 3E 00 00 00 00 04", gg.TYPE_BYTE, false, gg.SIGN_EQUAL, 0, -1, 0)
  gg.getResults(1000)
  gg.editAll("h EC 51 B8 3D 8F C2 F5 3C 00 00 00 00 04", gg.TYPE_BYTE)
  gg.toast("𝐒𝐖𝐈𝐓𝐂𝐇 𝐀𝐖𝐌 𝐎𝐍")
end

local function Rcam()
    camera = not camera
    if camera then
        gg.setRanges(gg.REGION_ANONYMOUS)
        gg.searchNumber("h00 00 80 3F 00 00 00 00 00 00 00 00 00 00 80 BF 00 00 00 00 00 00 80 BF 00 00 00 00 00 00 00 00 00 00 80 3F 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 80 3F 00 00 00 00 00 00 00 00 00 00 80 BF 00 00 80 7F 00 00 80 7F 00 00 80 7F 00 00 80 FF", gg.TYPE_BYTE, false, gg.SIGN_EQUAL, 0, -1, 0)
        gg.getResults(150)
        gg.editAll("h00 00 92 40 00 00 00 00 00 00 00 00 00 00 80 BF 00 00 00 00 00 00 80 BF 00 00 00 00 00 00 00 00 00 00 80 3F 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 80 3F 00 00 00 00 00 00 00 00 00 00 80 BF 00 00 80 7F 00 00 80 7F 00 00 80 7F 00 00 80 FF", gg.TYPE_BYTE)
        gg.toast("🎥 Camera Left ✅ (ON)")
    else
        gg.setRanges(gg.REGION_ANONYMOUS)
        gg.searchNumber("h00 00 92 40 00 00 00 00 00 00 00 00 00 00 80 BF 00 00 00 00 00 00 80 BF 00 00 00 00 00 00 00 00 00 00 80 3F 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 80 3F 00 00 00 00 00 00 00 00 00 00 80 BF 00 00 80 7F 00 00 80 7F 00 00 80 7F 00 00 80 FF", gg.TYPE_BYTE, false, gg.SIGN_EQUAL, 0, -1, 0)
        gg.getResults(150)
        gg.editAll("h00 00 80 3F 00 00 00 00 00 00 00 00 00 00 80 BF 00 00 00 00 00 00 80 BF 00 00 00 00 00 00 00 00 00 00 80 3F 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 80 3F 00 00 00 00 00 00 00 00 00 00 80 BF 00 00 80 7F 00 00 80 7F 00 00 80 7F 00 00 80 FF", gg.TYPE_BYTE)
        gg.toast("🎥 Camera Left ✅ (OFF)")
    end
end

local function speedHack()
    speed = not speed
    if speed then
        gg.setRanges(gg.REGION_ANONYMOUS)
        gg.searchNumber("h 01 00 00 00 02 2b 07 3d", gg.TYPE_BYTE, false, gg.SIGN_EQUAL, 0, -1, 0)
        gg.getResultsCount()
        gg.getResults(10000)
        gg.editAll("h 01 00 00 00 64 70 68 3d", gg.TYPE_BYTE)
        gg.toast("🚀 Speed Run ✅ (ON)")
    else
        gg.setRanges(gg.REGION_ANONYMOUS)
        gg.searchNumber("h 01 00 00 00 64 70 68 3d", gg.TYPE_BYTE, false, gg.SIGN_EQUAL, 0, -1, 0)
        gg.getResultsCount()
        gg.getResults(10000)
        gg.editAll("h 01 00 00 00 02 2b 07 3d", gg.TYPE_BYTE)
        gg.toast("🚀 Speed Run ✅ (OFF)")
    end
end

local function aimAssistAWM()
  cekExpired()
  gg.setRanges(gg.REGION_ANONYMOUS)
  gg.searchNumber("h 08 00 00 00 00 00 60 40 CD CC 8C 3F 8F C2 F5 3C CD CC CC 3D 06 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 80 3F 33 33 13 40 00 00 B0 3F 00 00 80 3F 01", gg.TYPE_BYTE, false, gg.SIGN_EQUAL, 0, -1, 0)
  gg.getResultsCount()
  gg.getResults(57)
  gg.editAll("h 08 00 00 00 00 00 60 40 CD CC 8C 3F 8F C2 F5 3C CD CC CC 3D 06 00 00 00 00 00 80 3F 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 33 33 13 40 00 00 B0 3F 00 00 80 4F 01", gg.TYPE_BYTE)
  gg.toast("ᴀɪᴍ ᴀᴡᴍ track ᴏɴʟʏɴᴇ ᴠ1 ✓", false)
end

local function normal()
  gg.setRanges(gg.REGION_ANONYMOUS)
  gg.searchNumber("h 08 00 00 00 00 00 60 40 CD CC 8C 3F 8F C2 F5 3C CD CC CC 3D 06 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 80 3F 33 33 13 40 00 00 B0 3F 00 00 80 3F 01", gg.TYPE_BYTE, false, gg.SIGN_EQUAL, 0, -1, 0)
  gg.getResultsCount()
  gg.getResults(150)
  gg.editAll("h 08 00 00 00 00 00 60 40 CD CC 8C 3F 8F C2 F5 3C CD CC CC 3D 06 00 00 00 00 00 80 3f 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 33 33 13 40 00 00 B0 3F 00 00 80 3F 01", gg.TYPE_BYTE)
  gg.toast("AIMBOT NORMAL ACTIVATED", false)
end

local function LOOT_LOCATION()
  gg.setRanges(gg.REGION_ANONYMOUS)
  gg.searchNumber(";ingame/pickup/attachment/pickup_silencer_1", gg.TYPE_WORD)
  gg.getResults(100)
  gg.editAll(";effects/ff_fx_guide_arrow", gg.TYPE_WORD)
  gg.toast("Silencer location")
    
  gg.setRanges(gg.REGION_ANONYMOUS)
  gg.searchNumber(";ingame/pickup/pickup_awm_goldgun", gg.TYPE_WORD)
  gg.getResults(100)
  gg.editAll(";effects/br_airdroplightlevel2", gg.TYPE_WORD)
  gg.clearResults()
  gg.toast('Awm Y Location Activated')
  
  gg.setRanges(gg.REGION_ANONYMOUS)
  gg.searchNumber(";ingame/pickup/pickup_awm", gg.TYPE_WORD)
  gg.getResults(100)
  gg.editAll(";effects/br_airdroplightlevel1", gg.TYPE_WORD)
  gg.clearResults()
  gg.toast('Awm Location Activated')
  
  --m82b
  
  gg.setRanges(gg.REGION_ANONYMOUS)
  gg.searchNumber("h 19 00 00 00 69 00 6E 00 67 00 61 00 6D 00 65 00 2F 00 70 00 69 00 63 00 6B 00 75 00 70 00 2F 00 70 00 69 00 63 00 6B 00 75 00 70 00 5F 00 62 00 6D 00 39 00 34 00 00 00 00 00 00 00 00 00", gg.TYPE_FLOAT, false, gg.SIGN_EQUAL, 0, -1, 0)
  gg.getResults(100)
  gg.editAll("h 1D 00 00 00 65 00 66 00 66 00 65 00 63 00 74 00 73 00 2F 00 76 00 66 00 78 00 5F 00 69 00 6E 00 61 00 67 00 6D 00 65 00 5F 00 6C 00 61 00 73 00 65 00 72 00 5F 00 73 00 68 00 6F 00 70 00", gg.TYPE_BYTE)
  gg.toast("m82b ᴏɴʟɪɴᴇ✓")
  
  gg.setRanges(gg.REGION_ANONYMOUS)
  gg.setVisible(false)
  gg.searchNumber(";ingame/pickup/ammo/pickup_ammo_sng", gg.TYPE_WORD, nil, nil, nil, nil)
  gg.getResults(100)
  gg.editAll(";effects/vfx_ingame_laser", gg.TYPE_WORD)
  gg.clearResults()
  gg.setVisible(false)
  gg.toast("ᴀᴍᴍᴏ ꜱɴɪᴘᴇʀ ᴏɴʟɪɴᴇ✓")
end

local function fs()
gg.setRanges(gg.REGION_ANONYMOUS | gg.REGION_CODE_APP)
gg.searchNumber("h 00 00 00 00 3F 00 00 80 3E", gg.TYPE_BYTE, false, gg.SIGN_EQUAL, 0, -1, 0)
gg.getResults(1000)
gg.editAll("h 00 EC 51 B8 3D 8F C2 F5 3C", gg.TYPE_BYTE)
gg.searchNumber("h 9A 99 19 3F 00 00 80 3E 00 00 00 00 04", gg.TYPE_BYTE, false, gg.SIGN_EQUAL, 0, -1, 0)
gg.getResults(1000)
gg.editAll("h EC 51 B8 3D 8F C2 F5 3C 00 00 00 00 04", gg.TYPE_BYTE)
end

local function speedRun()
  cekExpired()
  gg.setRanges(gg.REGION_ANONYMOUS)
  gg.searchNumber("7209065;6357095;6619245;6357039;7536755;7536745;6357108;7602286;7602281;7143525;6881327;6619235;6357111;7077996;6422623;7209077;6619243;114:69", gg.TYPE_DWORD, false, gg.SIGN_EQUAL, 0, -1, 0)
  gg.getResults(99999)
  gg.editAll(";effects/vfx_pet/vfx_petskill_robot", gg.TYPE_DWORD)
  gg.toast("〔 GlooWallHack ON 〕", false)
end

-- ====== MENU ======
local function mainMenu()
  while running do
    gg.sleep(100)
    if gg.isVisible(true) then
      gg.setVisible(false)

      local header = (
        "🔥 " .. SCRIPT_NAME .. " 🔥\n" ..
        "👨‍💻 Dev: " .. DEV_NAME .. "\n" ..
        "📅 Expired: " .. EXPIRED_DATE .. 
        "\n============================="
      )

      local menu = {
        "⚡ Fast Switch",
        "🎯 Aimbot Sniper Track",
        "🎯 Aimbot Sniper Normal",
        "💨 Speed Hack",
        "🎥 Right Camera",
        "🧊 Invisible Gloowall",
        "📍 Loot Location",
        "❌ Keluar"
      }

      local choice = gg.choice(menu, nil, header)
      if choice == 1 then
        fastSwitch()
      elseif choice == 2 then
        aimAssistAWM()
      elseif choice == 3 then
        normal()
      elseif choice == 4 then
        speedHack()
      elseif choice == 5 then
        Rcam()
      elseif choice == 6 then
        speedRun()
      elseif choice == 7 then
        LOOT_LOCATION()
      elseif choice == 8 then
        running = false
        fancyToast("Keluar script...")
        os.exit()
      end
    end
  end
end

-- ====== START ======
fancyToast("Loaded: " .. SCRIPT_NAME)

-- cek update dulu (notif akan muncul hanya kalau remote version > SCRIPT_VERSION)
checkForUpdate()

checkKey()
mainMenu()