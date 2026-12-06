class_name MapGeo
## Web Mercator and tile maths for the town map (1.8). Static only.
## "World" is Web Mercator scaled to 0..1 on both axes, y down (north at 0),
## the same frame map tiles use: tile (x, y) at zoom z covers
## [x, x + 1] / 2^z by [y, y + 1] / 2^z.
## The player's area is one "cell": a zoom-12 tile (MAP_CELL_Z). Its four
## zoom-13 children are the tiles we fetch. Nothing finer is ever kept.

const LAT_MAX := 85.05113   # Web Mercator's square edge
const EARTH_KM := 40075.016686   # the equator


static func lonlat_to_world(lon: float, lat: float) -> Vector2:
	var xy := lonlat_to_xy(lon, lat)
	return Vector2(xy[0], xy[1])


static func world_to_lonlat(p: Vector2) -> Vector2:
	var ll := xy_to_lonlat(p.x, p.y)
	return Vector2(ll[0], ll[1])


static func lonlat_to_xy(lon: float, lat: float) -> PackedFloat64Array:
	## Full precision (a Vector2 holds 32-bit floats: about a metre).
	var la := deg_to_rad(clampf(lat, -LAT_MAX, LAT_MAX))
	var x := (lon + 180.0) / 360.0
	var y := (1.0 - log(tan(la) + 1.0 / cos(la)) / PI) / 2.0
	return PackedFloat64Array([x, y])


static func xy_to_lonlat(x: float, y: float) -> PackedFloat64Array:
	return PackedFloat64Array([x * 360.0 - 180.0, rad_to_deg(atan(sinh(PI * (1.0 - 2.0 * y))))])


static func tile_of(p: Vector2, z: int) -> Vector2i:
	var n := 1 << z
	return Vector2i(clampi(int(floor(p.x * n)), 0, n - 1), clampi(int(floor(p.y * n)), 0, n - 1))


static func cell_of(p: Vector2) -> Vector2i:
	return tile_of(p, MapNet.MAP_CELL_Z)


static func valid_cell(cell: Vector2i) -> bool:
	var n := 1 << MapNet.MAP_CELL_Z
	return cell.x >= 0 and cell.y >= 0 and cell.x < n and cell.y < n


static func cell_rect(cell: Vector2i) -> Rect2:
	var s := 1.0 / float(1 << MapNet.MAP_CELL_Z)
	return Rect2(Vector2(cell) * s, Vector2(s, s))


static func children(cell: Vector2i) -> Array[Vector2i]:
	## The 4 zoom-13 tiles under a cell, in reading order.
	var x := cell.x * 2
	var y := cell.y * 2
	return [Vector2i(x, y), Vector2i(x + 1, y), Vector2i(x, y + 1), Vector2i(x + 1, y + 1)]


static func cell_km(cell: Vector2i) -> float:
	## Roughly how wide the cell is on the ground, for "about N km".
	var r := cell_rect(cell)
	var lat := world_to_lonlat(r.get_center()).y
	return EARTH_KM * cos(deg_to_rad(lat)) * r.size.x
