extends RefCounted
## Zwalnia skonczona gre. Sygnaly trzymaja funkcje, funkcje trzymaja gre, a gra trzyma sygnaly,
## wiec bez rozlaczenia cala partia razem z mapa zostalaby w pamieci na zawsze.


static func all(objects: Array) -> void:
	var left := objects.duplicate()
	var seen := {}
	while not left.is_empty():
		var o = left.pop_back()
		if not o is RefCounted or o.get_script() == null or seen.has(o):
			continue
		seen[o] = true
		for s in o.get_signal_list():
			for c in o.get_signal_connection_list(s.name):
				o.disconnect(s.name, c.callable)
		for p in o.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.type in [TYPE_OBJECT, TYPE_NIL]:
				left.append(o.get(p.name))
	for o in seen:
		for p in o.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				if p.type == TYPE_CALLABLE:
					o.set(p.name, Callable())
				elif p.type in [TYPE_OBJECT, TYPE_NIL] and seen.has(o.get(p.name)):
					o.set(p.name, null)
	seen.clear()
