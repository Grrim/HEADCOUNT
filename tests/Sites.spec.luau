--!strict
-- Where a shift can go (Core/Sites): the Community Hall and Depot 17, and how a site shapes the
-- floors FloorGen builds for it.
local FloorGen = require("../src/shared/Core/FloorGen")
local RoomLayout = require("../src/shared/Core/RoomLayout")
local Sites = require("../src/shared/Core/Sites")
local Wallet = require("../src/shared/Core/Wallet")

local DEPOT_KINDS = {
	lobby = true,
	garage = true,
	workshop = true,
	washbay = true,
	dispatch = true,
	lockers = true,
}

local function reachable(floor: FloorGen.Floor): number
	local seen = { [floor.start] = true }
	local queue = { floor.start }
	local count = 1
	while #queue > 0 do
		local current = table.remove(queue, 1) :: number
		for _, link in floor.links do
			local other = if link.a == current
				then link.b
				elseif link.b == current then link.a
				else nil
			if other and not seen[other] then
				seen[other] = true
				count += 1
				table.insert(queue, other)
			end
		end
	end
	return count
end

local function sameFloor(a: FloorGen.Floor, b: FloorGen.Floor): boolean
	if a.start ~= b.start or #a.links ~= #b.links or #a.spots ~= #b.spots then
		return false
	end
	for id, room in a.rooms do
		if b.rooms[id].kind ~= room.kind or b.rooms[id].special ~= room.special then
			return false
		end
	end
	for index, link in a.links do
		if b.links[index].a ~= link.a or b.links[index].b ~= link.b then
			return false
		end
	end
	for index, spot in a.spots do
		local other = b.spots[index]
		if other.x ~= spot.x or other.z ~= spot.z or other.kind ~= spot.kind then
			return false
		end
	end
	return true
end

return {
	["the hall is the default and its floors are the same named or not"] = function()
		for seed = 1, 60 do
			for depth = 1, 5 do
				local plain = FloorGen.generate(seed, depth, false, "watcher")
				local named = FloorGen.generate(seed, depth, false, "watcher", "hall")
				assert(plain.site == "hall", `site {plain.site}`)
				assert(sameFloor(plain, named), `seed {seed} depth {depth} differs`)
			end
		end
		assert(FloorGen.generate(3, 2, nil, nil, "nowhere").site == "hall")
	end,

	["depot floors use depot rooms, reach every room, and differ from the hall's"] = function()
		local differ = 0
		for seed = 1, 80 do
			for depth = 1, 5 do
				local floor = FloorGen.generate(seed, depth, nil, nil, "depot")
				assert(floor.site == "depot")
				assert(
					reachable(floor) == floor.width * floor.height,
					`seed {seed} depth {depth}: a room nobody can reach`
				)
				for _, room in floor.rooms do
					assert(DEPOT_KINDS[room.kind], `a {room.kind} in the depot`)
				end
				local again = FloorGen.generate(seed, depth, nil, nil, "depot")
				assert(sameFloor(floor, again), "the same seed built two depots")
				if not sameFloor(floor, FloorGen.generate(seed, depth)) then
					differ += 1
				end
			end
		end
		assert(differ > 380, `only {differ} of 400 depot floors differ from the hall's`)
	end,

	["the bus and the roster stand on a wall with no doorway, clear of every figure"] = function()
		local seen: { [string]: number } = {}
		for seed = 1, 200 do
			for depth = 1, 5 do
				local floor = FloorGen.generate(seed, depth, false, "standing", "depot")
				local special = floor.special
				if special and (special.kind == "bus" or special.kind == "roster") then
					seen[special.kind] = (seen[special.kind] or 0) + 1
					local room = floor.rooms[special.room]
					assert(
						room.kind == (if special.kind == "bus" then "garage" else "dispatch"),
						`{special.kind} in a {room.kind}`
					)
					assert(
						not FloorGen.sideOpen(floor, special.room, special.side),
						`{special.kind} on an open wall`
					)
					local cx, cz = FloorGen.roomCentre(floor, special.room)
					for _, spot in floor.spots do
						if spot.room == special.room then
							assert(not spot.weekly, "the week's anomaly in a walled special")
							local _, lz = RoomLayout.toLocal(spot.x - cx, spot.z - cz, special.side)
							assert(
								lz <= FloorGen.WALL_SPECIAL_CLEAR + 1e-6,
								`a figure {lz} from the middle, inside the {special.kind}`
							)
						end
					end
				end
				assert(
					not special or special.kind ~= "auditorium" and special.kind ~= "meeting",
					"a hall special in the depot"
				)
			end
		end
		assert((seen.bus or 0) > 60, `the bus came up {seen.bus or 0} times`)
		assert((seen.roster or 0) > 60, `the roster came up {seen.roster or 0} times`)
	end,

	["the depot opens at rank 3 and the selector goes round both"] = function()
		assert(Sites.open("hall", 1))
		assert(not Sites.open("depot", 2))
		assert(Sites.open("depot", 3))
		assert(not Sites.open("moon", 50))
		assert(Sites.after("hall") == "depot")
		assert(Sites.after("depot") == "hall")
		assert(Sites.after("moon") == Sites.DEFAULT)
		assert(Sites.roomName("depot", "garage") == "a bus bay")
		assert(Sites.roomName(nil, "hall") == "the hall")
		assert(Sites.get("depot").standInFrom == 2)
	end,

	["a tape keeps where it was shot, and only a real place"] = function()
		local function tape(site: any): any
			return {
				seed = 12,
				depth = 2,
				stars = 4,
				at = 1000,
				hz = 10,
				rarity = "rare",
				kind = "standing",
				by = "Tester",
				track = { 0, 4, 0, 0, 0, -1 },
				site = site,
			}
		end
		local read = Wallet.readTape(tape("depot"))
		assert(read and read.site == "depot", "the depot was not kept")
		local hall = Wallet.readTape(tape("hall"))
		assert(hall and hall.site == nil, "the hall should be stored as no site")
		local bad = Wallet.readTape(tape("moon"))
		assert(bad and bad.site == nil, "an unknown site was kept")
	end,
}
