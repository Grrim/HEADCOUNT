--!strict
-- The hand-made special rooms Core/FloorGen places now and then (docs/09_GDD_V2.md §8), so a
-- floor is never only the same few rooms shuffled:
--
--   auditorium  a hall set out for a screening: rows of empty seats facing a screen, house lights
--               down. Through the lens, every seat is taken.
--   meeting     a meeting room table with its chairs. Through the lens the meeting is on, and one
--               chair is free, with a card on the table that says it is for whoever comes next.
--   lift        a second lift door on a wall of an ordinary room, shut, its indicator lit,
--               counting people in a cabin that is not yours. It never opens.
--
-- Depot 17 (Core/Sites) has its own two:
--
--   bus     line 17's articulated bus parked along a wall, lit inside. Through the lens all its
--           seats but one are taken: seventeen passengers and a free seat by a window
--           (docs/08_MISJA_002.md).
--   roster  the dispatch board, with a run at 23:17 that no city timetable has, and a row of
--           chairs facing it. Through the lens the night's drivers wait on all of them but one,
--           where a driver's cap lies.
--
-- Both stand against their wall the room's width; Core/FloorGen keeps the room's figures clear of
-- it (FloorGen.WALL_SPECIAL_CLEAR).
--
-- What only a lens shows goes in a "LensOnly" folder, built invisible (the client's Atmosphere
-- controller shows it when the lens is up) or visible when building for a tape. Nothing here
-- scores or moves; the anomalies of the room are the usual ones.
--
-- A special room is laid out in its own frame, where the wall it leans on (`special.side`) is
-- +Z; Core/RoomLayout turns it into the room's.
local Build = require("./Build")
local FloorDress = require("./FloorDress")
local FloorGen = require("../Core/FloorGen")
local Palette = require("../Config/Palette")
local Props = require("./Props")
local RoomLayout = require("../Core/RoomLayout")

local SpecialRooms = {}

local H = FloorDress.HEIGHT
local INNER = RoomLayout.INNER
local rgb = Color3.fromRGB
local M = Enum.Material

type Ctx = FloorDress.Ctx

-- Quadrant indices as FloorDress numbers them: (-x,-z), (+x,-z), (-x,+z), (+x,+z).
local function quadrantOf(dx: number, dz: number): number
	return (if dx > 0 then 2 else 1) + (if dz > 0 then 2 else 0)
end

local BESIDE: { [string]: { number } } = {
	south = { 1, 2 },
	north = { 3, 4 },
	west = { 1, 3 },
	east = { 2, 4 },
}

-- A box given in the special's frame (x across, z towards its wall), turned into the room's.
local function box(
	ctx: Ctx,
	side: string,
	name: string,
	lx0: number,
	y0: number,
	lz0: number,
	lx1: number,
	y1: number,
	lz1: number,
	color: Color3,
	material: Enum.Material?
): Part
	local ax, az = RoomLayout.toWorld(lx0, lz0, side)
	local bx, bz = RoomLayout.toWorld(lx1, lz1, side)
	return FloorDress.block(
		ctx,
		name,
		math.min(ax, bx),
		y0,
		math.min(az, bz),
		math.max(ax, bx),
		y1,
		math.max(az, bz),
		color,
		material
	)
end

local function solid(
	ctx: Ctx,
	side: string,
	lx0: number,
	lz0: number,
	lx1: number,
	lz1: number,
	height: number
)
	local ax, az = RoomLayout.toWorld(lx0, lz0, side)
	local bx, bz = RoomLayout.toWorld(lx1, lz1, side)
	FloorDress.solid(
		ctx,
		math.min(ax, bx),
		math.min(az, bz),
		math.max(ax, bx),
		math.max(az, bz),
		height
	)
end

-- A place on the floor in the special's frame, looking along (fx, fz) of that frame.
local function placeAt(
	ctx: Ctx,
	side: string,
	lx: number,
	lz: number,
	fx: number,
	fz: number,
	y: number?
): CFrame
	local dx, dz = RoomLayout.toWorld(lx, lz, side)
	local wx, wz = RoomLayout.toWorld(fx, fz, side)
	local position = Vector3.new(ctx.cx + dx, y or 0, ctx.cz + dz)
	return CFrame.lookAt(position, position + Vector3.new(wx, 0, wz))
end

-- The face of a part in the special's frame that looks back along -Z (into the room from its wall).
local function faceToRoom(side: string): Enum.NormalId
	return FloorDress.faceOf(side)
end

-- The folder for what only a lens shows. Invisible unless the floor is built for a tape.
local function lensLayer(ctx: Ctx): Folder
	local layer = Instance.new("Folder")
	layer.Name = "LensOnly"
	layer:AddTag("LensOnly")
	layer.Parent = ctx.folder
	return layer
end

local function hideForEye(ctx: Ctx, layer: Folder)
	for _, part in layer:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			if not ctx.lensView then
				part:SetAttribute("LensTransparency", part.Transparency)
				part.Transparency = 1
			end
		end
	end
end

local function localSpots(ctx: Ctx, side: string): { RoomLayout.Point }
	local list = {}
	for _, spot in ctx.spots do
		local lx, lz = RoomLayout.toLocal(spot.x, spot.z, side)
		table.insert(list, { x = lx, z = lz })
	end
	return list
end

local function auditorium(ctx: Ctx, side: string): { [number]: boolean }
	local layer = lensLayer(ctx)
	local seats = RoomLayout.rows(localSpots(ctx, side))
	for index, seat in seats do
		local floor = placeAt(ctx, side, seat.x, seat.z, 0, 1)
		local chair = Props.place(ctx.folder, "Chair", floor, 1.5)
		chair.CastShadow = false
		solid(ctx, side, seat.x - 0.6, seat.z - 0.6, seat.x + 0.6, seat.z + 0.6, 1.6)
		Props.sitter(layer, floor, index + ctx.rng:NextInteger(0, 2))
	end

	-- The screen, and the stage curtains either side. Over a doorway if the wall has one.
	local wallOpen = FloorGen.sideOpen(ctx.floor, ctx.id, side)
	local bottom = if wallOpen then 9.7 else 3.6
	local top = if wallOpen then 11.7 else 9.8
	local half = if wallOpen then 5 else 7
	local screen =
		box(ctx, side, "Screen", -half, bottom, INNER - 0.08, half, top, INNER, rgb(232, 230, 222))
	local gui = Instance.new("SurfaceGui")
	gui.Face = faceToRoom(side)
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.LightInfluence = 0
	gui.Brightness = 1.2
	gui.Parent = screen
	local leader = Instance.new("Frame")
	leader.BackgroundColor3 = rgb(214, 210, 198)
	leader.BorderSizePixel = 0
	leader.Size = UDim2.fromScale(1, 1)
	leader.Parent = gui
	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(0.5, 0.5)
	ring.SizeConstraint = Enum.SizeConstraint.RelativeYY
	ring.BackgroundTransparency = 1
	ring.Parent = leader
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 6
	stroke.Color = rgb(60, 58, 54)
	stroke.Parent = ring
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = ring
	local count = Instance.new("TextLabel")
	count.BackgroundTransparency = 1
	count.Size = UDim2.fromScale(1, 1)
	count.Font = Enum.Font.Oswald
	count.TextScaled = true
	count.TextColor3 = rgb(40, 38, 36)
	count.Text = tostring(ctx.rng:NextInteger(1, 4))
	count.Parent = ring
	local glow = Instance.new("SurfaceLight")
	glow.Face = faceToRoom(side)
	glow.Angle = 110
	glow.Brightness = 1.1
	glow.Range = 30
	glow.Color = rgb(226, 230, 240)
	glow.Shadows = false
	glow.Parent = screen

	local curtain = rgb(98, 26, 30)
	for _, sign in { -1, 1 } do
		local a, b = sign * (half + 0.4), sign * (half + 2.8)
		for fold = 0, 3 do
			local u0 = math.min(a, b) + fold * 0.6
			local depth = if fold % 2 == 0 then 0.6 else 0.35
			box(
				ctx,
				side,
				"StageCurtain",
				u0,
				0.2,
				INNER - depth,
				u0 + 0.6,
				H - 0.6,
				INNER,
				curtain,
				M.Fabric
			)
		end
	end
	box(
		ctx,
		side,
		"Valance",
		-(half + 3),
		H - 1.6,
		INNER - 0.75,
		half + 3,
		H - 0.4,
		INNER,
		curtain,
		M.Fabric
	)

	-- The projector on a bracket at the back, and its beam across the dark room.
	box(
		ctx,
		side,
		"ProjectorShelf",
		-1.4,
		7.2,
		-INNER,
		1.4,
		7.4,
		-INNER + 2.6,
		Palette.WoodDark,
		M.Wood
	)
	local lensPoint = placeAt(ctx, side, 0, -INNER + 1.4, 0, 1, 7.4)
	Props.place(ctx.folder, "Projector", lensPoint, 1).CastShadow = false
	local from = (lensPoint * CFrame.new(0, 1.6, -1.2)).Position
	local tdx, tdz = RoomLayout.toWorld(0, INNER - 0.2, side)
	local target = Vector3.new(ctx.cx + tdx, (bottom + top) / 2, ctx.cz + tdz)
	local length = (target - from).Magnitude
	local beam = Build.piece(
		ctx.folder,
		"ProjectorBeam",
		CFrame.lookAt((from + target) / 2, target),
		Vector3.new(2.2, 1.6, length),
		rgb(255, 244, 214),
		M.Neon
	)
	beam.Transparency = 0.93
	hideForEye(ctx, layer)
	return { [1] = true, [2] = true, [3] = true, [4] = true }
end

local function meeting(ctx: Ctx, side: string): { [number]: boolean }
	local spots = localSpots(ctx, side)
	-- The table goes in the first corner of the room where it fits, nearest its wall first.
	for _, corner in { { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } } do
		local sx, sz = corner[1], corner[2]
		local x, z = sx * 11, sz * 10.8
		if RoomLayout.free({ x - 5.6, z - 4.4, x + 5.6, z + 4.4 }, spots) then
			local layer = lensLayer(ctx)
			local wood = rgb(124, 88, 60)
			box(
				ctx,
				side,
				"MeetingTable",
				x - 3.6,
				2.5,
				z - 1.4,
				x + 3.6,
				2.75,
				z + 1.4,
				wood,
				M.Wood
			)
			for _, lx in { -3.2, 3.2 } do
				box(
					ctx,
					side,
					"TableLeg",
					x + lx - 0.15,
					0,
					z - 1.1,
					x + lx + 0.15,
					2.5,
					z + 1.1,
					Palette.WoodDark,
					M.Wood
				)
			end
			solid(ctx, side, x - 3.6, z - 1.4, x + 3.6, z + 1.4, 2.75)
			-- Seats: three down each long side and one at each end. The far end is the free one.
			local seats = {}
			for _, along in { -2.4, 0, 2.4 } do
				table.insert(seats, { x + along, z - 2.6, 0, 1 })
				table.insert(seats, { x + along, z + 2.6, 0, -1 })
			end
			table.insert(seats, { x - 4.9, z, 1, 0 })
			table.insert(seats, { x + 4.9, z, -1, 0 })
			for index, seat in seats do
				local floor = placeAt(ctx, side, seat[1], seat[2], seat[3], seat[4])
				Props.place(ctx.folder, "Chair", floor, 1.5).CastShadow = false
				local card = placeAt(
					ctx,
					side,
					seat[1] + seat[3] * 1.6,
					seat[2] + seat[4] * 1.6,
					-seat[3],
					-seat[4],
					2.75
				)
				local tent = Build.piece(
					ctx.folder,
					"NameCard",
					card * CFrame.new(0, 0.22, 0),
					Vector3.new(0.9, 0.44, 0.06),
					Palette.Paper
				)
				if index == #seats then
					local label = Build.label(tent, Enum.NormalId.Front, "NEXT", Palette.Ink)
					label.Font = Enum.Font.SpecialElite
				else
					Props.sitter(layer, floor, index + ctx.rng:NextInteger(0, 2))
				end
			end
			-- A flip chart that has already done the count.
			local stand = placeAt(ctx, side, x + sx * 0.5, z + sz * 4, 0, -sz)
			Build.piece(
				ctx.folder,
				"FlipChartLeg",
				stand * CFrame.new(0, 2.6, 0),
				Vector3.new(0.15, 5.2, 0.15),
				Palette.Metal,
				M.Metal
			)
			local sheet = Build.piece(
				ctx.folder,
				"FlipChart",
				stand * CFrame.new(0, 4.6, -0.12),
				Vector3.new(2.6, 3.2, 0.06),
				Palette.Paper
			)
			local text =
				Build.label(sheet, Enum.NormalId.Front, "HEADCOUNT\n8 / 9", rgb(40, 50, 120))
			text.Font = Enum.Font.SpecialElite
			-- A lamp low over the table.
			local lamp = box(
				ctx,
				side,
				"MeetingLamp",
				x - 1.2,
				7.6,
				z - 0.5,
				x + 1.2,
				8,
				z + 0.5,
				Palette.Bulb,
				M.Neon
			)
			box(
				ctx,
				side,
				"MeetingLampCord",
				x - 0.05,
				8,
				z - 0.05,
				x + 0.05,
				H,
				z + 0.05,
				rgb(40, 40, 40)
			)
			if not ctx.look.inverted then
				FloorDress.light(lamp, Palette.Bulb, 0.9, 14)
			end
			hideForEye(ctx, layer)
			local dx, dz = RoomLayout.toWorld(x, z, side)
			return { [quadrantOf(dx, dz)] = true }
		end
	end
	return {}
end

local function otherLift(ctx: Ctx, side: string): { [number]: boolean }
	local metal = rgb(120, 124, 126)
	local dark = rgb(70, 72, 74)
	local wall = INNER
	local function on(
		name: string,
		u0: number,
		u1: number,
		y0: number,
		y1: number,
		depth: number,
		color: Color3,
		material: Enum.Material?
	): Part
		return box(ctx, side, name, u0, y0, wall - depth, u1, y1, wall, color, material)
	end
	-- Steel cladding round the doors, then the portal and the two shut leaves.
	on("LiftClad", -7, -4.2, 0, H, 0.1, dark, M.Metal)
	on("LiftClad", 4.2, 7, 0, H, 0.1, dark, M.Metal)
	on("LiftClad", -4.2, 4.2, 9.6, H, 0.1, dark, M.Metal)
	on("LiftPortal", -4.2, -3.2, 0, 9.6, 0.35, metal, M.Metal)
	on("LiftPortal", 3.2, 4.2, 0, 9.6, 0.35, metal, M.Metal)
	on("LiftPortal", -3.2, 3.2, 9, 9.6, 0.35, metal, M.Metal)
	on("LiftSeam", -3.2, 3.2, 0, 9, 0.1, Palette.Ink)
	on("LiftDoor", -3.2, -0.03, 0, 9, 0.2, rgb(150, 154, 156), M.Metal)
	on("LiftDoor", 0.03, 3.2, 0, 9, 0.2, rgb(150, 154, 156), M.Metal)
	-- Its indicator: this floor, and how many are inside.
	local sign = on("LiftIndicator", -2.4, 2.4, 10, 11.2, 0.3, Palette.Ink)
	local label = Build.label(
		sign,
		faceToRoom(side),
		`-{ctx.floor.depth}    PERSONS: {ctx.rng:NextInteger(5, 9)}`,
		Palette.Rec
	)
	local gui = label.Parent :: SurfaceGui
	gui.LightInfluence = 0
	on("LiftCallPlate", 5.1, 6.1, 3.4, 5.4, 0.15, metal, M.Metal)
	local button = on("LiftCallButton", 5.35, 5.85, 4.1, 4.6, 0.25, Palette.Rec, M.Neon)
	if not ctx.look.inverted then
		FloorDress.light(button, Palette.Rec, 0.6, 5)
	end
	return {
		[BESIDE[side][1]] = true,
		[BESIDE[side][2]] = true,
	}
end

-- The face of a part that looks along (lx, lz) of the special's frame.
local function faceAlong(side: string, lx: number, lz: number): Enum.NormalId
	local wx, wz = RoomLayout.toWorld(lx, lz, side)
	if wx > 0.5 then
		return Enum.NormalId.Right
	elseif wx < -0.5 then
		return Enum.NormalId.Left
	elseif wz > 0.5 then
		return Enum.NormalId.Back
	end
	return Enum.NormalId.Front
end

local BUS_CREAM = rgb(218, 204, 162)
local BUS_RED = rgb(164, 42, 36)
local BUS_GLASS = rgb(40, 52, 58)
local LED = rgb(255, 170, 40)

-- The articulated bus: two bodies and the bellows between, along the wall (+Z), nose at +X.
local function bus(ctx: Ctx, side: string): { [number]: boolean }
	local near, far = 10.4, 16.8
	local floorTop = 1
	local layer = lensLayer(ctx)
	local function part(
		name: string,
		x0: number,
		y0: number,
		z0: number,
		x1: number,
		y1: number,
		z1: number,
		color: Color3,
		material: Enum.Material?
	): Part
		return box(ctx, side, name, x0, y0, z0, x1, y1, z1, color, material)
	end
	part("BusFloor", -15, 0.6, near, 15, floorTop, far, Palette.Ink)
	for _, wall in { { near, near + 0.2 }, { far - 0.2, far } } do
		part("BusSkirt", -15, floorTop, wall[1], 15, 4.2, wall[2], BUS_CREAM, M.Metal)
		part("BusUpper", -15, 6.8, wall[1], 15, 8, wall[2], BUS_CREAM, M.Metal)
		local glass = part(
			"BusWindow",
			-14.8,
			4.2,
			wall[1] + 0.07,
			14.8,
			6.8,
			wall[2] - 0.07,
			BUS_GLASS,
			M.Glass
		)
		glass.Transparency = 0.45
		for _, u in { -15, -11.4, -7.8, -4.2, 3.6, 7.2, 10.8, 14.7 } do
			part("BusPillar", u, 4.2, wall[1], u + 0.3, 6.8, wall[2], BUS_CREAM, M.Metal)
		end
	end
	-- The red band along the side that faces the room.
	part("BusStripe", -14.9, 3.2, near - 0.1, 14.9, 3.8, near, BUS_RED)
	part("BusRoof", -15, 8, near, 15, 8.4, far, rgb(186, 182, 170), M.Metal)
	part("BusRear", -15.2, floorTop, near, -15, 8, far, BUS_CREAM, M.Metal)
	part("BusNose", 15, floorTop, near, 15.2, 4.2, far, BUS_CREAM, M.Metal)
	local screen =
		part("BusWindscreen", 15.05, 4.2, near + 0.2, 15.15, 7.4, far - 0.2, BUS_GLASS, M.Glass)
	screen.Transparency = 0.45
	local destination = part("BusDestination", 15, 7.4, near, 15.2, 8, far, Palette.Ink)
	local text = Build.label(destination, faceAlong(side, 1, 0), "17  DEPOT", LED)
	text.Font = Enum.Font.Arcade
	local route = part("BusRouteSign", 5, 7, near - 0.12, 9, 7.8, near, Palette.Ink)
	Build.label(route, faceToRoom(side), "17", LED).Font = Enum.Font.Arcade
	-- The bellows of the joint, ribbed, a little proud of the bodies.
	for index = 0, 4 do
		local u = -0.5 + index * 0.25
		part(
			"BusBellows",
			u - 0.1,
			floorTop,
			near - 0.15,
			u + 0.1,
			7.96,
			far + 0.15,
			Palette.Ink,
			M.Fabric
		)
	end
	for _, u in { -11, 2, 11 } do
		for _, wall in { near + 0.1, far - 0.1 } do
			local wheel = placeAt(ctx, side, u, wall, 1, 0, 1.1)
			Build.piece(
				ctx.folder,
				"BusWheel",
				wheel * CFrame.Angles(0, math.pi / 2, 0),
				Vector3.new(0.7, 2.2, 2.2),
				rgb(30, 30, 30),
				M.Rubber,
				Enum.PartType.Cylinder
			)
		end
	end
	local strip = part("BusLight", -13, 7.7, 13.4, 13, 7.9, 13.8, Palette.Bulb, M.Neon)
	FloorDress.light(strip, Palette.Bulb, 0.6, 12)

	-- Two rows of seats facing the nose, nine a side; the driver's cab at the nose stays empty.
	local seats = {}
	for _, lz in { 12, 15.2 } do
		for _, lx in { -13.6, -11, -8.4, -5.8, -3.2, 2, 4.6, 7.2, 9.8 } do
			table.insert(seats, { lx, lz })
		end
	end
	local free = ctx.rng:NextInteger(1, #seats)
	for index, seat in seats do
		local cf = placeAt(ctx, side, seat[1], seat[2], 1, 0, floorTop)
		Props.place(ctx.folder, "Chair", cf, 1.5).CastShadow = false
		if index ~= free then
			Props.sitter(layer, cf, index + ctx.rng:NextInteger(0, 2))
		end
	end
	local wheel = placeAt(ctx, side, 13.6, 15, 1, 0, 4.2)
	Build.piece(
		ctx.folder,
		"SteeringWheel",
		wheel * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(0, 0, 0.6),
		Vector3.new(0.12, 1.4, 1.4),
		Palette.Ink,
		M.SmoothPlastic,
		Enum.PartType.Cylinder
	)

	solid(ctx, side, -15.2, near - 0.15, 15.2, far + 0.15, 8.4)
	hideForEye(ctx, layer)
	return {
		[BESIDE[side][1]] = true,
		[BESIDE[side][2]] = true,
	}
end

-- The dispatch board on the wall, and the drivers' chairs facing it.
local function roster(ctx: Ctx, side: string): { [number]: boolean }
	local wall = INNER
	local layer = lensLayer(ctx)
	box(ctx, side, "BoardFrame", -6.2, 3.2, wall - 0.3, 6.2, 9.4, wall, Palette.WoodDark, M.Wood)
	local board =
		box(ctx, side, "Board", -5.9, 3.5, wall - 0.4, 5.9, 9.1, wall - 0.3, rgb(30, 44, 38))
	local text = Build.label(
		board,
		faceToRoom(side),
		"LINE 17   DEPARTURES\n\n22:41   DEPOT\n22:59   DEPOT\n23:17   DEPOT *\n23:35   DEPOT\n\n* EXTRA RUN, AT THE BUREAU'S REQUEST",
		rgb(226, 222, 200)
	)
	text.Font = Enum.Font.SpecialElite
	text.TextXAlignment = Enum.TextXAlignment.Left
	-- The dispatcher's clock over it, stopped at the extra run.
	local clock =
		box(ctx, side, "DispatchClock", -1.2, 9.8, wall - 0.25, 1.2, 11.2, wall, Palette.Paper)
	Build.label(clock, faceToRoom(side), "23:17", Palette.Ink).Font = Enum.Font.Code

	local chairs = { -3.6, -1.8, 0, 1.8, 3.6 }
	local free = ctx.rng:NextInteger(1, #chairs)
	for index, lx in chairs do
		local cf = placeAt(ctx, side, lx, 11.6, 0, 1)
		Props.place(ctx.folder, "Chair", cf, 1.5).CastShadow = false
		if index == free then
			-- A driver's cap on the seat nobody is in.
			local cap = cf * CFrame.new(0, 1.75, 0)
			Build.piece(ctx.folder, "Cap", cap, Vector3.new(1, 0.4, 1), rgb(36, 44, 70), M.Fabric)
			Build.piece(
				ctx.folder,
				"CapPeak",
				cap * CFrame.new(0, -0.15, -0.6),
				Vector3.new(0.9, 0.08, 0.4),
				Palette.Ink
			)
		else
			Props.sitter(layer, cf, index + ctx.rng:NextInteger(0, 2))
		end
	end
	solid(ctx, side, -4.4, 10.8, 4.4, 12.4, 1.6)
	hideForEye(ctx, layer)
	return {}
end

-- Builds the special in its room and returns the corners of the room it uses, which the usual
-- furniture then leaves alone.
function SpecialRooms.build(roomCtx: Ctx, special: FloorGen.Special): { [number]: boolean }
	-- Hand-made rooms stand the right way up, even on the floor where nothing else does.
	local ctx = table.clone(roomCtx)
	local look = table.clone(roomCtx.look)
	look.inverted = false
	ctx.look = look
	if special.kind == "auditorium" then
		return auditorium(ctx, special.side)
	elseif special.kind == "meeting" then
		return meeting(ctx, special.side)
	elseif special.kind == "lift" then
		return otherLift(ctx, special.side)
	elseif special.kind == "bus" then
		return bus(ctx, special.side)
	elseif special.kind == "roster" then
		return roster(ctx, special.side)
	end
	return {}
end

-- The gap the special leaves in the wall trim of its side, if any (the other lift's cladding).
function SpecialRooms.trimGap(special: FloorGen.Special): { number }?
	if special.kind == "lift" then
		return { -7, 7 }
	end
	return nil
end

return SpecialRooms
