class_name SaveFile
extends RefCounted
## Saved games on disk: one made by the player, one made automatically every turn.

const DIR := "user://saves"


static func write(slot: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	# write beside the old file first, so that a crash cannot destroy it
	var tmp := "%s/%s.tmp" % [DIR, slot]
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	var good := f.store_string(JSON.stringify(data))
	f.close()
	if not good or read_file(tmp).is_empty():      # a full disk must not cost the player the old file
		return false
	return DirAccess.rename_absolute(tmp, "%s/%s.json" % [DIR, slot]) == OK


static func exists(slot: String) -> bool:
	return FileAccess.file_exists("%s/%s.json" % [DIR, slot])


## The slot that was written last, "" if there is none. A file that cannot be read does not hide an older good one.
static func newest() -> String:
	var best := ""
	var when := 0
	for slot in ["auto", "manual"]:
		var p := "%s/%s.json" % [DIR, slot]
		if exists(slot) and FileAccess.get_modified_time(p) > when and not read(slot).is_empty():
			when = FileAccess.get_modified_time(p)
			best = slot
	return best


static func read(slot: String) -> Dictionary:
	return read_file("%s/%s.json" % [DIR, slot])


static func read_file(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	return d if d is Dictionary else {}
