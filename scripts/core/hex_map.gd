class_name HexMap
extends RefCounted
## The battlefield as rules see it: cells, terrain, distances. Knows nothing about drawing.

enum Mover { INFANTRY, VEHICLE }

## name, move cost for infantry and for vehicles (0 = cannot enter), cover in percent, may be shelled
const TERRAIN := {
	"R": {"name": "大路", "infantry": 1, "vehicle": 1, "cover": 0, "shell": true},
	"O": {"name": "空地、公园", "infantry": 1, "vehicle": 1, "cover": 0, "shell": true},
	"A": {"name": "农田和小河浜", "infantry": 2, "vehicle": 3, "cover": 10, "shell": true},
	"L": {"name": "里弄街区", "infantry": 2, "vehicle": 2, "cover": 30, "shell": true},
	"U": {"name": "废墟", "infantry": 2, "vehicle": 0, "cover": 40, "shell": true},
	"F": {"name": "厂房和水泥大楼", "infantry": 2, "vehicle": 0, "cover": 50, "shell": true},
	"W": {"name": "江河", "infantry": 0, "vehicle": 0, "cover": 0, "shell": true},
	"N": {"name": "江中沙洲", "infantry": 0, "vehicle": 0, "cover": 0, "shell": true},
	"X": {"name": "英美防区、法租界", "infantry": 0, "vehicle": 0, "cover": 0, "shell": false},
}
const NONE := Vector2i(-1, -1)

var title := ""
var size := Vector2.ZERO
var cols := 0
var rows := 0
var hex := 0.0        ## width of a cell, flat side to flat side
var radius := 0.0     ## centre to corner
var origin := Vector2.ZERO
var meters := 0       ## width of a cell on the ground
var places: Array[Dictionary] = []
var roads: Array[Dictionary] = []
var forbidden := PackedVector2Array()
var types: Dictionary = TERRAIN.duplicate()       ## a battle may add kinds of terrain or change their names and numbers
var _terrain: PackedStringArray = []
var _water: Dictionary[Vector2i, int] = {}


static func load_file(path: String) -> HexMap:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		push_error("读不到地图数据：" + path)
		return null
	var m := HexMap.new()
	m.title = data["名称"]
	m.size = Vector2(data["size"][0], data["size"][1])
	m.cols = int(data["cols"])
	m.rows = int(data["rows"])
	m.hex = float(data["hex"])
	m.radius = m.hex / sqrt(3.0)
	m.meters = int(data["meters_per_hex"])
	m.origin = Vector2(data["origin"][0], data["origin"][1])
	m._terrain = PackedStringArray(data["terrain"])
	for k: String in data.get("types", {}):
		var t: Dictionary = data["types"][k]
		m.types[k] = {"name": t["name"], "infantry": int(t["infantry"]), "vehicle": int(t["vehicle"]), "cover": int(t["cover"]), "shell": t["shell"]}
	for p: Dictionary in data["places"]:
		p["pos"] = Vector2(p["pos"][0], p["pos"][1])
		p["cell"] = Vector2i(int(p["cell"][0]), int(p["cell"][1]))
		p["level"] = int(p["level"])
		m.places.append(p)
	for r: Dictionary in data["roads"]:
		m.roads.append(r)
	for q: Array in data["forbidden"]:
		m.forbidden.append(Vector2(q[0], q[1]))
	return m


func has_cell(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < cols and c.y < rows


func center(c: Vector2i) -> Vector2:
	return origin + Vector2(hex * (c.x + 0.5 * (c.y & 1)), radius * 1.5 * c.y)


## The cell under a point, or NONE outside the grid.
func cell_at(p: Vector2) -> Vector2i:
	var q := (p - origin) / radius
	var fr := q.y * 2.0 / 3.0
	var fq := q.x / sqrt(3.0) - q.y / 3.0
	var fs := -fq - fr
	var rq := roundf(fq)
	var rr := roundf(fr)
	var rs := roundf(fs)
	if absf(rq - fq) > absf(rr - fr) and absf(rq - fq) > absf(rs - fs):
		rq = -rr - rs
	elif absf(rr - fr) > absf(rs - fs):
		rr = -rq - rs
	var r := int(rr)
	var c := Vector2i(int(rq) + (r - (r & 1)) / 2, r)
	return c if has_cell(c) else NONE


func corners(c: Vector2i) -> PackedVector2Array:
	var out := PackedVector2Array()
	var o := center(c)
	for i in 6:
		out.append(o + Vector2.from_angle(PI / 3.0 * i + PI / 6.0) * radius)
	return out


func neighbors(c: Vector2i) -> Array[Vector2i]:
	var odd := c.y & 1
	var out: Array[Vector2i] = []
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(odd, -1), Vector2i(odd - 1, -1), Vector2i(odd, 1), Vector2i(odd - 1, 1)]:
		if has_cell(c + d):
			out.append(c + d)
	return out


func distance(a: Vector2i, b: Vector2i) -> int:
	var aq := a.x - (a.y - (a.y & 1)) / 2
	var bq := b.x - (b.y - (b.y & 1)) / 2
	var dq := aq - bq
	var dr := a.y - b.y
	return (absi(dq) + absi(dr) + absi(dq + dr)) / 2


func terrain_key(c: Vector2i) -> String:
	return _terrain[c.y][c.x]


func terrain(c: Vector2i) -> Dictionary:
	return types[terrain_key(c)]


## Movement points needed to enter; 0 means the cell cannot be entered.
func move_cost(c: Vector2i, mover: Mover) -> int:
	return terrain(c)["infantry" if mover == Mover.INFANTRY else "vehicle"]


func can_enter(c: Vector2i, mover: Mover) -> bool:
	return has_cell(c) and move_cost(c, mover) > 0


func can_shell(c: Vector2i) -> bool:
	return has_cell(c) and terrain(c)["shell"]


## Every cell a unit could ever walk to from `from`.
func connected(from: Vector2i, mover: Mover) -> Dictionary[Vector2i, bool]:
	var seen: Dictionary[Vector2i, bool] = {from: true}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		for n in neighbors(queue.pop_back()):
			if not seen.has(n) and can_enter(n, mover):
				seen[n] = true
				queue.append(n)
	return seen


func place(id: String) -> Dictionary:
	for p in places:
		if p["id"] == id:
			return p
	return {}


func place_in(c: Vector2i) -> Dictionary:
	var best := {}
	for p in places:
		if p["cell"] == c and p["level"] > 0 and (best.is_empty() or p["level"] < best["level"]):
			best = p
	return best


## Cells between here and the nearest river cell.
func water_distance(c: Vector2i) -> int:
	if _water.is_empty():
		var rivers: Array[Vector2i] = []
		for y in rows:
			for x in cols:
				if _terrain[y][x] == "W":
					rivers.append(Vector2i(x, y))
		for y in rows:
			for x in cols:
				var best := 999
				for w in rivers:
					best = mini(best, distance(Vector2i(x, y), w))
				_water[Vector2i(x, y)] = best
	return _water[c]
