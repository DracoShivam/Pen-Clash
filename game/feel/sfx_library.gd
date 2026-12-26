class_name SfxLibrary
extends Resource
## Every sound and song in the game, by name (data/feel/sfx_library.tres).
## To add one: drop a wav into assets/audio/, add an entry here, use its id.

@export var entries: Array[SfxEntry] = []

var _by_id: Dictionary[StringName, SfxEntry] = {}


## The entry with this id, or null.
func find(id: StringName) -> SfxEntry:
	if _by_id.size() != entries.size():
		_by_id.clear()
		for entry in entries:
			_by_id[entry.id] = entry
	return _by_id.get(id)
