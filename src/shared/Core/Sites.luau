--!strict
-- The places a shift can go down into (docs/09_GDD_V2.md §8). Each is a set of room kinds in one
-- style, its own hand-made special rooms and a rank that opens it. The crew picks one in the lift
-- before the first ride; a crew rides with the highest rank aboard, as it does for depth.
--
--   hall   Community Hall "Jutrzenka": big halls, narrow curtained corridors (Mission 001's rooms)
--   depot  Depot 17, the night bus depot of line 17 (docs/08_MISJA_002.md): bus bays whose buses
--          hide what walks behind them, workshops, a wash bay, the dispatch office. The Stand-in
--          walks a floor earlier here.
local Sites = {}

export type Site = {
	id: string,
	-- On the lift's selector and the HUD.
	name: string,
	-- One line on what it is, for the selector's notice.
	blurb: string,
	-- The lowest rank that may pick it.
	rank: number,
	-- Room kinds the generator draws from (the start room is always "lobby").
	kinds: { string },
	-- Hand-made special rooms, and the kind each one counts as for the radio.
	specials: { string },
	specialKind: { [string]: string },
	-- Specials that need a wall with no doorway, because they stand against it the room's width.
	againstWall: { [string]: boolean },
	-- What the team list calls each kind of room.
	rooms: { [string]: string },
	-- The Stand-in's first floor here, when not the usual one.
	standInFrom: number?,
	-- Mixed into the floor's seed, so the same seed builds a different plan in each place.
	salt: number,
}

Sites.DEFAULT = "hall"
Sites.ORDER = { "hall", "depot" }

local SITES: { [string]: Site } = {
	hall = {
		id = "hall",
		name = "JUTRZENKA",
		blurb = "Community Hall Jutrzenka.",
		rank = 1,
		kinds = { "hall", "office", "storage", "cloakroom", "corridor" },
		specials = { "auditorium", "meeting" },
		specialKind = { auditorium = "hall", meeting = "office" },
		againstWall = {},
		rooms = {
			lobby = "the lift lobby",
			hall = "the hall",
			office = "an office",
			storage = "storage",
			cloakroom = "the cloakroom",
			corridor = "a curtained corridor",
		},
		standInFrom = nil,
		salt = 0,
	},
	depot = {
		id = "depot",
		name = "DEPOT 17",
		blurb = "Depot 17, line 17's night garage. Buses hide what walks behind them.",
		rank = 3,
		kinds = { "garage", "workshop", "washbay", "dispatch", "lockers" },
		specials = { "bus", "roster" },
		specialKind = { bus = "garage", roster = "dispatch" },
		againstWall = { bus = true, roster = true },
		rooms = {
			lobby = "the lift lobby",
			garage = "a bus bay",
			workshop = "the workshop",
			washbay = "the wash bay",
			dispatch = "dispatch",
			lockers = "the drivers' lockers",
		},
		standInFrom = 2,
		salt = 7919,
	},
}

function Sites.valid(id: unknown): boolean
	return typeof(id) == "string" and SITES[id] ~= nil
end

-- The site, or the default one for anything unknown (an old tape has none).
function Sites.get(id: string?): Site
	return SITES[id or Sites.DEFAULT] or SITES[Sites.DEFAULT]
end

function Sites.open(id: string, rank: number): boolean
	local site = SITES[id]
	return site ~= nil and rank >= site.rank
end

-- The next site after `id` in the selector's order, open or not (the lift says what opens it).
function Sites.after(id: string): string
	for index, other in Sites.ORDER do
		if other == id then
			return Sites.ORDER[index % #Sites.ORDER + 1]
		end
	end
	return Sites.DEFAULT
end

-- What the team list calls a room of this kind here.
function Sites.roomName(id: string?, kind: string): string
	return Sites.get(id).rooms[kind] or kind
end

return Sites
