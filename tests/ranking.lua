dofile("lua/Global.lua")
local function score(text, expected)
    local cards={}
    for id in text:gmatch("%S+") do table.insert(cards,id) end
    local value,label=pokerScore(cards)
    assert(label==expected,text.." scored "..label)
    return value
end

local ladder={
    {"AS 10C 9D 6H 3S","high_card"},
    {"2D 2C AS KH QD","pair"},
    {"3S 3D 2H 2S 4D","two_pair"},
    {"2S 2D 2H 4S 5H","trips"},
    {"AS 2D 3S 4C 5H","straight"},
    {"2S 3S 5S 6S 7S","flush"},
    {"3D 3S 3C 2S 2D","full_house"},
    {"2C 2H 2S 2D 5S","quads"},
    {"AS 2S 3S 4S 5S","straight_flush"},
    {"2C 2H 2S 2D JOKER_BLACK","five_kind"}
}
local last=0
for _,item in ipairs(ladder) do
    local value=score(item[1],item[2])
    assert(value>last)
    last=value
end
assert(score("AS AD AC JOKER_RED JOKER_BLACK","five_kind")>last)
assert(score("AS 2D 3H 4C JOKER_RED","straight")<score("2H 3H 4D 5H 6H","straight"))
assert(score("10S JS QS JOKER_RED JOKER_BLACK","straight_flush")==
       score("AH KH QH JH 10H","straight_flush"))
assert(score("9C 9D 8S 8H AC","two_pair")>score("9H 9S 8C 8D KD","two_pair"))
assert(score("3D 3S 3H 2S 2H","full_house")>score("2D 2C 2S AH AD","full_house"))
assert(score("AS 7S 5S 4S 3S","flush")>score("AH 7H 5H 4H 2H","flush"))
assert(score("2S 2D 5S AC KH","pair")==score("2C 2H 5D AS KD","pair"))
assert(not pcall(pokerScore,{"AS","AS","2S","3C","4D"}))
print("Five-card draw ranking passed")
