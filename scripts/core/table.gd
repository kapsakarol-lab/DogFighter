class_name Table
extends RefCounted
# Reads a spreadsheet (.csv) from data/ into a list of rows. Each row is a
# dictionary keyed by the column heading, so columns can be reordered freely.
# Numbers become numbers; everything else stays text. Rows starting with # are notes.

static var _cache: Dictionary = {}


static func rows(path: String) -> Array[Dictionary]:
	if _cache.has(path):
		return _cache[path]
	var result: Array[Dictionary] = []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Could not open spreadsheet %s" % path)
		return result
	var headings: PackedStringArray = file.get_csv_line()
	while not file.eof_reached():
		var cells: PackedStringArray = file.get_csv_line()
		if cells.size() < 2 or cells[0].begins_with("#"):
			continue
		var row: Dictionary = {}
		for i in headings.size():
			var text: String = cells[i].strip_edges() if i < cells.size() else ""
			row[headings[i].strip_edges()] = text.to_float() if text.is_valid_float() else text
		result.append(row)
	_cache[path] = result
	return result


static func find(path: String, id: String) -> Dictionary:
	for row in rows(path):
		if row["id"] == id:
			return row
	push_error("No row '%s' in %s" % [id, path])
	return {}


# "a|b|c" -> ["a", "b", "c"], and an empty cell -> []
static func list(cell: Variant) -> PackedStringArray:
	return str(cell).split("|", false)
