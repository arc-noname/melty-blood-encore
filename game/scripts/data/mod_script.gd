class_name ModScript
extends RefCounted
##

var mod: Mods.Mod

func start() -> void:
	pass

func stop() -> void:
	pass

func fight(_main: Main) -> void:
	pass

func before_tick(_main: Main) -> void:
	pass

func tick(_main: Main) -> void:
	pass

func frame(_main: Main) -> void:
	pass

func save_state() -> Variant:
	return null

func load_state(_s: Variant) -> void:
	pass

func path(name: String) -> String:
	return mod.dir + name
