extends SceneTree

func _init() -> void:
	var text := "Godot Engine\n\n" + Engine.get_license_text() + "\n\n"
	text += "Third-party components included in the Godot engine:\n\n"
	text += JSON.stringify(Engine.get_copyright_info(), "\t") + "\n\n"
	text += "License texts:\n\n"
	var licenses := Engine.get_license_info()
	for name_id in licenses:
		text += str(name_id) + "\n\n" + str(licenses[name_id]) + "\n\n"
	var file := FileAccess.open("res://../reports/run1/THIRD_PARTY_NOTICES.txt", FileAccess.WRITE)
	file.store_string(text)
	file.close()
	quit()
