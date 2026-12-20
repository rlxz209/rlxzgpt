-- tatsu.lua  ·  Forest Hub 1.2
-- Sân thử riêng trong Roblox Studio. Tất cả thao tác chỉ áp dụng cho sân do máy chủ này tạo.
-- Cài đặt bằng một trong hai cách dưới đây.
--
-- A. Dán cùng nội dung của tệp này vào một Script trong ServerScriptService
--    và một LocalScript trong StarterPlayer > StarterPlayerScripts. Không cần tệp ngoài.
-- B. Hoặc tạo ModuleScript tên tatsu trong ReplicatedStorage chứa nội dung này.
--    Script trong ServerScriptService dùng dòng sau
--    require(game:GetService("ReplicatedStorage"):WaitForChild("tatsu")).startServer()
--    LocalScript trong StarterPlayerScripts dùng dòng sau
--    require(game:GetService("ReplicatedStorage"):WaitForChild("tatsu")).startClient()
--
-- Quyền mặc định dành cho chủ sở hữu cá nhân, so khớp UserId trên máy chủ.
-- Thêm người tham gia bằng thuộc tính chuỗi AdminUserIds trên ServerScriptService.
-- Điền các UserId Roblox ngăn bằng dấu phẩy. Place nhóm hoặc chưa có chủ phải cấu hình danh sách này.
-- Khi dùng Studio với người thử ảo, có thể ghi rõ ID âm của họ. ID âm không hợp lệ ngoài Studio.
-- Có thể đặt thuộc tính Vector3 ForestOrigin trên ServerScriptService để chọn tâm sân đầu tiên.
-- Dùng place thử riêng, chừa vùng trống cho mỗi sân. Tối đa 12 sân, mỗi sân rộng 192 stud.
-- /forest mở hoặc hiện lại bảng, /forest stop dừng, /forest close thu hồi sân và trả nhân vật về.
-- Người có quyền bấm Mở Forest trong ứng dụng Roblox hoặc dùng /forest nếu chat hoạt động.
-- Cài đặt → Kiểm tra nhanh chạy 6 phép đo trên vật mẫu riêng. Không động vào vật đang chơi.
-- Hai bản Script và LocalScript phải cùng phiên bản. Không cần HTTP hoặc mã tải từ xa.
-- Chưa được kiểm thử trong Roblox Studio thật hoặc trên thiết bị Android.
local Hub = { version = "1.2.0" }

local Core, UI, SettingsManager, CleanupManager = {}, {}, {}, {}
local ItemManager, FuelManager, TreeManager, MobManager = {}, {}, {}, {}
local CombatManager, FarmManager, ESPManager, TeleportManager, PerformanceManager = {}, {}, {}, {}, {}
local World, Avatar, Survival = {}, {}, {}
local V, rgb = Vector3.new, Color3.fromRGB
local zero = V(0, 0, 0)
local function finite(n)
    return type(n) == "number" and n == n and math.abs(n) < 1e7
end
local function make(cls, parent, props)
    local o = Instance.new(cls)
    for k, v in pairs(props) do
        o[k] = v
    end
    o.Parent = parent
    return o
end
function CleanupManager.new()
    return { list = {}, closed = false }
end
function CleanupManager.add(bag, taskFn)
    if bag.closed then
        taskFn()
    else
        table.insert(bag.list, taskFn)
    end
end
function CleanupManager.on(bag, signal, fn)
    local c = signal:Connect(fn)
    CleanupManager.add(bag, function()
        c:Disconnect()
    end)
    return c
end
function CleanupManager.clear(bag)
    if bag.closed then
        return
    end
    bag.closed = true
    for i = #bag.list, 1, -1 do
        local ok, err = pcall(bag.list[i])
        if not ok then
            warn("Forest cleanup", err)
        end
    end
    table.clear(bag.list)
end

-- 10 tabs. Row structure: tab, control, key, label, searchable alias, values.

local tabs = {
    { 1, "Mang đồ", "Bring Items", "↓" },
    { 2, "Cây", "Tree Farm & Hitbox", "♠" },
    { 3, "Chiến đấu", "Mob & Combat", "✦" },
    { 4, "Lửa trại", "Campfire", "♨" },
    { 5, "Thu thập", "Auto Farm", "◇" },
    { 6, "Sinh tồn", "Survival", "♥" },
    { 7, "Đánh dấu", "ESP", "◎" },
    { 8, "Dịch chuyển", "Teleport", "➜" },
    { 9, "Nhân vật", "Player & Visual", "✧" },
    { 10, "Cài đặt", "Settings", "⚙" },
}
local rows = {
    { 1, "a", "Fuel", "Mang nhiên liệu", "Bring Fuel", {} },
    { 1, "a", "All", "Mang tất cả", "Bring All Items", {} },
    { 1, "a", "Selected", "Mang loại đã chọn", "Bring Selected Items", {} },
    {
        1,
        "d",
        "dest",
        "Đưa tới",
        "Bring Items to Player / Camp / Campfire",
        { "Campfire", "Player", "Camp" },
    },
    { 1, "s", "radius", "Bán kính tìm", "Search radius", { 90, 5, 200, 5 } },
    { 1, "s", "batch", "Số vật mỗi lượt", "Batch limit", { 8, 1, 20, 1 } },
    { 1, "t", "watch", "Theo dõi đồ mới", "Detect new items", {} },
    { 1, "a", "Logs", "Mang gỗ", "Bring Logs", {} },
    { 1, "a", "Coal", "Mang than", "Bring Coal", {} },
    { 1, "a", "Scrap", "Mang phế liệu", "Bring Scrap", {} },
    { 1, "a", "Food", "Mang thức ăn", "Bring Food", {} },
    { 1, "a", "Weapons", "Mang vũ khí", "Bring Weapons", {} },
    { 1, "a", "Medical", "Mang đồ cứu thương", "Bring Medical Items", {} },
    { 1, "a", "Ammo", "Mang đạn", "Bring Ammo", {} },
    { 1, "a", "Resources", "Mang tài nguyên", "Bring Resources", {} },
    { 1, "a", "Pickup", "Nhặt đồ gần vào túi", "Collect nearby", {} },
    { 1, "a", "Supply", "Thêm một lô mẫu", "New test items", {} },
    { 1, "m", "items", "Chọn nhiều loại", "Multi-select and item search", {} },
    { 2, "t", "treeBox", "Mở rộng vùng chặt", "Tree Hitbox Expander", {} },
    { 2, "s", "treeSize", "Cỡ vùng chặt", "Tree hitbox size", { 12, 4, 30, 1 } },
    { 2, "d", "treeKind", "Loại cây", "Tree target", { "Any", "Pine", "Birch" } },
    { 2, "s", "treeRange", "Tầm chặt", "Chop range", { 15, 3, 45, 1 } },
    { 2, "a", "chop", "Chặt một lần", "Manual chop", {} },
    { 2, "t", "autoChop", "Tự chặt gần nhất", "Auto Chop Trees", {} },
    { 2, "t", "chopAura", "Chặt quanh người", "Chop Aura", {} },
    { 2, "t", "treeFarm", "Đến cây và thu gỗ", "Tree Farm / Auto Farm Trees", {} },
    { 2, "t", "espTree", "Đánh dấu cây", "Tree ESP", {} },
    { 2, "t", "logs", "Tự nhặt gỗ", "Auto Collect Logs", {} },
    { 2, "t", "plant", "Tự trồng cây con", "Auto Plant Saplings", {} },
    { 3, "t", "mobBox", "Mở rộng vùng đánh", "Mob Hitbox Expander", {} },
    { 3, "s", "mobSize", "Cỡ vùng đánh", "Mob hitbox size", { 12, 4, 30, 1 } },
    { 3, "d", "mobKind", "Loại quái", "Mob selection", { "Any", "Wolf", "Boar", "Guard", "Warden" } },
    { 3, "d", "boss", "Ưu tiên trùm", "Boss Target Selection", { "Normal", "First", "Only" } },
    { 3, "s", "reach", "Tầm đánh", "Attack range", { 12, 3, 40, 1 } },
    { 3, "s", "delay", "Khoảng nghỉ (ms)", "Combat delay", { 600, 300, 2500, 100 } },
    { 3, "a", "attack", "Đánh một lần", "Attack", {} },
    { 3, "t", "aura", "Đánh quanh người", "Kill Aura", {} },
    { 3, "t", "target", "Chọn mục tiêu tự động", "Auto Target", {} },
    { 3, "t", "combat", "Tự chiến đấu", "Auto Combat", {} },
    { 3, "t", "espMob", "Đánh dấu quái", "Mob ESP", {} },
    { 3, "a", "respawn", "Tạo lại đợt quái", "Respawn training wave", {} },
    { 4, "d", "priority", "Đốt trước", "Fuel priority", { "Coal", "Log", "Canister", "Biofuel" } },
    { 4, "s", "fireLimit", "Nạp khi dưới %", "Fuel threshold", { 65, 10, 100, 5 } },
    { 4, "t", "fuelFire", "Tự nạp lửa", "Auto Fuel Campfire", {} },
    { 4, "t", "collectFuel", "Nhặt nhiên liệu vào túi", "Auto Collect Fuel", {} },
    { 4, "t", "bringFuel", "Chuyển nhiên liệu tới lửa", "Auto Bring Fuel", {} },
    { 4, "t", "upgrade", "Tự nâng bếp", "Auto Upgrade Campfire", {} },
    { 4, "t", "bio", "Tạo nhiên liệu sinh học", "Auto Biofuel", {} },
    { 4, "t", "cook", "Tự nấu", "Auto Cook", {} },
    { 4, "t", "craft", "Tự chế tạo", "Auto Craft", {} },
    { 5, "t", "treeFarm", "Tự khai thác cây", "Auto Farm Trees", {} },
    { 5, "t", "gather", "Tự gom tài nguyên", "Auto Farm Resources", {} },
    { 5, "t", "scraps", "Tự gom phế liệu", "Auto Collect Scrap", {} },
    { 5, "t", "foods", "Tự gom thức ăn", "Auto Collect Food", {} },
    { 5, "t", "chests", "Mang rương về trại", "Auto Collect Chests", {} },
    { 5, "t", "open", "Mở rương gần", "Auto Open Chests", {} },
    { 5, "t", "plant", "Tự trồng", "Auto Plant", {} },
    { 5, "t", "craft", "Tự chế tạo", "Auto Craft", {} },
    { 5, "t", "day", "Thu gom ban ngày", "Day Farm", {} },
    { 5, "t", "fort", "Dọn đồn gác", "Auto Stronghold", {} },
    { 5, "t", "rescue", "Đưa trẻ về trại", "Auto Rescue Children", {} },
    { 6, "t", "eat", "Tự ăn", "Auto Eat", {} },
    { 6, "s", "hunger", "Ăn khi no dưới %", "Hunger threshold", { 55, 10, 100, 5 } },
    { 6, "t", "heal", "Tự hồi máu", "Auto Heal", {} },
    { 6, "s", "health", "Hồi khi máu dưới %", "Health threshold", { 60, 10, 100, 5 } },
    { 6, "t", "cook", "Tự nấu", "Auto Cook", {} },
    { 6, "t", "foods", "Tự thu thức ăn", "Auto Collect Food", {} },
    { 6, "a", "exercise", "Thử giảm no và máu", "Test survival thresholds", {} },
    { 7, "s", "espRange", "Tầm hiển thị", "ESP range", { 130, 10, 400, 10 } },
    { 7, "t", "espPlayer", "Người chơi", "Player ESP", {} },
    { 7, "t", "espMob", "Quái", "Mob ESP", {} },
    { 7, "t", "espTree", "Cây", "Tree ESP", {} },
    { 7, "t", "espItem", "Vật phẩm", "Item ESP", {} },
    { 7, "t", "espChest", "Rương", "Chest ESP", {} },
    { 7, "t", "espChild", "Trẻ thất lạc", "Children ESP", {} },
    { 7, "t", "espResource", "Tài nguyên", "Resource ESP", {} },
    { 7, "a", "espOff", "Xóa mọi nhãn", "Clear ESP", {} },
    { 8, "a", "to_Campfire", "Lửa trại", "Campfire", {} },
    { 8, "a", "to_Camp", "Khu trại", "Camp", {} },
    { 8, "a", "to_Stronghold", "Đồn gác", "Stronghold", {} },
    { 8, "a", "to_Trader", "Thương nhân", "Trader", {} },
    { 8, "a", "to_Resource", "Tài nguyên gần nhất", "Resources", {} },
    { 8, "a", "to_Tree", "Cây gần nhất", "Trees", {} },
    { 8, "a", "to_Child", "Trẻ thất lạc gần nhất", "Lost Children", {} },
    { 8, "a", "to_Chest", "Rương gần nhất", "Chest", {} },
    { 9, "t", "speedOn", "Đổi tốc độ", "Enable WalkSpeed", {} },
    { 9, "s", "speed", "Tốc độ đi", "WalkSpeed", { 24, 8, 48, 1 } },
    { 9, "t", "jumpOn", "Đổi sức nhảy", "Enable Jump Power", {} },
    { 9, "s", "power", "Sức nhảy", "Jump Power", { 65, 25, 100, 5 } },
    { 9, "t", "multiJump", "Nhảy trên không", "Infinite Jump", {} },
    { 9, "t", "fly", "Bay trong khu thử", "Fly", {} },
    { 9, "s", "alt", "Độ cao bay", "Flight height", { 11, 4, 35, 1 } },
    { 9, "t", "noclip", "Xuyên tường thử", "Noclip", {} },
    { 9, "t", "bright", "Tăng sáng", "Fullbright", {} },
    { 9, "t", "fog", "Bỏ sương", "No Fog", {} },
    { 9, "t", "fps", "Giảm hiệu ứng", "FPS Optimization", {} },
    { 9, "a", "restore", "Khôi phục nhân vật", "Restore defaults", {} },
    { 10, "a", "check", "Kiểm tra nhanh", "Run server checks", {} },
    { 10, "a", "save", "Lưu trong phiên", "Save config", {} },
    { 10, "a", "load", "Nạp cấu hình", "Load config", {} },
    { 10, "t", "notify", "Thông báo", "Notifications", {} },
    { 10, "d", "theme", "Màu nhấn", "Theme", { "Fern", "Mint", "Lime" } },
    { 10, "a", "stop", "Dừng tất cả", "Stop All", {} },
    { 10, "a", "reset", "Đặt lại tùy chọn", "Reset Settings", {} },
    { 10, "a", "unload", "Gỡ Forest Hub", "Unload Hub", {} },
}

local kinds = {
    "Log",
    "Coal",
    "Canister",
    "Biofuel",
    "Scrap",
    "Berry",
    "Meat",
    "Soup",
    "Axe",
    "Sword",
    "Bandage",
    "Ammo",
    "Seed",
    "Ore",
}
local names = {
    Log = "Gỗ",
    Coal = "Than",
    Canister = "Bình dầu",
    Biofuel = "Nhiên liệu sinh học",
    Scrap = "Phế liệu",
    Berry = "Quả",
    Meat = "Thịt",
    Soup = "Súp",
    Axe = "Rìu",
    Sword = "Kiếm",
    Bandage = "Băng",
    Ammo = "Đạn",
    Seed = "Cây con",
    Ore = "Quặng",
    Pine = "Thông",
    Birch = "Bạch dương",
    Boar = "Lợn rừng",
    Wolf = "Sói",
    Guard = "Lính gác",
    Warden = "Chỉ huy",
    Camp = "Trại",
    Campfire = "Lửa trại",
    Trader = "Quầy hàng",
    Stronghold = "Đồn gác",
    Chest = "Rương",
    Child = "Trẻ thất lạc",
    Any = "Tất cả",
    Normal = "Bình thường",
    First = "Trùm trước",
    Only = "Chỉ trùm",
    Player = "Bản thân",
    Fern = "Dương xỉ",
    Mint = "Bạc hà",
    Lime = "Chanh",
}
local groups = {
    Fuel = { Log = 12, Coal = 22, Canister = 30, Biofuel = 40 },
    Logs = { Log = 1 },
    Coal = { Coal = 1 },
    Scrap = { Scrap = 1 },
    Food = { Meat = 1, Berry = 1, Soup = 1 },
    Weapons = { Axe = 1, Sword = 1 },
    Medical = { Bandage = 1 },
    Ammo = { Ammo = 1 },
    Resources = { Log = 1, Coal = 1, Scrap = 1, Seed = 1, Ore = 1 },
    Harvest = { Log = 1, Seed = 1 },
}
local defs, defaults = {}, { notify = true }
for _, row in ipairs(rows) do
    local style, key, arg = row[2], row[3], row[6]
    defs[key] = row
    if style == "t" then
        defaults[key] = (key == "notify")
    elseif style == "d" or style == "s" then
        defaults[key] = arg[1]
    end
end
for _, k in ipairs(kinds) do
    local key = "sel_" .. k
    defaults[key] = false
    defs[key] = { 1, "t", key, names[k], k, {} }
end
local function note(s, msg, problem)
    s.last = msg
    s.serial += 1
    s.problem = problem == true
    if problem then
        s.lastError = msg
    end
    return msg
end
local function valid(s, e)
    return e ~= nil
        and s.world
        and s.world.Parent ~= nil
        and e.part
        and e.part.Parent == s.world
        and s.entities[e.id] == e
end
local function point(s)
    if s.reference and s.reference.Parent == s.world then
        return s.reference.Position
    end
    if s.root and s.root.Parent and s.hum and s.hum.Parent and s.hum.Health > 0 then
        return s.root.Position
    end
    return nil
end
local function inside(s, p)
    if not p then
        return false
    end
    local d = p - s.origin
    return math.abs(d.X) <= 94 and math.abs(d.Z) <= 94 and d.Y >= -3 and d.Y <= 55
end
local function count(s, role)
    local sum = 0
    for _, e in pairs(s.entities) do
        if valid(s, e) and (not role or e.role == role) then
            sum += 1
        end
    end
    return sum
end
local function ranked(s, filter, center)
    local from = center or point(s)
    local r = {}
    if not from then
        return r
    end
    for _, e in pairs(s.entities) do
        if valid(s, e) then
            local d = (e.part.Position - from).Magnitude
            local ok, priority = filter(e, d)
            if ok then
                table.insert(r, { obj = e, dist = d, rank = priority or 0 })
            end
        end
    end
    table.sort(r, function(a, b)
        if a.rank ~= b.rank then
            return a.rank < b.rank
        end
        if a.dist ~= b.dist then
            return a.dist < b.dist
        end
        return a.obj.id < b.obj.id
    end)
    return r
end
local function near(s, filter, center)
    local r = ranked(s, filter, center)
    return r[1] and r[1].obj
end
local function part(parent, name, pos, size, tint, collide)
    return make("Part", parent, {
        Name = name,
        Anchored = true,
        Size = size,
        Position = pos,
        Color = tint,
        Material = Enum.Material.SmoothPlastic,
        CanCollide = collide == true,
        CanTouch = false,
        CastShadow = false,
    })
end
local bark, leaf, stone, gold, red =
    rgb(127, 81, 53), rgb(42, 135, 89), rgb(104, 125, 133), rgb(255, 188, 69), rgb(215, 75, 64)
local function appearance(role, k)
    if role == "Tree" then
        return V(2, 8, 2), k == "Birch" and rgb(220, 221, 208) or bark
    end
    if role == "Mob" then
        return k == "Warden" and V(4, 5, 4) or V(3, 3, 3), k == "Warden" and rgb(113, 66, 170) or red
    end
    if role == "Child" then
        return V(1.5, 2.8, 1.5), rgb(87, 194, 221)
    end
    if role == "Chest" then
        return V(3, 2, 2), gold
    end
    if role == "Site" then
        return V(5, 1, 5), k == "Campfire" and rgb(255, 124, 39) or leaf
    end
    if k == "Log" then
        return V(2.3, 0.9, 0.9), bark
    end
    if k == "Coal" then
        return V(1.4, 1.1, 1.4), rgb(44, 49, 55)
    end
    return V(1.2, 1.2, 1.2), groups.Fuel[k] and gold or groups.Food[k] and leaf or k == "Bandage" and red or stone
end
function World.remove(s, e)
    if not e then
        return
    end
    s.entities[e.id] = nil
    if s.sites[e.kind] == e then
        s.sites[e.kind] = nil
    end
    if e.part and e.part.Parent == s.world then
        e.part:Destroy()
    end
    if e.box and e.box.Parent == s.world then
        e.box:Destroy()
    end
end
function World.add(s, role, k, ground)
    if s.closed or not s.world.Parent or count(s) >= 156 or not inside(s, ground) then
        return nil
    end
    s.seq += 1
    local size, color = appearance(role, k)
    local p = part(s.world, k, ground + V(0, size.Y / 2, 0), size, color, false)
    local e = { role = role, kind = k, id = s.seq, part = p }
    s.entities[e.id] = e
    p:SetAttribute("Role", role)
    p:SetAttribute("Key", s.seq)
    p:SetAttribute("Label", names[k] or k)
    if role == "Tree" or role == "Mob" then
        e.box = part(s.world, "Zone_" .. s.seq, p.Position, size, color, false)
        e.box.Transparency = 1
        e.box.CanQuery = false
        e.original = e.box.Size
        e.hp = role == "Tree" and 3 or k == "Warden" and 120 or 45
        p:SetAttribute("HP", e.hp)
        if role == "Tree" then
            local top = part(
                p,
                "Crown",
                ground + V(0, 8, 0),
                V(6, 6, 6),
                k == "Birch" and rgb(124, 181, 100) or leaf,
                false
            )
            top.Shape = Enum.PartType.Ball
        else
            part(p, "Mark", p.Position + V(0, 0.45, -size.Z / 2), V(size.X * 0.68, 0.34, 0.1), gold, false)
        end
    elseif role == "Site" then
        s.sites[k] = e
        if k == "Campfire" then
            e.fire = make("Fire", p, { Size = 5, Heat = 6 })
            e.light = make("PointLight", p, { Range = 19, Brightness = 2, Color = gold })
        end
        local board = make("BillboardGui", p, {
            Name = "SiteSign",
            Adornee = p,
            Size = UDim2.fromOffset(124, 25),
            StudsOffset = V(0, 4, 0),
            MaxDistance = 100,
            AlwaysOnTop = false,
        })
        make("TextLabel", board, {
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = rgb(20, 34, 30),
            BackgroundTransparency = 0.15,
            Text = names[k],
            TextSize = 14,
            TextColor3 = rgb(227, 245, 239),
            Font = Enum.Font.GothamMedium,
        })
    elseif role == "Item" then
        p:SetAttribute("Resource", groups.Resources[k] ~= nil)
        s.discovered += 1
        if s.cfg.watch then
            s.newCount += 1
        end
    end
    return e
end
function World.supply(s)
    local n = 0
    for i, k in ipairs(kinds) do
        local x = ((i - 1) % 7 - 3) * 5
        local z = 17 + math.floor((i - 1) / 7) * 5 + ((s.wave % 3) * 11)
        if World.add(s, "Item", k, s.origin + V(x, 0, z)) then
            n += 1
        end
    end
    s.wave += 1
    return n
end
local wave = { { "Wolf", 12, -9 }, { "Boar", -26, 12 }, { "Guard", 50, 48 }, { "Warden", 57, 49 } }
function World.mobs(s)
    local n = 0
    for _, v in ipairs(wave) do
        local exists = false
        for _, e in pairs(s.entities) do
            if valid(s, e) and e.role == "Mob" and e.kind == v[1] then
                exists = true
            end
        end
        if not exists and World.add(s, "Mob", v[1], s.origin + V(v[2], 0, v[3])) then
            n += 1
        end
    end
    return n
end
function World.build(s)
    local function at(x, z)
        return s.origin + V(x, 0, z)
    end
    local floor = part(s.world, "Ground", at(0, 0) - V(0, 1, 0), V(192, 2, 192), rgb(55, 91, 69), true)
    floor.Material = Enum.Material.Grass
    for _, v in ipairs({
        { "Camp", 0, 0 },
        { "Campfire", 11, 0 },
        { "Trader", -45, -35 },
        { "Stronghold", 53, 53 },
    }) do
        World.add(s, "Site", v[1], at(v[2], v[3]))
    end
    for _, v in ipairs({ { 30, -15, 2, 19 }, { 48, 60, 18, 2 }, { 60, 54, 2, 14 }, { -25, -26, 22, 2 } }) do
        local wall = part(s.world, "TestWall", at(v[1], v[2]) + V(0, 3.5, 0), V(v[3], 7, v[4]), stone, true)
        s.walls[wall] = wall.CanCollide
    end
    for i, p in ipairs({
        { -11, -8 },
        { 18, -23 },
        { 32, 17 },
        { -47, 22 },
        { -27, 39 },
        { 4, -41 },
        { -54, -19 },
        {
            52,
            -47,
        },
    }) do
        World.add(s, "Tree", i % 2 == 1 and "Pine" or "Birch", at(p[1], p[2]))
    end
    for _, p in ipairs({ { 21, 13 }, { -37, 19 }, { -9, -28 } }) do
        World.add(s, "Chest", "Chest", at(p[1], p[2]))
    end
    for _, p in ipairs({ { -36, -48 }, { 55, -26 } }) do
        World.add(s, "Child", "Child", at(p[1], p[2]))
    end
    World.supply(s)
    World.mobs(s)
    FuelManager.sync(s)
end
function Core.new(parent, origin, tag)
    local s = {
        world = make("Folder", parent, { Name = tag }),
        origin = origin,
        cfg = table.clone(defaults),
        entities = {},
        sites = {},
        seq = 0,
        wave = 0,
        bag = {},
        walls = {},
        pending = {},
        clock = 0,
        elapsed = 0,
        due = {},
        status = {},
        last = "Sẵn sàng",
        serial = 1,
        problem = false,
        lastError = "",
        discovered = 0,
        newCount = 0,
        heat = 40,
        level = 1,
        hunger = 82,
        savedCount = 0,
        nextSwing = 0,
        nextChop = 0,
        life = CleanupManager.new(),
        receipts = { found = 0, sent = 0, done = 0, failed = 0, skip = 0 },
        totals = { done = 0, failed = 0 },
        paused = false,
        closed = false,
        epoch = 0,
        plantIndex = 0,
    }
    for _, k in ipairs(kinds) do
        s.bag[k] = 0
    end
    s.bag.Berry = 2
    s.bag.Bandage = 1
    return s
end

-- ItemManager. An anchored test part is moved by the server, then checked on a later tick.
local function matches(s, e, group)
    if e.role ~= "Item" then
        return false
    end
    if group == "All" then
        return true
    end
    if group == "Selected" then
        return s.cfg["sel_" .. e.kind] == true
    end
    return groups[group] ~= nil and groups[group][e.kind] ~= nil
end
local function destination(s, key)
    if key == "Player" then
        return point(s)
    end
    local e = s.sites[key]
    if valid(s, e) then
        return e.part.Position
    end
    return nil
end
local function onFloor(s, p, height)
    return V(p.X, s.origin.Y + height, p.Z)
end
local function closeXZ(a, b, r)
    return (a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2 <= r * r
end
function ItemManager.counts(s)
    local t = { All = 0, Fuel = 0 }
    if not point(s) then
        return t
    end
    for _, e in pairs(s.entities) do
        if valid(s, e) and e.role == "Item" and (e.part.Position - point(s)).Magnitude <= s.cfg.radius then
            t.All += 1
            t[e.kind] = (t[e.kind] or 0) + 1
            if groups.Fuel[e.kind] then
                t.Fuel += 1
            end
        end
    end
    return t
end
function ItemManager.bring(s, group, dest, automatic)
    local center = destination(s, dest)
    if not inside(s, center) then
        return "Đích không còn trong sân", false
    end
    local list = ranked(s, function(e, d)
        local good = matches(s, e, group) and d <= s.cfg.radius
        return good, (group == "Fuel" and e.kind == s.cfg.priority) and -1 or 0
    end)
    s.batchNumber = (s.batchNumber or 0) + 1
    local rec = {
        id = s.batchNumber,
        found = #list,
        sent = 0,
        done = 0,
        failed = 0,
        skip = 0,
        dest = dest,
        group = group,
    }
    local pending = 0
    local used = {}
    for _, e in pairs(s.entities) do
        if e.pending then
            pending += 1
        end
        if valid(s, e) and e.role == "Item" and (e.part.Position - center).Magnitude <= 9 then
            table.insert(used, e.part.Position)
        end
    end
    if not automatic then
        s.receipts = rec
    end
    local slot = 0
    local function nextSlot()
        for i = slot + 1, 49 do
            slot = i
            local dx, dz = ((i - 1) % 7 - 3) * 1.6, (math.floor((i - 1) / 7) - 3) * 1.6
            local p = onFloor(s, center + V(dx, 0, dz), 0)
            if dest == "Player" then
                p = V(p.X, math.max(s.origin.Y, center.Y - 3), p.Z)
            end
            local free = inside(s, p) and dx * dx + dz * dz >= 3
            if free then
                for _, u in ipairs(used) do
                    if closeXZ(u, p, 1.45) then
                        free = false
                        break
                    end
                end
            end
            if free then
                return p
            end
        end
        return nil
    end
    for _, row in ipairs(list) do
        if rec.sent >= s.cfg.batch or pending >= 32 then
            break
        end
        local e = row.obj
        local state = e.part:GetAttribute("DeliveryState")
        local retry = state == "Failed" or state == "Canceled"
        if
            not e.pending
            and (retry or (e.part.Position - center).Magnitude > 8 or not closeXZ(e.part.Position, center, 7))
        then
            local base = nextSlot()
            if not base then
                break
            end
            local goal = base + V(0, e.part.Size.Y / 2, 0)
            local previous = e.part.Position
            e.part:SetAttribute("Delivered", nil)
            e.part:SetAttribute("DeliveryState", "Pending")
            e.part:SetAttribute("BatchId", rec.id)
            e.part.Position = goal
            table.insert(used, goal)
            e.pending = true
            rec.sent += 1
            pending += 1
            table.insert(s.pending, {
                obj = e,
                previous = previous,
                goal = goal,
                center = center,
                receipt = rec,
                check = s.clock + 0.20,
                epoch = s.epoch,
                auto = automatic,
            })
        end
    end
    rec.skip = rec.found - rec.sent
    if automatic and rec.sent > 0 then
        s.autoReceipt = rec
    end
    if rec.sent > 0 then
        return "Chờ kiểm tra " .. rec.sent .. " vật", true
    end
    if #list == 0 then
        return "Không có vật phù hợp", true
    end
    return "Đã gần đích, đang chuyển hoặc hết chỗ", true
end
-- Only undo a transfer if this exact part is still at the slot assigned by this batch.
local function undoTransfer(s, t, state)
    local e = t.obj
    if not valid(s, e) or e.part:GetAttribute("BatchId") ~= t.receipt.id then
        return
    end
    if (e.part.Position - t.goal).Magnitude <= 0.25 then
        e.part.Position = t.previous
    end
    e.part:SetAttribute("Delivered", nil)
    e.part:SetAttribute("DeliveryState", state)
end
function ItemManager.verify(s)
    for i = #s.pending, 1, -1 do
        local t = s.pending[i]
        if s.clock >= t.check then
            local e, r = t.obj, t.receipt
            e.pending = nil
            table.remove(s.pending, i)
            if t.epoch ~= s.epoch then
                continue
            end
            local ref = destination(s, r.dest)
            -- Player destination is a snapshot. A stationary site must still be present.
            local target = r.dest == "Player" and t.center or ref
            local ok = valid(s, e)
                and e.part:GetAttribute("BatchId") == r.id
                and e.part:GetAttribute("DeliveryState") == "Pending"
                and target
                and (e.part.Position - t.goal).Magnitude <= 0.25
                and (e.part.Position - target).Magnitude <= 8
                and closeXZ(e.part.Position, target, 7)
            if ok then
                r.done += 1
                s.totals.done += 1
                e.part:SetAttribute("Delivered", r.dest)
                e.part:SetAttribute("DeliveryState", "Confirmed")
            else
                undoTransfer(s, t, "Failed")
                r.failed += 1
                s.totals.failed += 1
            end
            if r.done + r.failed == r.sent then
                local msg = "#"
                    .. r.id
                    .. " · "
                    .. (names[r.dest] or r.dest)
                    .. " · tới "
                    .. r.done
                    .. "/"
                    .. r.sent
                    .. " · lỗi "
                    .. r.failed
                s.lastBatch = msg
                s.dirty = true
                if t.auto then
                    s.status.bringFuel = msg
                end
                if not t.auto or r.failed > 0 then
                    note(s, msg, r.failed > 0)
                end
            end
        end
    end
end
function ItemManager.pickup(s, group, radius, maxCount, avoidFire)
    local fire = destination(s, "Campfire")
    local list = ranked(s, function(e, d)
        return matches(s, e, group)
            and d <= radius
            and not e.pending
            and not (avoidFire and fire and closeXZ(e.part.Position, fire, 7))
    end)
    local n = 0
    for _, r in ipairs(list) do
        if n >= maxCount then
            break
        end
        local e = r.obj
        if valid(s, e) and s.bag[e.kind] < 999 then
            World.remove(s, e)
            s.bag[e.kind] += 1
            n += 1
        end
    end
    return n
end
function ItemManager.cancel(s)
    s.epoch += 1
    for _, t in ipairs(s.pending) do
        t.obj.pending = nil
        undoTransfer(s, t, "Canceled")
        local r = t.receipt
        r.canceled = (r.canceled or 0) + 1
    end
    table.clear(s.pending)
end

-- FuelManager and inventory recipes. No yield between checking and debiting stock.
function FuelManager.sync(s)
    local e = s.sites.Campfire
    if not valid(s, e) then
        return
    end
    e.part:SetAttribute("Fuel", s.heat)
    e.part:SetAttribute("Level", s.level)
    e.part:SetAttribute("Capacity", s.level * 100)
    if e.fire and e.fire.Parent then
        e.fire.Enabled = s.heat > 0
        e.fire.Size = 3 + s.level * 2
    end
    if e.light and e.light.Parent then
        e.light.Enabled = s.heat > 0
    end
end
function FuelManager.feed(s)
    local fire = destination(s, "Campfire")
    if not fire then
        return "Thiếu bếp"
    end
    if s.heat >= s.level * s.cfg.fireLimit then
        return "Đã đủ nhiệt"
    end
    for _, k in ipairs({ s.cfg.priority, "Coal", "Log", "Canister", "Biofuel" }) do
        local fuel = near(s, function(e, d)
            local state = e.part:GetAttribute("DeliveryState")
            return e.role == "Item"
                and e.kind == k
                and not e.pending
                and d <= 7
                and (state == nil or state == "Confirmed")
        end, fire)
        if fuel or s.bag[k] > 0 then
            if fuel then
                World.remove(s, fuel)
            else
                s.bag[k] -= 1
            end
            local before = s.heat
            s.heat = math.min(s.level * 100, s.heat + groups.Fuel[k])
            FuelManager.sync(s)
            return names[k] .. " +" .. (s.heat - before)
        end
    end
    return "Chờ nhiên liệu"
end
local recipes = {
    upgrade = { cost = { Scrap = 2, Log = 1 } },
    bio = { cost = { Berry = 2 }, out = "Biofuel" },
    cook = { cost = { Meat = 1 }, out = "Soup" },
    craft = { cost = { Scrap = 1, Log = 1 }, out = "Bandage" },
}
function FuelManager.recipe(s, key)
    local spec = recipes[key]
    if not valid(s, s.sites.Campfire) then
        return "Thiếu bếp"
    end
    if key == "upgrade" and s.level >= 3 then
        return "Đã tối đa"
    end

    if spec.out and s.bag[spec.out] >= 999 then
        return "Túi đầy"
    end
    for k, n in pairs(spec.cost) do
        if s.bag[k] < n then
            if key == "cook" and not s.cfg.foods then
                s.cfg.cook = false
                return "Hết thịt · đã tắt"
            end
            return "Thiếu " .. names[k]
        end
    end
    if key == "cook" and s.heat < 2 then
        return "Chờ nhiệt"
    end
    for k, n in pairs(spec.cost) do
        s.bag[k] -= n
    end
    if key == "upgrade" then
        s.level += 1
    else
        s.bag[spec.out] += 1
    end
    if key == "cook" then
        s.heat -= 2
    end
    FuelManager.sync(s)
    return spec.out and ("+1 " .. names[spec.out]) or ("Bếp cấp " .. s.level)
end

-- Teleports resolve to live, registered objects, never a coordinate supplied by a client.
function TeleportManager.move(s, e)
    if not valid(s, e) or not point(s) then
        return false
    end
    local pos = e.part.Position
    if not inside(s, pos) then
        return false
    end
    local offset = pos.Z - s.origin.Z > 86 and -4 or 4
    local target = onFloor(s, pos, 4) + V(0, 0, offset)
    if not inside(s, target) then
        return false
    end
    s.root.AssemblyLinearVelocity = zero
    s.root.CFrame = CFrame.new(target)
    return (s.root.Position - target).Magnitude < 0.5
end
function TeleportManager.go(s, key)
    local e = s.sites[key]
        or near(s, function(o)
            if key == "Resource" then
                return matches(s, o, "Resources") and not o.pending
            end
            return o.role == key and (not o.hp or o.hp > 0)
        end)
    if TeleportManager.move(s, e) then
        return "Đã đến " .. names[e.kind], true
    end
    return "Không có đích hợp lệ", false
end

-- Server hit geometry. The SelectionBox used by UI never participates in a hit test.
local function canHit(s, e)
    return valid(s, e) and e.hp and e.hp > 0 and e.box and e.box.Parent == s.world and inside(s, e.part.Position)
end
local function filterKind(s, e)
    local chosen = e.role == "Tree" and s.cfg.treeKind or s.cfg.mobKind
    return (chosen == "Any" or chosen == e.kind)
        and (e.role ~= "Mob" or s.cfg.boss ~= "Only" or e.kind == "Warden")
end
function CombatManager.boxes(s)
    for _, e in pairs(s.entities) do
        if canHit(s, e) then
            local tree = e.role == "Tree"
            local enabled = ((tree and s.cfg.treeBox) or (not tree and s.cfg.mobBox)) and filterKind(s, e)
            local size = tree and s.cfg.treeSize or s.cfg.mobSize
            local want = enabled and V(size, e.original.Y, size) or e.original
            if e.box.Size ~= want then
                e.box.Size = want
            end
            e.box.Position = e.part.Position
            if e.box:GetAttribute("Expanded") ~= enabled then
                e.box:SetAttribute("Expanded", enabled)
            end
        end
    end
end
local function distanceToBox(pos, e)
    local d = pos - e.part.Position
    local half = e.box.Size * 0.5
    return V(
        math.max(0, math.abs(d.X) - half.X),
        math.max(0, math.abs(d.Y) - half.Y),
        math.max(0, math.abs(d.Z) - half.Z)
    ).Magnitude
end
local function findTargets(s, role, inRange, fortOnly)
    local range = role == "Tree" and s.cfg.treeRange or s.cfg.reach
    return ranked(s, function(e)
        if e.role ~= role or not canHit(s, e) then
            return false
        end
        if fortOnly then
            if e.kind ~= "Guard" and e.kind ~= "Warden" then
                return false
            end
        elseif not filterKind(s, e) then
            return false
        end
        if inRange and distanceToBox(point(s), e) > range then
            return false
        end
        return true, (s.cfg.boss == "First" and e.kind == "Warden") and -1 or 0
    end)
end
function TreeManager.strike(s, multi)
    if s.clock < s.nextChop then
        return "Đợi nhát kế"
    end
    local targets = findTargets(s, "Tree", true)
    if #targets == 0 then
        return "Ngoài tầm chặt"
    end
    s.nextChop = s.clock + 0.55
    local hits, felled = 0, 0
    for _, row in ipairs(targets) do
        if hits >= (multi and 3 or 1) then
            break
        end
        local e = row.obj
        if not canHit(s, e) then
            continue
        end
        if count(s) > 154 and e.hp <= 2 then
            return "Sân đầy, hãy nhặt đồ"
        end
        e.hp = math.max(0, e.hp - (s.bag.Axe > 0 and 2 or 1))
        e.part:SetAttribute("HP", e.hp)
        hits += 1
        if e.hp == 0 then
            local base = onFloor(s, e.part.Position, 0)
            World.remove(s, e)
            World.add(s, "Item", "Log", base)
            World.add(s, "Item", "Log", base + V(2.5, 0, 0))
            World.add(s, "Item", "Seed", base + V(0, 0, -2))
            felled += 1
        end
    end
    return ("Chặt %d · hạ %d"):format(hits, felled)
end
function TreeManager.farm(s)
    local collected = ItemManager.pickup(s, "Harvest", 11, s.cfg.batch, false)
    local r = findTargets(s, "Tree", false)
    if #r == 0 then
        return "Hết cây · nhặt " .. collected
    end
    if distanceToBox(point(s), r[1].obj) > s.cfg.treeRange then
        if not TeleportManager.move(s, r[1].obj) then
            return "Không đến được cây"
        end
    end
    local info = TreeManager.strike(s, false)
    return info
end
function TreeManager.plant(s)
    if s.bag.Seed < 1 then
        return "Chờ cây con"
    end
    if count(s, "Tree") + count(s, "Sprout") >= 18 then
        return "Đủ 18 cây"
    end
    for i = 1, 18 do
        local j = s.plantIndex % 18
        s.plantIndex += 1
        local base = s.origin + V((j % 6 - 2.5) * 9, 0, -56 - 9 * math.floor(j / 6))
        if
            not near(s, function(e, d)
                return (e.role == "Sprout" or e.role == "Tree") and d < 7
            end, base)
        then
            local e = World.add(s, "Sprout", "Seed", base)
            if not e then
                return "Sân đầy"
            end
            e.matures = s.clock + 6
            s.bag.Seed -= 1
            return "Mọc sau 6 giây"
        end
    end
    return "Chưa có chỗ trồng"
end
function MobManager.scan(s)
    local m = {}
    local list = ranked(s, function(e)
        return e.role == "Mob" and canHit(s, e)
    end)
    for _, r in ipairs(list) do
        local e = r.obj
        table.insert(m, ("%s %d HP · %d st"):format(names[e.kind], e.hp, math.floor(r.dist)))
    end
    return table.concat(m, "  /  ")
end
function MobManager.target(s)
    local list = findTargets(s, "Mob", false)
    local e = list[1] and list[1].obj
    s.lock = e and e.id or nil
    return e and names[e.kind] or "Chưa có mục tiêu"
end
function CombatManager.strike(s, multi, fortOnly)
    if s.clock < s.nextSwing then
        return "Chờ đòn kế"
    end
    local targets = findTargets(s, "Mob", true, fortOnly)
    if #targets == 0 then
        return "Ngoài tầm đánh"
    end
    s.nextSwing = s.clock + s.cfg.delay / 1000
    local hits, kills = 0, 0
    for _, r in ipairs(targets) do
        if hits >= (multi and 3 or 1) then
            break
        end
        local e = r.obj
        if not canHit(s, e) then
            continue
        end
        hits += 1
        e.hp = math.max(0, e.hp - (s.bag.Sword > 0 and 25 or 15))
        e.part:SetAttribute("HP", e.hp)
        if e.hp == 0 then
            local pos = onFloor(s, e.part.Position, 0)
            World.remove(s, e)
            if s.lock == e.id then
                s.lock = nil
            end
            World.add(s, "Item", e.kind == "Warden" and "Ore" or "Meat", pos)
            kills += 1
        end
    end
    return ("Đánh %d · hạ %d"):format(hits, kills)
end
function CombatManager.auto(s, fortOnly)
    local r = findTargets(s, "Mob", false, fortOnly)
    if #r == 0 then
        return "Không có mục tiêu"
    end
    local e = r[1].obj
    if distanceToBox(point(s), e) > s.cfg.reach then
        if not TeleportManager.move(s, e) then
            return "Không đến được đích"
        end
    end
    return CombatManager.strike(s, false, fortOnly)
end

-- FarmManager. Chests and children are separate from the item catalogue.
function FarmManager.chests(s)
    local camp = destination(s, "Camp")
    if not camp then
        return "Không có trại"
    end
    local e = near(s, function(o, d)
        return o.role == "Chest" and d <= s.cfg.radius and not closeXZ(o.part.Position, camp, 9)
    end)
    if not e then
        return "Chưa có rương"
    end
    local goal = onFloor(s, camp, 1) + V(-6, 0, 4 * (e.id % 3 - 1))
    e.part.Position = goal
    return (e.part.Position - goal).Magnitude <= 0.25 and "Đã về trại" or "Lệch đích"
end
local function openChest(s, e)
    if not valid(s, e) or e.role ~= "Chest" or (point(s) - e.part.Position).Magnitude > 14 then
        return false
    end
    World.remove(s, e)
    s.bag.Scrap = math.min(999, s.bag.Scrap + 2)
    s.bag.Bandage = math.min(999, s.bag.Bandage + 1)
    return true
end
function FarmManager.open(s)
    local e = near(s, function(o, d)
        return o.role == "Chest" and d <= 14
    end)
    return openChest(s, e) and "Mở 1 rương" or "Chờ rương gần"
end
function FarmManager.fort(s)
    local site = s.sites.Stronghold
    if not valid(s, site) then
        return "Thiếu đồn gác"
    end
    if s.fortClear then
        s.cfg.fort = false
        return "Đã hoàn thành"
    end
    if (site.part.Position - point(s)).Magnitude > 16 then
        if not TeleportManager.move(s, site) then
            return "Không tới được đồn"
        end
    end
    if #findTargets(s, "Mob", false, true) > 0 then
        return CombatManager.auto(s, true)
    end
    if not valid(s, s.reward) then
        s.reward = World.add(s, "Chest", "Chest", onFloor(s, site.part.Position, 0))
    end
    if not openChest(s, s.reward) then
        return "Chưa lấy được thưởng"
    end
    s.fortClear = true
    s.cfg.fort = false
    return "Hoàn thành · +1 rương"
end
function FarmManager.rescue(s)
    local camp = destination(s, "Camp")
    if not camp then
        return "Thiếu trại"
    end
    local e = near(s, function(o)
        return o.role == "Child"
    end)
    if not e then
        s.cfg.rescue = false
        return "Đã cứu " .. s.savedCount
    end
    local goal = onFloor(s, camp, e.part.Size.Y / 2) + V(-3 + s.savedCount * 3, 0, -5)
    e.part.Position = goal
    if (e.part.Position - goal).Magnitude > 0.3 then
        return "Chưa về trại"
    end
    e.role = "Rescued"
    e.part:SetAttribute("Role", e.role)
    e.part:SetAttribute("Label", "Đã về trại")
    s.savedCount += 1
    return "Đã cứu " .. s.savedCount
end
function FarmManager.day(s)
    if s.elapsed % 135 >= 90 then
        return "Đêm · tạm nghỉ"
    end
    local n = ItemManager.pickup(s, "Resources", s.cfg.radius, s.cfg.batch, true)
    if not s.cfg.fuelFire then
        FuelManager.feed(s)
    end
    if not s.cfg.craft then
        FuelManager.recipe(s, "craft")
    end
    return "Ngày · nhặt " .. n
end
function Survival.eat(s)
    if s.hunger >= s.cfg.hunger then
        return "Đủ no"
    end
    local k = s.bag.Soup > 0 and "Soup" or "Berry"
    if s.bag[k] <= 0 then
        s.cfg.eat = false
        return "Hết đồ ăn · đã tắt"
    end
    s.bag[k] -= 1
    s.hunger = math.min(100, s.hunger + (k == "Soup" and 40 or 20))
    return "Ăn " .. names[k]
end
function Survival.heal(s)
    if s.hum.Health * 100 >= s.hum.MaxHealth * s.cfg.health then
        return "Đủ máu"
    end
    if s.bag.Bandage <= 0 then
        s.cfg.heal = false
        return "Hết băng · đã tắt"
    end
    s.bag.Bandage -= 1
    s.hum.Health = math.min(s.hum.MaxHealth, s.hum.Health + 35)
    return "Đã băng bó"
end

-- Avatar changes apply only to the authorized user of an independent test plot.
local playerKeys = { "speedOn", "jumpOn", "multiJump", "fly", "noclip", "bright", "fog", "fps" }
local function dropFlight(s)
    if s.flight then
        s.flight:Destroy()
        s.flight = nil
    end
    if s.mount then
        s.mount:Destroy()
        s.mount = nil
    end
    s.dir = zero
end
function Avatar.release(s, returnHome)
    dropFlight(s)
    if s.hum and s.hum.Parent and s.orig then
        s.hum.WalkSpeed = s.orig.speed
        s.hum.JumpPower = s.orig.power
        s.hum.UseJumpPower = s.orig.jumpMode
        if returnHome and s.root and s.root.Parent and s.orig.at then
            s.root.AssemblyLinearVelocity = zero
            s.root.CFrame = s.orig.at
            if s.hum.Health > 0 and s.orig.hp then
                s.hum.Health = math.min(s.hum.MaxHealth, s.orig.hp)
            end
        end
    end
end
function Avatar.apply(s)
    for wall, original in pairs(s.walls) do
        if wall.Parent == s.world then
            wall.CanCollide = original and not s.cfg.noclip
        end
    end
    if not point(s) or not s.orig then
        dropFlight(s)
        return
    end
    local c = s.cfg
    s.hum.WalkSpeed = c.speedOn and c.speed or s.orig.speed
    s.hum.UseJumpPower = c.jumpOn or s.orig.jumpMode
    s.hum.JumpPower = c.jumpOn and c.power or s.orig.power
    if c.fly then
        if not s.flight or s.flight.Parent ~= s.root then
            dropFlight(s)
            s.mount = make("Attachment", s.root, { Name = "PlotFlightAnchor" })
            s.flight = make("LinearVelocity", s.root, {
                Name = "PlotFlight",
                Attachment0 = s.mount,
                RelativeTo = Enum.ActuatorRelativeTo.World,
                VelocityConstraintMode = Enum.VelocityConstraintMode.Vector,
                ForceLimitsEnabled = false,
                VectorVelocity = zero,
            })
        end
    else
        dropFlight(s)
    end
end
function Avatar.bind(s, root, hum)
    Avatar.release(s, false)
    s.root = root
    s.hum = hum
    s.orig = {
        at = root.CFrame,
        speed = hum.WalkSpeed,
        power = hum.JumpPower,
        jumpMode = hum.UseJumpPower,
        hp = hum.Health,
    }
    TeleportManager.move(s, s.sites.Camp)
    Avatar.apply(s)
end
function Avatar.step(s)
    local p = point(s)
    if not p then
        dropFlight(s)
        return
    end
    if not inside(s, p) then
        if not TeleportManager.move(s, s.sites.Camp) then
            Avatar.release(s, true)
        end
        return
    end
    if s.flight and s.flight.Parent == s.root and s.cfg.fly then
        local dir = s.clock - (s.dirAt or -10) < 0.5 and s.dir or zero
        local dy = math.clamp((s.origin.Y + s.cfg.alt - p.Y) * 4, -22, 22)
        s.flight.VectorVelocity = V(dir.X * 22, dy, dir.Z * 22)
    end
end
function Avatar.jump(s)
    if not s.cfg.multiJump or not inside(s, point(s)) or s.clock < (s.nextJump or 0) then
        return
    end
    s.nextJump = s.clock + 0.25
    local v = s.root.AssemblyLinearVelocity
    s.root.AssemblyLinearVelocity = V(v.X, math.min(85, s.hum.JumpPower), v.Z)
end
local function restorePlayer(s)
    for _, key in ipairs(playerKeys) do
        s.cfg[key] = false
    end
    Avatar.apply(s)
end
local function clearEsp(s)
    for k in pairs(s.cfg) do
        if string.sub(k, 1, 3) == "esp" and type(s.cfg[k]) == "boolean" then
            s.cfg[k] = false
        end
    end
end
local jobs = {}
local jobKeys = {}
local function schedule(key, interval, fn)
    assert(not jobKeys[key] and defs[key], "Invalid job " .. key)
    jobs[#jobs + 1] = { key, interval, fn }
    jobKeys[key] = true
end
schedule("bringFuel", 1.8, function(s)
    return ItemManager.bring(s, "Fuel", "Campfire", true)
end)
schedule("collectFuel", 1.3, function(s)
    return "Nhặt " .. ItemManager.pickup(s, "Fuel", s.cfg.radius, s.cfg.batch, true)
end)
schedule("fuelFire", 1, FuelManager.feed)
for _, name in ipairs({ "upgrade", "bio", "cook", "craft" }) do
    local key = name
    schedule(key, 2, function(s)
        return FuelManager.recipe(s, key)
    end)
end
schedule("fort", 0.4, FarmManager.fort)
schedule("treeFarm", 0.75, TreeManager.farm)
schedule("chopAura", 0.65, function(s)
    return TreeManager.strike(s, true)
end)
schedule("autoChop", 0.65, function(s)
    return TreeManager.strike(s, false)
end)
schedule("target", 0.45, MobManager.target)
schedule("aura", 0.15, function(s)
    return CombatManager.strike(s, true, false)
end)
schedule("combat", 0.15, function(s)
    return CombatManager.auto(s, false)
end)
schedule("plant", 2, TreeManager.plant)
schedule("chests", 1.5, FarmManager.chests)
schedule("open", 1, FarmManager.open)
schedule("day", 2.5, FarmManager.day)
schedule("rescue", 1.5, FarmManager.rescue)
schedule("eat", 1, Survival.eat)
schedule("heal", 1, Survival.heal)
for key, grp in pairs({ logs = "Logs", gather = "Resources", scraps = "Scrap", foods = "Food" }) do
    local g = grp
    schedule(key, 1.3, function(s)
        return "Nhặt " .. ItemManager.pickup(s, g, s.cfg.radius, s.cfg.batch, true)
    end)
end
local movementJobs = { fort = true, treeFarm = true, combat = true }
local function job(s, entry)
    local key, interval, fn = entry[1], entry[2], entry[3]
    if not s.cfg[key] or s.clock < (s.due[key] or 0) then
        return
    end
    s.due[key] = s.clock + interval
    local ok, result, success = pcall(fn, s)
    if ok then
        s.status[key] = result or "Đang chạy"
        if success == false then
            note(s, key .. " · " .. s.status[key], true)
        end
    else
        s.cfg[key] = false
        s.status[key] = "Lỗi · đã tắt"
        note(s, key .. " · " .. string.sub(tostring(result), 1, 112), true)
    end
end
-- Server diagnostics use a separate folder of registered parts. The reference part is
-- stationary so an operator can move about without changing a distance measurement.
local Checks = {}
local function finishProbe(s, reason)
    local test = s.probe
    if not test then
        return
    end
    s.probe = nil
    test.q.world:Destroy()
    local lines = test.lines
    local summary = reason or ("Đạt %d/6"):format(test.pass)
    s.checkReport = summary .. (#lines > 0 and ("\n" .. table.concat(lines, "\n")) or "")
    s.dirty = true
    if not reason then
        note(s, summary .. " · xem Cài đặt", test.pass ~= 6)
    end
end
local function record(test, label, ok, detail)
    if ok then
        test.pass += 1
    end
    table.insert(test.lines, (ok and "PASS" or "FAIL") .. " · " .. label .. " · " .. detail)
end
local function runOnce(q, key)
    for _, entry in ipairs(jobs) do
        if entry[1] == key then
            q.cfg[key] = true
            job(q, entry)
            q.cfg[key] = false
            return
        end
    end
    error("Thiếu tác vụ " .. key)
end
local function sampleHit(q, tree)
    if tree then
        TreeManager.strike(q, false)
    else
        CombatManager.strike(q, false, false)
    end
end
local function beginBoxTest(q, e, tree)
    local key = tree and "treeBox" or "mobBox"
    local hp = e.hp
    local original = e.box.Size
    sampleHit(q, tree)
    local missed = e.hp == hp
    q.cfg[key] = true
    CombatManager.boxes(q)
    sampleHit(q, tree)
    local hit = e.hp < hp and e.part:GetAttribute("HP") == e.hp and e.box.Size.X == 12
    q.cfg[key] = false
    CombatManager.boxes(q)
    return { obj = e, hp = e.hp, ok = missed and hit and e.box.Size == original, tree = tree }
end
local function checkRestored(test, b)
    local e = b.obj
    sampleHit(test.q, b.tree)
    local ok = b.ok and e.hp == b.hp and e.box.Size == e.original and e.box:GetAttribute("Expanded") == false
    record(
        test,
        b.tree and "Hitbox cây" or "Hitbox quái",
        ok,
        ok and "trúng rồi hoàn nguyên" or "kiểm tra tầm và HP"
    )
end
local function stepProbe(s)
    local t = s.probe
    if not t then
        return
    end
    local q = t.q
    q.clock = s.clock - t.started
    if not q.world.Parent or q.clock > 8 then
        finishProbe(s, "Đã ngắt kiểm tra")
        return
    end
    if q.clock < t.next then
        return
    end
    ItemManager.verify(q)
    if t.stage == 1 then
        local r = q.receipts
        local ok = r.done == 1
            and r.sent == 1
            and r.failed == 0
            and valid(q, t.coal)
            and t.coal.part:GetAttribute("Delivered") == "Campfire"
            and valid(q, t.ore)
            and t.ore.part.Position == t.originalOre
            and not t.berry.part:GetAttribute("Delivered")
        record(t, "Mang nhiên liệu", ok, r.done .. "/1 than")
        local before = q.heat
        runOnce(q, "fuelFire")
        local fed = ok
            and q.heat == before + groups.Fuel.Coal
            and q.sites.Campfire.part:GetAttribute("Fuel") == q.heat
            and not valid(q, t.coal)
        record(t, "Tự nạp lửa", fed, before .. " → " .. q.heat)
        ItemManager.bring(q, "All", "Campfire", false)
        t.stage = 2
        t.next = q.clock + 0.30
    elseif t.stage == 2 then
        local r = q.receipts
        local ok = r.sent == 2
            and r.done == 2
            and r.failed == 0
            and t.ore.part:GetAttribute("Delivered") == "Campfire"
            and t.berry.part:GetAttribute("Delivered") == "Campfire"
            and t.ore.part.Position ~= t.originalOre
        record(t, "Mang tất cả", ok, r.done .. "/2 vật")
        q.cfg.treeRange = 3
        q.cfg.reach = 3
        q.cfg.mobSize = 12
        q.cfg.treeSize = 12
        q.cfg.delay = 600
        local tree = World.add(q, "Tree", "Pine", q.origin + V(8, 0, 0))
        local mob = World.add(q, "Mob", "Wolf", q.origin + V(-8, 0, 0))
        t.tree = beginBoxTest(q, tree, true)
        t.mob = beginBoxTest(q, mob, false)
        t.stage = 3
        t.next = q.clock + 0.75
    elseif t.stage == 3 then
        checkRestored(t, t.tree)
        checkRestored(t, t.mob)
        q.cfg.treeRange = 12
        runOnce(q, "autoChop")
        t.stage = 4
        t.next = q.clock + 0.8
    else
        runOnce(q, "autoChop")
        local c = ItemManager.counts(q)
        local ok = t.tree.obj.hp == 0
            and not t.tree.obj.part.Parent
            and not t.tree.obj.box.Parent
            and c.Log == 2
            and c.Seed == 1
        record(t, "Tự chặt", ok, ("%d gỗ, %d mầm"):format(c.Log or 0, c.Seed or 0))
        finishProbe(s)
        return
    end
    s.checkReport = "Đang kiểm tra · " .. #t.lines .. "/6\n" .. table.concat(t.lines, "\n")
    s.dirty = true
end
function Checks.start(s)
    if s.probe then
        return "Đang kiểm tra"
    end
    if s.clock < (s.nextCheck or 0) then
        return "Chờ 10 giây giữa hai lần thử"
    end
    if not inside(s, point(s)) then
        return "Chờ nhân vật trong sân", false
    end
    s.nextCheck = s.clock + 10
    local q = Core.new(s.world, s.origin + V(-52, 0, 59), "TatsuDiagnostics")
    local t = { q = q, started = s.clock, stage = 1, next = 0.30, lines = {}, pass = 0 }
    s.probe = t
    local ok, err = pcall(function()
        q.reference = part(q.world, "Reference", q.origin + V(0, 3, 0), V(1, 1, 1), stone, false)
        q.reference.Transparency = 1
        World.add(q, "Site", "Campfire", q.origin + V(0, 0, 12))
        FuelManager.sync(q)
        t.coal = World.add(q, "Item", "Coal", q.origin + V(3, 0, -10))
        t.ore = World.add(q, "Item", "Ore", q.origin + V(-3, 0, -10))
        t.berry = World.add(q, "Item", "Berry", q.origin + V(-6, 0, -10))
        t.originalOre = t.ore.part.Position
        ItemManager.bring(q, "Fuel", "Campfire", false)
    end)
    if not ok then
        finishProbe(s, "Lỗi khởi tạo kiểm tra")
        warn("Tatsu QA", err)
        return "Không tạo được khu kiểm tra", false
    end
    s.checkReport = "Đang kiểm tra · 0/6"
    return "Đang kiểm tra 6 thao tác"
end
function Checks.update(s)
    if not s.probe then
        return
    end
    local ok, err = pcall(stepProbe, s)
    if not ok then
        finishProbe(s, "Lỗi kiểm tra · chưa hoàn tất")
        warn("Tatsu QA", err)
        note(s, "Lỗi kiểm tra · xem Output", true)
    end
end

function SettingsManager.stop(s)
    finishProbe(s, "Đã hủy kiểm tra")
    ItemManager.cancel(s)
    table.clear(s.due)
    table.clear(s.status)
    s.lock = nil
    for k, v in pairs(s.cfg) do
        if type(v) == "boolean" and k ~= "notify" and string.sub(k, 1, 4) ~= "sel_" then
            s.cfg[k] = false
        end
    end
    s.paused = true
    s.newCount = 0
    Avatar.apply(s)
    CombatManager.boxes(s)
end
function Core.destroy(s)
    if s.closed then
        return
    end
    SettingsManager.stop(s)
    s.closed = true
    Avatar.release(s, true)
    CleanupManager.clear(s.life)
    if s.world then
        s.world:Destroy()
    end
    table.clear(s.entities)
    table.clear(s.sites)
    table.clear(s.walls)
    s.saved = nil
    s.root = nil
    s.hum = nil
end
local function issue(s, key)
    if key == "check" then
        return Checks.start(s)
    end
    if key == "save" then
        s.saved = table.clone(s.cfg)
        return "Đã lưu trong phiên"
    elseif key == "load" then
        if not s.saved then
            return "Chưa có bản lưu", false
        end
        SettingsManager.stop(s)
        s.cfg = table.clone(s.saved)
        s.paused = false
        Avatar.apply(s)
        CombatManager.boxes(s)
        return "Đã nạp"
    elseif key == "stop" then
        SettingsManager.stop(s)
        return "Đã dừng tất cả"
    elseif key == "reset" then
        SettingsManager.stop(s)
        s.cfg = table.clone(defaults)
        s.saved = nil
        s.lastError = ""
        return "Đã đặt lại"
    elseif key == "unload" then
        Core.destroy(s)
        return "Đã gỡ"
    elseif key == "espOff" then
        clearEsp(s)
        return "Đã tắt đánh dấu"
    elseif key == "restore" then
        restorePlayer(s)
        return "Đã khôi phục"
    end
    if not inside(s, point(s)) then
        return "Chờ nhân vật trong sân", false
    end
    if key == "All" or key == "Selected" or (groups[key] and key ~= "Harvest") then
        return ItemManager.bring(s, key, s.cfg.dest, false)
    elseif key == "Pickup" then
        return "Đã nhặt " .. ItemManager.pickup(s, "All", 12, s.cfg.batch, false)
    elseif key == "Supply" or key == "respawn" then
        if s.clock < (s[key .. "At"] or 0) then
            return "Chờ 5 giây giữa hai lần", false
        end
        s[key .. "At"] = s.clock + 5
        if key == "Supply" then
            return "Vật mới · " .. World.supply(s)
        end
        local n = World.mobs(s)
        CombatManager.boxes(s)
        return "NPC mới · " .. n
    elseif key == "chop" then
        return TreeManager.strike(s, false)
    elseif key == "attack" then
        return CombatManager.strike(s, false, false)
    elseif key == "exercise" then
        s.hunger = math.max(0, s.hunger - 25)
        s.hum.Health = math.max(1, s.hum.Health - 25)
        return "Đã giảm chỉ số thử"
    elseif key:sub(1, 3) == "to_" then
        return TeleportManager.go(s, key:sub(4))
    end
    return "Chức năng chưa hỗ trợ", false
end
function SettingsManager.set(s, key, value)
    local def = defs[key]
    if not def or defaults[key] == nil then
        return false
    end
    local style, a = def[2], def[6]
    if style == "s" then
        if not finite(value) then
            return false
        end
        value = math.clamp(a[2] + math.floor((value - a[2]) / a[4] + 0.5) * a[4], a[2], a[3])
    elseif style == "d" then
        if type(value) ~= "string" or not table.find(a, value) then
            return false
        end
    elseif style ~= "t" or type(value) ~= "boolean" then
        return false
    end
    if movementJobs[key] and value then
        for k in pairs(movementJobs) do
            if k ~= key and s.cfg[k] then
                s.cfg[k] = false
                s.status[k] = "Nhường di chuyển"
            end
        end
    end
    if key == "target" and not value then
        s.lock = nil
    end
    s.cfg[key] = value
    s.status[key] = jobKeys[key] and (value and "Đã bật" or "Đã tắt") or nil
    if value == true and (jobKeys[key] or key == "watch") then
        s.paused = false
    end
    if
        key == "treeBox"
        or key == "mobBox"
        or key == "treeSize"
        or key == "mobSize"
        or key == "treeKind"
        or key == "mobKind"
        or key == "boss"
    then
        CombatManager.boxes(s)
    end
    if table.find(playerKeys, key) or key == "speed" or key == "power" then
        Avatar.apply(s)
    end
    return true
end
function Core.command(s, cmd, key, value)
    if s.closed then
        return false
    end
    if type(key) ~= "string" or #key > 40 or not defs[key] then
        note(s, "Lệnh không được hỗ trợ", true)
        return false
    end
    if cmd == "set" then
        if not SettingsManager.set(s, key, value) then
            note(s, "Giá trị không hợp lệ", true)
            return false
        end
        return true
    elseif cmd == "press" and defs[key][2] == "a" then
        local message, ok = issue(s, key)
        note(s, message, ok == false)
        return ok ~= false
    end
    note(s, "Sai loại thao tác", true)
    return false
end
local function environmentStep(s)
    local mature, stale = {}, {}
    for _, e in pairs(s.entities) do
        if not valid(s, e) then
            table.insert(stale, e)
        elseif e.role == "Sprout" and s.clock >= e.matures then
            table.insert(mature, e)
        end
    end
    for _, e in ipairs(stale) do
        World.remove(s, e)
    end
    for _, e in ipairs(mature) do
        local ground = onFloor(s, e.part.Position, 0)
        World.remove(s, e)
        World.add(s, "Tree", s.cfg.treeKind == "Birch" and "Birch" or "Pine", ground)
    end
    if s.clock >= (s.nextDrain or 5) then
        s.nextDrain = s.clock + 5
        s.heat = math.max(0, s.heat - 2)
        s.hunger = math.max(0, s.hunger - 3)
        FuelManager.sync(s)
        if point(s) then
            local enemy = near(s, function(e, d)
                return e.role == "Mob" and canHit(s, e) and d < 6
            end)
            local damage = (enemy and 6 or 0) + (s.hunger == 0 and 4 or 0)
            if damage > 0 then
                s.hum.Health = math.max(1, s.hum.Health - damage)
            end
        end
    end
    if s.newCount > 0 then
        if s.cfg.watch then
            note(s, "Phát hiện " .. s.newCount .. " vật mới")
        end
        s.newCount = 0
    end
    CombatManager.boxes(s)
end
function Core.tick(s, dt)
    if s.closed then
        return
    end
    s.clock += dt
    Avatar.step(s)
    Checks.update(s)
    ItemManager.verify(s)
    if s.paused then
        return
    end
    s.elapsed += dt
    if s.clock >= (s.nextEnv or 0) then
        s.nextEnv = s.clock + 0.5
        environmentStep(s)
    end
    if inside(s, point(s)) then
        for _, entry in ipairs(jobs) do
            job(s, entry)
        end
    end
end
local function bagText(s)
    local all = {}
    for _, k in ipairs(kinds) do
        if s.bag[k] > 0 then
            table.insert(all, names[k] .. " ×" .. s.bag[k])
        end
    end
    return #all > 0 and table.concat(all, "  ·  ") or "Túi trống"
end
function Core.snapshot(s)
    local r = s.receipts
    local hp = point(s) and math.floor(s.hum.Health) or 0
    local active = 0
    for k in pairs(jobKeys) do
        if s.cfg[k] then
            active += 1
        end
    end
    return {
        cfg = table.clone(s.cfg),
        status = table.clone(s.status),
        last = s.last,
        problem = s.problem,
        serial = s.serial,
        lastError = s.lastError,
        counts = ItemManager.counts(s),
        hp = hp,
        hunger = s.hunger,
        heat = s.heat,
        level = s.level,
        bag = bagText(s),
        mobs = MobManager.scan(s),
        lock = s.lock,
        day = s.elapsed % 135 < 90,
        stats = table.clone(r),
        checkReport = s.checkReport or "Chưa chạy · 6 phép thử trên vật mẫu",
        lastBatch = s.lastBatch or "",
        total = s.totals.done,
        failed = s.totals.failed,
        pending = #s.pending,
        discovered = s.discovered,
        paused = s.paused,
        active = active,
        registered = count(s),
        saved = s.saved ~= nil,
        savedCount = s.savedCount,
    }
end

-- Both the chat command and mobile entry point use the same server-side permission check.
local function plotName(id)
    return "ForestLab_" .. tostring(id)
end
local CHANNEL = "TatsuForestControl_v1"
local function permitted(run, plr, settings)
    local id = plr and plr.UserId
    if type(id) ~= "number" or id == 0 or id % 1 ~= 0 or (id < 0 and not run:IsStudio()) then
        return false
    end
    if game.CreatorType == Enum.CreatorType.User and game.CreatorId > 0 and id == game.CreatorId then
        return true
    end
    if not settings then
        return false
    end
    local source = settings:GetAttribute("AdminUserIds")
    if type(source) == "number" then
        return id == source
    end
    if type(source) ~= "string" or #source > 4096 then
        return false
    end
    for token in source:gmatch("[^,%s]+") do
        if token:match("^%-?%d+$") and tonumber(token) == id then
            return true
        end
    end
    return false
end

local function allow(bucket, now, rate, capacity)
    bucket.tokens = math.min(capacity, (bucket.tokens or capacity) + math.max(0, now - (bucket.at or now)) * rate)
    bucket.at = now
    if bucket.tokens < 1 then
        return false
    end
    bucket.tokens -= 1
    return true
end
local serverRunning = false
function Hub.startServer()
    local run = game:GetService("RunService")
    assert(run:IsServer(), "Server context required")
    local rs = game:GetService("ReplicatedStorage")
    local settings = game:GetService("ServerScriptService")
    local chat = game:GetService("TextChatService")
    local players = game:GetService("Players")
    if serverRunning or rs:FindFirstChild(CHANNEL) then
        return nil, "Forest Hub is already running"
    end
    local chatAvailable = true
    for _, command in ipairs(chat:GetChildren()) do
        if
            command:IsA("TextChatCommand")
            and (
                (command.PrimaryAlias or ""):lower() == "/forest"
                or (command.SecondaryAlias or ""):lower() == "/forest"
            )
        then
            warn("Tatsu · Lệnh /forest đã được sử dụng. Hãy bấm Mở Forest.")
            chatAvailable = false
            break
        end
    end
    local life = CleanupManager.new()
    local sessions, slots, limits = {}, {}, {}
    local bus = make("RemoteEvent", rs, { Name = CHANNEL })
    local command = chatAvailable
            and make(
                "TextChatCommand",
                chat,
                { Name = "TatsuForestCommand", PrimaryAlias = "/forest", Enabled = true }
            )
        or nil
    local syncLimits = {}
    local function grant(plr)
        local ok = plr.Parent == players and permitted(run, plr, settings)
        if plr.Parent == players then
            bus:FireClient(plr, "access", ok, Hub.version)
        end
        return ok
    end
    local function notice(plr, text)
        if bus.Parent and plr.Parent == players then
            bus:FireClient(plr, "notice", text)
        end
    end
    serverRunning = true
    local function dispose(plr, notify)
        local s = sessions[plr]
        if not s then
            return
        end
        sessions[plr] = nil
        slots[s.slot] = nil
        if notify and plr.Parent == players and bus.Parent then
            bus:FireClient(plr, "closed")
        end
        Core.destroy(s)
    end
    local function reserve()
        local origin = settings:GetAttribute("ForestOrigin")
        if typeof(origin) ~= "Vector3" then
            origin = V(0, 1200, 0)
        end
        for i = 1, 12 do
            if not slots[i] then
                local where = origin + V(240 * ((i - 1) % 4), 0, 240 * math.floor((i - 1) / 4))
                -- Skip areas occupied by parts of the host place. No original scenery is removed.
                local found = workspace:GetPartBoundsInBox(CFrame.new(where + V(0, 27, 0)), V(202, 64, 202))
                if #found == 0 then
                    return i, where
                end
            end
        end
        return nil
    end
    local function attach(plr)
        if sessions[plr] then
            bus:FireClient(plr, "open")
            return
        end
        local tag = plotName(plr.UserId)
        if workspace:FindFirstChild(tag) then
            notice(plr, "Tên sân đã được dùng. Báo quản trị viên kiểm tra Workspace.")
            return
        end
        local slot, where = reserve()
        if not slot then
            notice(plr, "Không còn chỗ đặt sân. Hãy thử lại sau.")
            return
        end
        local s = Core.new(workspace, where, tag)
        s.slot = slot
        slots[slot] = true
        sessions[plr] = s
        s.cmdBucket, s.dirBucket, s.infoBucket, s.controlBucket = {}, {}, {}, {}
        local ok, err = pcall(World.build, s)
        if not ok then
            warn("Tatsu · Lỗi tạo sân", err)
            dispose(plr, true)
            notice(plr, "Không tạo được sân. Xem Output máy chủ.")
            return
        end
        bus:FireClient(plr, "open")
    end
    local function launch(plr)
        if life.closed or not plr or plr.Parent ~= players then
            return
        end
        limits[plr] = limits[plr] or {}
        if not allow(limits[plr], os.clock(), 1, 3) then
            return
        end
        if not permitted(run, plr, settings) then
            dispose(plr, true)
            return
        end
        local ok, err = pcall(attach, plr)
        if not ok then
            warn("Tatsu · Lỗi mở", err)
            dispose(plr, true)
            notice(plr, "Không mở được sân. Xem Output máy chủ.")
        end
    end
    local function handleCommand(source, raw)
        if life.closed or not source or type(raw) ~= "string" or #raw > 64 then
            return
        end
        local plr = players:GetPlayerByUserId(source.UserId)
        if not plr or plr.Parent ~= players then
            return
        end
        if not permitted(run, plr, settings) then
            dispose(plr, true)
            return
        end
        local text = raw:lower():match("^%s*(.-)%s*$")
        if text == "/forest close" then
            dispose(plr, true)
        elseif text == "/forest stop" then
            local s = sessions[plr]
            if s then
                Core.command(s, "press", "stop")
                s.dirty = true
            end
        elseif text == "/forest" then
            launch(plr)
        end
    end
    if command then
        CleanupManager.on(life, command.Triggered, handleCommand)
    end
    local function recheck()
        for _, plr in ipairs(players:GetPlayers()) do
            if not grant(plr) then
                dispose(plr, true)
            end
        end
    end
    CleanupManager.on(life, settings:GetAttributeChangedSignal("AdminUserIds"), recheck)

    local function emit(plr, s)
        if s.closed or not s.ready or not plr.Parent then
            return
        end
        bus:FireClient(plr, "state", Core.snapshot(s))
        s.emitAfter = s.clock + 0.65
    end
    local function receive(plr, cmd, key, value)
        if type(cmd) ~= "string" or #cmd > 12 then
            return
        end
        if life.closed or plr.Parent ~= players then
            return
        end
        if cmd == "launch" then
            if key == Hub.version then
                launch(plr)
            end
            return
        end
        if cmd == "sync" then
            syncLimits[plr] = syncLimits[plr] or {}
            if not allow(syncLimits[plr], os.clock(), 1, 2) then
                return
            end
            if grant(plr) and sessions[plr] then
                bus:FireClient(plr, "open")
            end
            return
        end
        local s = sessions[plr]
        if not s or s.closed then
            return
        end
        if plr.Parent ~= players or not permitted(run, plr, settings) then
            dispose(plr, true)
            return
        end
        if cmd == "hello" then
            if key ~= Hub.version then
                dispose(plr, true)
                notice(plr, "Cần cùng phiên bản máy chủ và giao diện.")
                return
            end
            if allow(s.infoBucket, s.clock, 1, 2) then
                s.ready = true
                emit(plr, s)
            end
            return
        end
        if not s.ready then
            if cmd == "press" and key == "unload" then
                dispose(plr, true)
            end
            return
        end
        if cmd == "dir" then
            if s.cfg.fly and allow(s.dirBucket, s.clock, 11, 3) and finite(key) and finite(value) then
                local d = V(key, 0, value)
                s.dir = d.Magnitude > 1 and d.Unit or d
                s.dirAt = s.clock
            end
            return
        end
        if cmd == "press" and (key == "stop" or key == "unload") then
            if not allow(s.controlBucket, s.clock, 2, 4) then
                return
            end
        elseif not allow(s.cmdBucket, s.clock, 8, 12) then
            if s.clock >= (s.throttleAt or 0) then
                note(s, "Thao tác quá nhanh", true)
                s.throttleAt = s.clock + 1
            end
            return
        end
        if cmd == "jump" then
            Avatar.jump(s)
            return
        end
        if cmd ~= "set" and cmd ~= "press" then
            return
        end
        local ok, err = pcall(Core.command, s, cmd, key, value)
        if not ok then
            note(s, "Lỗi lệnh · " .. string.sub(tostring(err), 1, 120), true)
        end
        if s.closed then
            dispose(plr, true)
        else
            s.dirty = true
        end
    end
    CleanupManager.on(life, players.PlayerRemoving, function(plr)
        limits[plr] = nil
        syncLimits[plr] = nil
        dispose(plr, false)
    end)
    CleanupManager.on(life, bus.OnServerEvent, receive)
    local accum = 0
    local function stepSession(plr, s, dt)
        if not s.world.Parent or plr.Parent ~= players then
            dispose(plr, true)
            return
        end
        if not s.ready then
            s.clock += dt
            if s.clock >= 20 then
                dispose(plr, true)
                notice(plr, "Hết giờ kết nối. Kiểm tra LocalScript rồi mở lại.")
            end
            return
        end
        local char = plr.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if root and hum and (root ~= s.root or hum ~= s.hum) and hum.Health > 0 then
            Avatar.bind(s, root, hum)
        elseif not root and s.root then
            Avatar.release(s, false)
            s.root = nil
            s.hum = nil
        end
        Core.tick(s, dt)
        if s.dirty or s.clock >= (s.emitAfter or 0) then
            s.dirty = false
            emit(plr, s)
        end
    end
    CleanupManager.on(life, run.Heartbeat, function(dt)
        accum += dt
        if accum < 0.1 then
            return
        end
        local delta = math.min(accum, 0.5)
        accum = 0
        for plr, s in pairs(sessions) do
            local ok, err = pcall(stepSession, plr, s, delta)
            if not ok then
                warn("Forest session halted", err)
                dispose(plr, true)
                notice(plr, "Sân thử đã ngừng do lỗi. Xem Output trên máy chủ.")
            end
        end
    end)
    return function()
        if life.closed then
            return
        end
        CleanupManager.clear(life)
        for plr in pairs(table.clone(sessions)) do
            dispose(plr, true)
        end
        table.clear(limits)
        table.clear(syncLimits)
        if command then
            command:Destroy()
        end
        bus:Destroy()
        serverRunning = false
    end
end

-- ESPManager. Local labels and outlines are purely informational.
local labelColors = {
    Tree = rgb(124, 230, 156),
    Mob = rgb(255, 138, 123),
    Chest = gold,
    Item = rgb(251, 219, 159),
    Child = rgb(133, 205, 255),
    Player = rgb(185, 173, 255),
}
local function prune(map, keep)
    for object, adornment in pairs(map) do
        if not keep[object] or not object.Parent or not adornment.Parent then
            adornment:Destroy()
            map[object] = nil
        end
    end
end
function ESPManager.clear(u)
    prune(u.labels, {})
    prune(u.outlines, {})
end
function ESPManager.refresh(u)
    local c = u.state.cfg
    local p = u.player
    local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
    if not root or not u.world or not u.world.Parent then
        ESPManager.clear(u)
        return
    end
    local list, boxes, keep = {}, {}, {}
    local function candidate(o, role, title)
        local distance = (o.Position - root.Position).Magnitude
        if distance <= c.espRange then
            table.insert(list, { o, role, title, distance })
        end
    end
    local wants = c.espTree or c.espMob or c.espItem or c.espResource or c.espChest or c.espChild
    if wants or c.treeBox or c.mobBox then
        for _, o in ipairs(u.world:GetChildren()) do
            if not o:IsA("BasePart") then
                continue
            end
            local role = o:GetAttribute("Role")
            if
                o:GetAttribute("Expanded")
                and (c.treeBox or c.mobBox)
                and (o.Position - root.Position).Magnitude <= c.espRange
            then
                if not u.outlines[o] or not u.outlines[o].Parent then
                    u.outlines[o] = make("SelectionBox", u.gui, {
                        Adornee = o,
                        Color3 = rgb(101, 222, 162),
                        LineThickness = 0.045,
                        SurfaceTransparency = 0.96,
                    })
                end
                boxes[o] = true
            elseif role and labelColors[role] then
                local target = c.target and role == "Mob" and u.state.lock == o:GetAttribute("Key")
                if c["esp" .. role] or (role == "Item" and c.espResource and o:GetAttribute("Resource")) then
                    candidate(o, role, (target and "◎ " or "") .. (o:GetAttribute("Label") or o.Name))
                end
            end
        end
    end
    if c.espPlayer then
        for _, other in ipairs(u.players:GetPlayers()) do
            local o = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
            if other ~= p and o then
                candidate(o, "Player", other.DisplayName)
            end
        end
    end
    table.sort(list, function(a, b)
        return a[4] < b[4]
    end)
    for i = 1, math.min(#list, 40) do
        local row = list[i]
        local o, role = row[1], row[2]
        local bill = u.labels[o]
        if not bill or not bill.Parent then
            bill = make("BillboardGui", u.gui, {
                Name = "ForestLabel",
                Adornee = o,
                Size = UDim2.fromOffset(166, 24),
                StudsOffset = V(0, o.Size.Y / 2 + 1.25, 0),
                AlwaysOnTop = true,
            })
            make("TextLabel", bill, {
                Name = "Title",
                Size = UDim2.fromScale(1, 1),
                Font = Enum.Font.GothamMedium,
                BackgroundTransparency = 0.22,
                BackgroundColor3 = rgb(13, 25, 22),
                TextColor3 = labelColors[role],
                TextSize = 13,
            })
            u.labels[o] = bill
        end
        bill.Title.Text = ("%s · %d st"):format(row[3], math.floor(row[4] + 0.5))
        keep[o] = true
    end
    prune(u.labels, keep)
    prune(u.outlines, boxes)
end
function PerformanceManager.apply(u, c)
    local l = u.lighting
    if not u.original then
        local a = l:FindFirstChildOfClass("Atmosphere")
        u.original = {
            ambient = l.Ambient,
            outdoor = l.OutdoorAmbient,
            bright = l.Brightness,
            shadows = l.GlobalShadows,
            start = l.FogStart,
            finish = l.FogEnd,
            air = a,
            density = a and a.Density,
            haze = a and a.Haze,
        }
    end
    local b = u.original
    l.Ambient = c.bright and rgb(208, 217, 215) or b.ambient
    l.OutdoorAmbient = c.bright and rgb(212, 225, 226) or b.outdoor
    l.Brightness = c.bright and 3 or b.bright
    l.GlobalShadows = b.shadows and not c.fps
    l.FogEnd = c.fog and 100000 or b.finish
    l.FogStart = c.fog and 99000 or b.start
    if b.air and b.air.Parent then
        b.air.Density = c.fog and 0 or b.density
        b.air.Haze = c.fog and 0 or b.haze
    end
end

-- UI: native Roblox components, one scrolling column, one shared pointer listener.
local dark = rgb(12, 19, 18)
local panel = rgb(19, 29, 27)
local card = rgb(27, 41, 38)
local stroke = rgb(43, 64, 57)
local white = rgb(232, 244, 238)
local muted = rgb(168, 194, 183)
local warnColor = rgb(255, 153, 136)
local palette = { Fern = rgb(101, 229, 154), Lime = rgb(191, 233, 108), Mint = rgb(102, 226, 211) }
local offset = UDim2.fromOffset
local rect = UDim2.new
local function corner(o, r)
    make("UICorner", o, { CornerRadius = UDim.new(0, r or 9) })
    return o
end
local function frame(parent, color, size, pos)
    return make(
        "Frame",
        parent,
        { BackgroundColor3 = color, BorderSizePixel = 0, Size = size, Position = pos or offset(0, 0) }
    )
end
local function label(parent, text, size, pos, fontSize, color)
    return make("TextLabel", parent, {
        Text = text,
        BackgroundTransparency = 1,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = color or white,
        TextSize = fontSize or 14,
        Font = Enum.Font.GothamMedium,
        Size = size,
        Position = pos or offset(0, 0),
        BorderSizePixel = 0,
    })
end
local function button(parent, text, size, pos, bg, fg, sz)
    return corner(
        make("TextButton", parent, {
            Text = text,
            Size = size,
            Position = pos or offset(0, 0),
            BackgroundColor3 = bg,
            TextColor3 = fg,
            TextSize = sz or 14,
            TextWrapped = true,
            BorderSizePixel = 0,
            Font = Enum.Font.GothamBold,
            AutoButtonColor = true,
        }),
        8
    )
end
local function scroll(parent, pos, size)
    local o = make("ScrollingFrame", parent, {
        Size = size,
        Position = pos,
        BackgroundTransparency = 1,
        CanvasSize = offset(0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 3,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarImageColor3 = muted,
        BorderSizePixel = 0,
    })
    make("UIListLayout", o, { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) })
    make("UIPadding", o, { PaddingBottom = UDim.new(0, 12), PaddingRight = UDim.new(0, 5) })
    return o
end
local accents = {}
for basic, letters in pairs({
    a = "àáạảãâầấậẩẫăằắặẳẵÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴ",
    e = "èéẹẻẽêềếệểễÈÉẸẺẼÊỀẾỆỂỄ",
    i = "ìíịỉĩÌÍỊỈĨ",
    o = "òóọỏõôồốộổỗơờớợởỡÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠ",
    u = "ùúụủũưừứựửữÙÚỤỦŨƯỪỨỰỬỮ",
    y = "ỳýỵỷỹỲÝỴỶỸ",
    d = "đĐ",
}) do
    for _, cp in utf8.codes(letters) do
        accents[utf8.char(cp)] = basic
    end
end
local function fold(str)
    return (string.lower(str):gsub(utf8.charpattern, accents))
end
local function rowMatches(row, q)
    return string.find(fold(row[4] .. " " .. row[5] .. " " .. row[3]), q, 1, true) ~= nil
end
local function pointer(input)
    return input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseButton1
end
local function tracking(input, ref)
    return input == ref
        or (
            ref.UserInputType == Enum.UserInputType.MouseButton1
            and input.UserInputType == Enum.UserInputType.MouseMovement
        )
end
local function post(u, action, key, value)
    if not u.closed and u.bus.Parent then
        u.bus:FireServer(action, key, value)
    end
end
local function listen(u, signal, fn)
    CleanupManager.on(u.page, signal, fn)
end
local function nextBlock(u, o)
    u.order += 1
    o.LayoutOrder = u.order
    table.insert(u.blocks, o)
    return o
end
local function cardText(u, text)
    local bg = nextBlock(u, corner(frame(u.body, panel, rect(1, 0, 0, 0))))
    bg.AutomaticSize = Enum.AutomaticSize.Y
    make("UIPadding", bg, {
        PaddingLeft = UDim.new(0, 11),
        PaddingRight = UDim.new(0, 11),
        PaddingTop = UDim.new(0, 10),
        PaddingBottom = UDim.new(0, 10),
    })
    local t = label(bg, text, rect(1, 0, 0, 0), offset(0, 0), 13, muted)
    t.AutomaticSize = Enum.AutomaticSize.Y
    t.LineHeight = 1.18
    return t
end
local function section(u, text)
    local l = nextBlock(u, label(u.body, text, rect(1, 0, 0, 32), offset(0, 0), 13, u.accent))
    table.insert(u.titles, l)
end
local function sliderAt(u, x)
    local z = u.slide
    if not z then
        return
    end
    local f = math.clamp((x - z.hit.AbsolutePosition.X) / math.max(1, z.hit.AbsoluteSize.X), 0, 1)
    local a = z.row[6]
    z.want = math.clamp(a[2] + math.floor(f * (a[3] - a[2]) / a[4] + 0.5) * a[4], a[2], a[3])
    z.show(z.want)
end
local function buildControl(u, row)
    local style, k, title, a = row[2], row[3], row[4], row[6]
    local c = { row = row }
    table.insert(u.controls, c)
    local h = style == "s" and 86 or style == "d" and 85 or (jobKeys[k] and 68 or 50)
    local bg = nextBlock(u, corner(frame(u.body, card, rect(1, 0, 0, h))))
    bg.Name = k
    if style == "a" or style == "t" then
        local hit = button(bg, "", rect(1, 0, 1, 0), offset(0, 0), card, white)
        c.label = label(hit, title, rect(1, -84, 0, 46), offset(11, 2), 14, k == "unload" and warnColor or white)
        if style == "t" then
            c.tag = corner(frame(hit, stroke, offset(56, 28), rect(1, -65, 0, 11)), 14)
            c.flag = label(c.tag, "", rect(1, 0, 1, 0), nil, 12)
            c.flag.TextXAlignment = Enum.TextXAlignment.Center
            if jobKeys[k] then
                c.status = label(hit, "", rect(1, -20, 0, 22), offset(11, 42), 12, muted)
            end
        else
            c.go = label(hit, "→", offset(46, 38), rect(1, -56, 0, 6), 20, u.accent)
            c.go.TextXAlignment = Enum.TextXAlignment.Center
            if k == "Fuel" or k == "All" then
                c.label.Font = Enum.Font.GothamBold
            end
        end
        listen(u, hit.Activated, function()
            if style == "t" then
                post(u, "set", k, not u.state.cfg[k])
            else
                post(u, "press", k)
            end
        end)
    elseif style == "d" then
        label(bg, title, rect(1, -20, 0, 35), offset(10, 0), 14)
        c.picker = button(bg, "", rect(1, -18, 0, 40), offset(9, 36), stroke, white, 13)
        c.options = {}
        local function close()
            bg.Size = rect(1, 0, 0, h)
            for _, b in ipairs(c.options) do
                b.Visible = false
            end
        end
        for i, val in ipairs(a) do
            local v = val
            local choice = button(bg, names[v] or v, rect(1, -18, 0, 40), offset(9, 36 + i * 45), dark, muted, 13)
            choice.Visible = false
            table.insert(c.options, choice)
            listen(u, choice.Activated, function()
                close()
                post(u, "set", k, v)
            end)
        end
        listen(u, c.picker.Activated, function()
            if c.options[1].Visible then
                close()
                return
            end
            bg.Size = rect(1, 0, 0, h + 45 * #c.options)
            for _, b in ipairs(c.options) do
                b.Visible = true
            end
        end)
    elseif style == "s" then
        label(bg, title, rect(1, -76, 0, 38), offset(10, 0), 13)
        local value = label(bg, "", offset(58, 38), rect(1, -69, 0, 0), 14, u.accent)
        value.TextXAlignment = Enum.TextXAlignment.Right
        local minus = button(bg, "−", offset(40, 40), offset(6, 39), stroke, white, 20)
        local plus = button(bg, "+", offset(40, 40), rect(1, -46, 0, 39), stroke, white, 20)
        local hit = frame(bg, card, rect(1, -114, 0, 42), offset(57, 38))
        hit.Active = true
        local rail = corner(frame(hit, stroke, rect(1, 0, 0, 6), offset(0, 18)), 3)
        local fill = corner(frame(rail, u.accent, rect(0, 0, 1, 0)), 3)
        local dot = corner(frame(rail, white, offset(14, 14)), 7)
        c.show = function(v)
            local f = (v - a[2]) / (a[3] - a[2])
            fill.Size = rect(f, 0, 1, 0)
            fill.BackgroundColor3 = u.accent
            dot.Position = rect(f, -7, 0, -4)
            value.Text = tostring(v)
            value.TextColor3 = u.accent
        end
        listen(u, minus.Activated, function()
            post(u, "set", k, u.state.cfg[k] - a[4])
        end)
        listen(u, plus.Activated, function()
            post(u, "set", k, u.state.cfg[k] + a[4])
        end)
        listen(u, hit.InputBegan, function(input)
            if pointer(input) then
                u.slide = { row = row, ref = input, hit = hit, show = c.show }
                u.body.ScrollingEnabled = false
                sliderAt(u, input.Position.X)
            end
        end)
    end
end
local function detail(u)
    local d = u.state
    local r = d.stats
    if u.query ~= "" then
        return "Tìm theo tên lệnh hoặc vật phẩm. Chạm tên vật để chọn nhiều loại."
    end
    if u.tab == 1 then
        return ("Trong vùng  %d vật  ·  %d nhiên liệu\nLượt tay  %d thấy  /  %d gửi  /  %d tới\nBỏ qua %d  ·  Lỗi %d  ·  Hủy %d\nCả phiên  %d tới  ·  %d chờ  ·  %d lỗi"):format(
            d.counts.All,
            d.counts.Fuel,
            r.found,
            r.sent,
            r.done,
            r.skip,
            r.failed,
            r.canceled or 0,
            d.total,
            d.pending,
            d.failed
        ) .. (d.lastBatch ~= "" and ("\nLượt đã kiểm tra  " .. d.lastBatch) or "")
    elseif u.tab == 2 then
        return "Khung xanh minh họa vùng chặt. Kiểm tra HP của cây ở máy chủ. Cây con mọc sau 6 giây.\n"
            .. d.bag
    elseif u.tab == 3 then
        return "Mục tiêu trong sân\n"
            .. (d.mobs ~= "" and d.mobs or "Đã hết quái. Tạo lại đợt phía dưới.")
    elseif u.tab == 4 then
        return ("Nhiệt %d/%d  ·  Bếp cấp %d\nĐưa đến bếp và nạp lửa là hai bước riêng.\n%s"):format(
            d.heat,
            d.level * 100,
            d.level,
            d.bag
        )
    elseif u.tab == 5 then
        return ("Đã cứu %d  ·  %s\nTự chiến đấu, khai thác cây và dọn đồn thay phiên điều khiển di chuyển.\n%s"):format(
            d.savedCount,
            d.day and "Ban ngày" or "Ban đêm",
            d.bag
        )
    elseif u.tab == 6 then
        return ("Máu %d  ·  Độ no %d%%\n%s"):format(d.hp, d.hunger, d.bag)
    elseif u.tab == 7 then
        return "Hiện tên và khoảng cách cho tối đa 40 đối tượng gần nhất. Khung nhận đòn thuộc thẻ Cây và Chiến đấu."
    elseif u.tab == 8 then
        return "Chỉ đi tới đối tượng còn tồn tại trong sân của bạn. Khoảng cách tính bằng stud."
    elseif u.tab == 9 then
        return "Khi bay, dùng cần di chuyển và thanh độ cao. Xuyên tường chỉ áp dụng với các tường thử."
    else
        return ("Forest %s   ·   %d tác vụ   ·   %s\n%s\nLỗi gần nhất  %s"):format(
            Hub.version,
            d.active,
            d.saved and "Đã lưu trong phiên" or "Chưa lưu",
            d.checkReport,
            d.lastError ~= "" and d.lastError or "Không có"
        )
    end
end
local compact = { "Đồ", "Cây", "Quái", "Lửa", "Gom", "Sống", "ESP", "Đi", "Mình", "Đặt" }
function UI.refresh(u)
    local d = u.state
    local cfg = d.cfg
    u.accent = palette[cfg.theme] or palette.Fern
    u.brand.TextColor3 = u.accent
    u.mini.BackgroundColor3 = u.accent
    u.heading.Text = u.query ~= "" and "Kết quả tìm kiếm" or tabs[u.tab][2]
    u.info.Text = (u.width < 480 and u.query == "" and (tabs[u.tab][2] .. "\n") or "") .. detail(u)
    local small = u.width < 530
    for i, b in ipairs(u.nav) do
        b.Text = small and (tabs[i][4] .. "\n" .. compact[i]) or (" %s  %s"):format(tabs[i][4], tabs[i][2])
        b.TextXAlignment = small and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left
        b.BackgroundColor3 = u.tab == i and u.accent or panel
        b.TextColor3 = u.tab == i and dark or muted
    end
    for _, t in ipairs(u.titles) do
        t.TextColor3 = u.accent
    end
    for _, c in ipairs(u.controls) do
        local k = c.row[3]
        if c.tag then
            local enabled = cfg[k]
            c.tag.BackgroundColor3 = enabled and u.accent or stroke
            c.flag.Text = enabled and "BẬT" or "TẮT"
            c.flag.TextColor3 = enabled and dark or muted
            if c.status then
                c.status.Text = d.status[k] or "Đã tắt"
            end
            if k:sub(1, 4) == "sel_" then
                c.label.Text = c.row[4] .. "  ·  " .. (d.counts[k:sub(5)] or 0)
            end
        elseif c.go then
            c.go.TextColor3 = u.accent
            if k == "Fuel" or k == "All" then
                c.label.TextColor3 = u.accent
            end
        elseif c.show then
            if not u.slide or u.slide.row ~= c.row then
                c.show(cfg[k])
            end
        elseif c.picker then
            c.picker.Text = (names[cfg[k]] or cfg[k]) .. "   ▾"
        end
    end
    u.vitals.Text = ("HP %d   ·   No %d%%   ·   Lửa %d"):format(d.hp, d.hunger, d.heat)
    if d.serial ~= u.serial then
        u.serial = d.serial
        u.untilAt = u.clock + 3.5
    end
    if d.problem or (cfg.notify and u.clock < u.untilAt) then
        u.footer.Text = d.last
        u.footer.TextColor3 = d.problem and warnColor or u.accent
    else
        u.footer.Text = ("%s   ·   %d tác vụ   ·   %d FPS"):format(
            d.paused and "Đã dừng" or "Sân thử",
            d.active,
            u.fps
        )
        u.footer.TextColor3 = muted
    end
end
function UI.populate(u)
    if u.page then
        CleanupManager.clear(u.page)
    end
    for _, o in ipairs(u.blocks) do
        o:Destroy()
    end
    u.page = CleanupManager.new()
    u.blocks = {}
    u.titles = {}
    u.controls = {}
    u.slide = nil
    u.order = 0
    u.body.ScrollingEnabled = true
    u.body.CanvasPosition = Vector2.new(0, 0)
    u.query = fold(u.search.Text):match("^%s*(.-)%s*$")
    u.info = cardText(u, "")
    local lastTab = 0
    local shown = {}
    for _, r in ipairs(rows) do
        local here = u.query == "" and r[1] == u.tab
        if r[2] == "m" then
            local showHeader = false
            for _, name in ipairs(kinds) do
                local row = defs["sel_" .. name]
                if here or (u.query ~= "" and (rowMatches(row, u.query) or rowMatches(r, u.query))) then
                    if not showHeader then
                        section(u, "CHỌN NHIỀU LOẠI")
                        showHeader = true
                    end
                    buildControl(u, row)
                end
            end
        elseif here or (u.query ~= "" and rowMatches(r, u.query) and not shown[r[3]]) then
            if u.query ~= "" and lastTab ~= r[1] then
                section(u, tabs[r[1]][2])
                lastTab = r[1]
            end
            buildControl(u, r)
            shown[r[3]] = true
        end
    end
    if #u.controls == 0 then
        cardText(u, "Không tìm thấy. Thử “gỗ”, “fuel” hoặc tên một lệnh.")
    end
    UI.refresh(u)
end

local function placeWindow(u, x, y)
    local bounds = u.gui.AbsoluteSize
    u.x = math.clamp(x, 0, math.max(0, bounds.X - u.width))
    u.y = math.clamp(y, 0, math.max(0, bounds.Y - u.height))
    u.win.Position = offset(u.x, u.y)
    u.mini.Position =
        offset(math.clamp(u.x, 0, math.max(0, bounds.X - 118)), math.clamp(u.y, 0, math.max(0, bounds.Y - 44)))
end
local function fit(u)
    local bounds = u.gui.AbsoluteSize
    local w, h = math.min(760, math.max(1, bounds.X - 12)), math.min(600, math.max(1, bounds.Y - 12))
    u.width = w
    u.height = h
    local side = w < 530 and 54 or 146
    u.win.Size = offset(w, h)
    u.side.Size = rect(0, side, 1, -105)
    u.body.Position = offset(side + 14, 96)
    u.body.Size = rect(1, -side - 21, 1, -137)
    u.search.Position = offset(side + 14, 50)
    u.search.Size = rect(1, -side - 25, 0, 39)
    u.heading.Size = rect(1, -265, 0, 40)
    u.heading.Visible = w >= 480
    u.vitals.Size = rect(0, math.min(232, w - 22), 0, 30)
    u.vitals.Position = rect(1, -math.min(232, w - 22) - 10, 1, -35)
    u.vitals.Visible = w >= 520
    u.footer.Size = rect(1, w >= 520 and -260 or -20, 0, 36)
    placeWindow(u, (bounds.X - w) * 0.5, (bounds.Y - h) * 0.5)
    if u.info then
        UI.refresh(u)
    end
end
function UI.build(u)
    u.gui = make("ScreenGui", u.playerGui, {
        Name = "ForestHubPanel",
        ResetOnSpawn = false,
        DisplayOrder = 11,
        ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    local function on(sig, fn)
        return CleanupManager.on(u.life, sig, fn)
    end
    u.win = corner(frame(u.gui, dark, offset(610, 500)), 14)
    make("UIStroke", u.win, { Color = stroke, Thickness = 1.5 })
    local grip = frame(u.win, dark, rect(1, -137, 0, 43), offset(7, 3))
    grip.Active = true
    u.brand = label(grip, "▲  Forest Hub", offset(137, 40), offset(5, 0), 16, u.accent)
    u.brand.Font = Enum.Font.GothamBold
    u.heading = label(grip, "", offset(164, 40), offset(144, 0), 15, white)
    local stop = button(u.win, "Dừng", offset(72, 38), rect(1, -124, 0, 5), rgb(63, 38, 35), warnColor, 13)
    local shrink = button(u.win, "−", offset(40, 38), rect(1, -46, 0, 5), card, white, 20)
    u.mini = button(u.gui, "▲  Mở Hub", offset(118, 44), offset(6, 6), u.accent, dark)
    u.mini.Visible = false
    u.side = scroll(u.win, offset(7, 50), offset(138, 421))
    u.search = corner(make("TextBox", u.win, {
        Name = "Search",
        Text = "",
        ClearTextOnFocus = false,
        PlaceholderText = "Tìm lệnh, tên vật…",
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = white,
        PlaceholderColor3 = muted,
        Font = Enum.Font.Gotham,
        TextSize = 14,
        BorderSizePixel = 0,
        BackgroundColor3 = card,
    }))
    make("UIPadding", u.search, { PaddingLeft = UDim.new(0, 11), PaddingRight = UDim.new(0, 9) })
    u.body = scroll(u.win, offset(155, 96), offset(443, 353))
    u.footer = label(u.win, "Đang kết nối…", offset(220, 38), rect(0, 11, 1, -39), 12, muted)
    u.footer.TextTruncate = Enum.TextTruncate.AtEnd
    u.vitals = label(u.win, "", offset(230, 30), rect(1, -245, 1, -35), 12, muted)
    u.vitals.TextXAlignment = Enum.TextXAlignment.Right
    for i = 1, #tabs do
        local index = i
        local nav = button(u.side, tabs[i][2], rect(1, 0, 0, 44), nil, panel, white, 13)
        nav.LayoutOrder = i
        u.nav[i] = nav
        on(nav.Activated, function()
            u.tab = index
            u.search.Text = ""
            u.searchAt = nil
            UI.populate(u)
        end)
    end
    on(stop.Activated, function()
        post(u, "press", "stop")
    end)
    on(shrink.Activated, function()
        u.win.Visible = false
        u.mini.Visible = true
    end)
    on(u.mini.Activated, function()
        u.mini.Visible = false
        u.win.Visible = true
    end)
    on(u.gui:GetPropertyChangedSignal("AbsoluteSize"), function()
        fit(u)
    end)
    on(u.search:GetPropertyChangedSignal("Text"), function()
        u.searchAt = u.clock + 0.16
    end)
    on(grip.InputBegan, function(input)
        if pointer(input) then
            u.drag = { ref = input, x = input.Position.X - u.x, y = input.Position.Y - u.y }
        end
    end)
    on(u.input.InputChanged, function(input)
        if u.drag and tracking(input, u.drag.ref) then
            placeWindow(u, input.Position.X - u.drag.x, input.Position.Y - u.drag.y)
        end
        if u.slide and tracking(input, u.slide.ref) then
            sliderAt(u, input.Position.X)
        end
    end)
    on(u.input.InputEnded, function(input)
        if u.drag and input == u.drag.ref then
            u.drag = nil
        end
        if u.slide and input == u.slide.ref then
            local drag = u.slide
            u.slide = nil
            u.body.ScrollingEnabled = true
            if drag.want then
                post(u, "set", drag.row[3], drag.want)
            end
        end
    end)
    on(u.input.JumpRequest, function()
        if u.state.cfg.multiJump and u.clock >= u.jumpAt and not u.input:GetFocusedTextBox() then
            u.jumpAt = u.clock + 0.28
            post(u, "jump")
        end
    end)
    fit(u)
    UI.populate(u)
end
local clientRunning = false
local function openPanel(pg, bus)
    local run = game:GetService("RunService")
    local players = game:GetService("Players")
    local p = players.LocalPlayer
    local plot = workspace:FindFirstChild(plotName(p.UserId))
    if clientRunning or pg:FindFirstChild("ForestHubPanel") then
        return nil, "Already running"
    end
    clientRunning = true
    local u = {
        player = p,
        playerGui = pg,
        players = players,
        world = plot,
        bus = bus,
        input = game:GetService("UserInputService"),
        lighting = game:GetService("Lighting"),
        life = CleanupManager.new(),
        labels = {},
        outlines = {},
        nav = {},
        blocks = {},
        tab = 1,
        accent = palette.Fern,
        clock = 0,
        fps = 0,
        frames = 0,
        since = 0,
        jumpAt = 0,
        espAt = 0,
        dirAt = 0,
        helloAt = 1,
        closed = false,
        serial = -1,
        untilAt = 0,
        query = "",
    }
    local function close()
        if u.closed then
            return
        end
        u.closed = true
        clientRunning = false
        if u.page then
            CleanupManager.clear(u.page)
        end
        CleanupManager.clear(u.life)
        ESPManager.clear(u)
        if u.original then
            PerformanceManager.apply(u, defaults)
        end
        if u.gui then
            u.gui:Destroy()
        end
    end
    local function receive(code, state)
        if u.closed then
            return
        end
        if code == "closed" then
            close()
            return
        end
        if code ~= "state" or type(state) ~= "table" then
            return
        end
        local prev = u.state and u.state.cfg
        u.state = state
        local c = state.cfg
        if not u.gui then
            UI.build(u)
        else
            UI.refresh(u)
        end
        if not prev or prev.bright ~= c.bright or prev.fog ~= c.fog or prev.fps ~= c.fps then
            PerformanceManager.apply(u, c)
        end
        u.espAt = 0
    end
    local function update(dt)
        u.clock += dt
        if not bus.Parent or (u.gui and not u.gui.Parent) then
            if bus.Parent then
                bus:FireServer("press", "unload")
            end
            close()
            return
        end
        -- Streaming may deliver the plot only after the character has moved near it.
        if not u.world or not u.world.Parent then
            u.world = workspace:FindFirstChild(plotName(p.UserId))
        end
        if not u.state then
            if u.clock > 12 then
                warn("Forest Hub · Hết thời gian kết nối")
                bus:FireServer("press", "unload")
                close()
            elseif u.clock >= u.helloAt then
                u.helloAt = u.clock + 2
                bus:FireServer("hello", Hub.version)
            end
            return
        end
        u.frames += 1
        if u.clock - u.since >= 1 then
            u.fps = math.floor(u.frames / (u.clock - u.since) + 0.5)
            u.frames = 0
            u.since = u.clock
        end
        if u.searchAt and u.clock >= u.searchAt then
            u.searchAt = nil
            UI.populate(u)
        end
        if u.clock >= u.espAt then
            ESPManager.refresh(u)
            u.espAt = u.clock + (u.state.cfg.fps and 0.62 or 0.28)
        end
        if u.state.cfg.fly and u.clock >= u.dirAt then
            u.dirAt = u.clock + 0.12
            local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
            if hum then
                post(u, "dir", hum.MoveDirection.X, hum.MoveDirection.Z)
            end
        end
    end
    local function guarded(fn, ...)
        local ok, err = pcall(fn, ...)
        if not ok then
            warn("Forest UI", err)
            if bus.Parent then
                bus:FireServer("press", "unload")
            end
            close()
        end
    end
    CleanupManager.on(u.life, bus.OnClientEvent, function(...)
        guarded(receive, ...)
    end)
    CleanupManager.on(u.life, run.Heartbeat, function(dt)
        guarded(update, dt)
    end)
    bus:FireServer("hello", Hub.version)
    local function show()
        if not u.closed and u.win then
            u.win.Visible = true
            u.mini.Visible = false
        end
    end
    return close, show
end

-- Shown only after this client has received permission from the server.
local function mountLauncher(pg, bus, life)
    local gui = make("ScreenGui", pg, {
        Name = "TatsuLauncher",
        ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
        DisplayOrder = 10,
        ResetOnSpawn = false,
        Enabled = false,
    })
    local launch = button(gui, "▲  Mở Forest", offset(126, 46), rect(1, -137, 0, 12), palette.Fern, dark, 14)
    launch.Name = "OpenForest"
    local tip = label(gui, "", rect(1, -22, 0, 50), offset(11, 63), 13, white)
    tip.Name = "Message"
    tip.BackgroundTransparency = 0.07
    tip.BackgroundColor3 = panel
    tip.TextXAlignment = Enum.TextXAlignment.Center
    tip.Visible = false
    corner(tip, 8)
    local granted = false
    local busy = false
    local compatible = true
    local nextTap = 0
    local function refresh()
        gui.Enabled = granted and not busy
        launch.Text = compatible and "▲  Mở Forest" or "Khác phiên bản"
    end
    local function status(op, value, version)
        if op == "access" then
            granted = value == true
            compatible = not version or version == Hub.version
            if not compatible then
                tip.Text = "Cập nhật cả hai script lên cùng phiên bản."
                tip.Visible = true
            elseif not granted then
                tip.Visible = false
            end
        elseif op == "open" then
            busy = true
            tip.Visible = false
        elseif op == "closed" then
            busy = false
        elseif op == "notice" and type(value) == "string" then
            busy = false
            tip.Text = value
            tip.Visible = true
        end
        refresh()
    end
    CleanupManager.add(life, function()
        gui:Destroy()
    end)
    CleanupManager.on(life, launch.Activated, function()
        if life.closed or not granted or busy or not compatible or os.clock() < nextTap then
            return
        end
        nextTap = os.clock() + 0.7
        tip.Text = "Đang yêu cầu sân thử…"
        tip.Visible = true
        bus:FireServer("launch", Hub.version)
    end)
    return status
end

-- The listener survives a panel unload so /forest can open a fresh, authorized session.
local started = false
function Hub.startClient()
    local run = game:GetService("RunService")
    if not run:IsClient() then
        return nil, "Client context required"
    end
    if started then
        return nil, "Already listening"
    end
    local plr = game:GetService("Players").LocalPlayer
    local pg = plr and plr:WaitForChild("PlayerGui", 15)
    local bus = game:GetService("ReplicatedStorage"):WaitForChild(CHANNEL, 15)
    if not pg or not bus then
        return nil, "Chưa cài phần máy chủ của tatsu.lua"
    end
    if started then
        return nil, "Already listening"
    end
    started = true
    local life = CleanupManager.new()
    local clear, show
    if pg:FindFirstChild("TatsuLauncher") then
        started = false
        return nil, "Đã có bộ điều khiển Forest"
    end
    local launcher = mountLauncher(pg, bus, life)
    local function shutdown()
        if life.closed then
            return
        end
        CleanupManager.clear(life)
        if clientRunning and bus.Parent then
            bus:FireServer("press", "unload")
        end
        if clear then
            clear()
        end
        clear, show = nil, nil
        started = false
    end
    CleanupManager.on(life, bus.OnClientEvent, function(op, value, version)
        if life.closed then
            return
        end
        if op == "access" or op == "notice" or op == "open" or op == "closed" then
            launcher(op, value, version)
        end
        if op == "closed" then
            if clear then
                clear()
            end
            clear, show = nil, nil
        end
        if op ~= "open" then
            return
        end
        if clientRunning and show then
            show()
            return
        end
        local ok, stop, reveal = pcall(openPanel, pg, bus)
        if not ok or not stop then
            warn("Tatsu", ok and reveal or stop)
            launcher("notice", "Không mở được giao diện. Hãy thử lại.")
            bus:FireServer("press", "unload")
            return
        end
        clear, show = stop, reveal
    end)
    CleanupManager.on(life, bus.Destroying, shutdown)
    bus:FireServer("sync")
    return shutdown
end

-- Testable local functions. This table grants no authority over a running server session.
Hub.modules = {
    Core = Core,
    UI = UI,
    ItemManager = ItemManager,
    FuelManager = FuelManager,
    TreeManager = TreeManager,
    MobManager = MobManager,
    CombatManager = CombatManager,
    FarmManager = FarmManager,
    ESPManager = ESPManager,
    TeleportManager = TeleportManager,
    SettingsManager = SettingsManager,
    PerformanceManager = PerformanceManager,
    CleanupManager = CleanupManager,
}
Hub.test = {
    world = World,
    avatar = Avatar,
    survival = Survival,
    defaults = defaults,
    rows = rows,
    kinds = kinds,
    allow = allow,
    fold = fold,
    jobs = jobs,
    distance = distanceToBox,
    permitted = permitted,
    valid = valid,
    filter = rowMatches,
}
-- A ModuleScript only exports the API. The two native script contexts boot themselves.
if script and script:IsA("LocalScript") and game:GetService("RunService"):IsClient() then
    local stop, why = Hub.startClient()
    if stop then
        script.Destroying:Connect(stop)
    else
        warn("Tatsu", why)
    end
elseif script and script:IsA("Script") and game:GetService("RunService"):IsServer() then
    local stop, why = Hub.startServer()
    if stop then
        script.Destroying:Connect(stop)
        game:BindToClose(stop)
    else
        warn("Tatsu", why)
    end
end
return Hub
