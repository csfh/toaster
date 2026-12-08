-- Toaster hook "trainer": at a class trainer, one toast lists the spells you can learn now and what they cost
-- together, with a "Learn all" button when you can afford them all. It stays while the trainer window is open and
-- follows what you learn. Profession and pet trainers are left alone (their choices are yours to make one by one).
--
-- "Learn all" buys one service, waits for the trainer to confirm (TRAINER_UPDATE), then buys the next. It stops as
-- soon as a purchase did not go through, so it can never loop.

local _, ns = ...
local toast = _G.ToastMix

local ICON = ns.Style.ICONS.trainer
local SHOWN_NAMES = 6

local function isClassTrainer()
    if IsTradeskillTrainer and IsTradeskillTrainer() then return false end
    local general = Enum and Enum.TrainerType and Enum.TrainerType.General
    if C_Trainer and C_Trainer.GetTrainerType and general then return C_Trainer.GetTrainerType() == general end
    return true
end

-- The services the trainer offers you now: { index, name, rank, icon, cost } in list order, and their total cost.
local function available()
    local list, cost = {}, 0
    for index = 1, (GetNumTrainerServices and GetNumTrainerServices() or 0) do
        local name, serviceType, icon, _, rank = GetTrainerServiceInfo(index)
        if serviceType == "available" and name then
            local price = GetTrainerServiceCost and GetTrainerServiceCost(index) or 0
            list[#list + 1] = { index = index, name = name, rank = rank, icon = icon, cost = price or 0 }
            cost = cost + (price or 0)
        end
    end
    return list, cost
end

-- The trainer card from the spells on offer. It stays up (duration 0) while the window is open. `learn` is the Learn
-- All click, or nil when the button should not be there (still learning, or they cannot afford it is decided here).
local function showTrainer(list, cost, money, learn)
    if #list == 0 then toast.dismiss("trainer"); return end
    local names = {}
    for i = 1, math.min(#list, SHOWN_NAMES) do
        local s = list[i]
        names[#names + 1] = s.name .. ((s.rank and s.rank ~= "") and (" " .. s.rank) or "")
    end
    if #list > SHOWN_NAMES then names[#names + 1] = "and " .. (#list - SHOWN_NAMES) .. " more" end
    local affordable = cost <= money
    toast.info(ns.title(#list == 1 and "1 spell to learn" or (#list .. " spells to learn")), {
        id = "trainer", duration = 0, icon = list[1].icon or ICON, badge = #list,
        description = ns.line(ns.field("Spells", table.concat(names, ", ")), ns.field("Cost", cost > 0 and ns.coins(cost) or "free"),
            ns.field("You Have", not affordable and ns.coins(money) or nil)),
        action = affordable and learn and { label = "Learn All", onClick = learn } or false,
    })
end

ToastMix.RegisterHook("trainer", function()
    local open = false
    local learning -- while "Learn all" runs: how many were available before the last purchase

    local function buyNext()
        local list = available()
        local nextService = list[1]
        if not nextService or nextService.cost > GetMoney() then learning = nil; return end
        learning = #list
        BuyTrainerService(nextService.index)
    end

    local function refresh()
        if not open or not isClassTrainer() then return end
        local list, cost = available()
        showTrainer(list, cost, GetMoney(), not learning and buyNext or nil)
    end

    ns.listen({
        TRAINER_SHOW = function()
            open, learning = true, nil
            refresh()
        end,
        TRAINER_UPDATE = function()
            if learning then
                local before = learning
                if #available() < before then buyNext() else learning = nil end
            end
            refresh()
        end,
        TRAINER_CLOSED = function()
            open, learning = false, nil
            toast.dismiss("trainer")
        end,
    })
end, {
    label = "Class trainer",
    description = "At a class trainer: the spells you can learn now, their cost, and Learn all.",
    preview = function()
        showTrainer({
            { name = "Frostbolt", rank = "Rank 2", icon = ICON },
            { name = "Arcane Missiles" },
            { name = "Fire Blast" },
        }, 5400, 5400, function() end)
    end,
})
