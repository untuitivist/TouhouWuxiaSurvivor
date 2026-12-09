class_name ArtResolver
extends RefCounted

## Hot-swappable asset loader adhering strictly to docs/ART_SLOTS.md.
## Allows the separate art conversation to drop sprites/tiles/icons/portraits into assets/
## with zero code changes; missing paths cleanly return null for procedural ink fallbacks.

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


static func load_texture(path: String) -> Texture2D:
	var cleaned := path.strip_edges()
	if cleaned == "":
		return null
	if _cache.has(cleaned):
		return _cache[cleaned] as Texture2D
	if ResourceLoader.exists(cleaned):
		var tex := load(cleaned) as Texture2D
		_cache[cleaned] = tex
		return tex
	_cache[cleaned] = null
	return null
