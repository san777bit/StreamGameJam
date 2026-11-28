extends SceneTree
## Dumps every line that gets a voice to data/voice_lines.json:
##   [{"id": "s0_tea_02", "speaker": 2, "text": "..."}, ...]
## Scene lines: "<scene id>_<line index 2 digits>"; barks: "bark_<friend>_<pool>_<index 2 digits>".
## The game finds the clip by the same id (VoiceBank.id_for_scene / id_for_bark).
## godot --headless --path . -s tools/dump_voice_lines.gd

func _initialize() -> void:
	var out: Array = []
	for sc in CampDialogue.SCENES:
		var lines: Array = sc["lines"]
		for i in lines.size():
			var ln: Array = lines[i]
			out.append({"id": "%s_%02d" % [sc["id"], i], "speaker": int(ln[0]), "text": str(ln[1])})
	for f in CampDialogue.BARKS.size():
		var pools: Dictionary = CampDialogue.BARKS[f]
		for key in pools:
			var arr: Array = pools[key]
			for i in arr.size():
				out.append({"id": "bark_%d_%s_%02d" % [f, key, i], "speaker": f, "text": str(arr[i])})
	var fa := FileAccess.open("res://data/voice_lines.json", FileAccess.WRITE)
	fa.store_string(JSON.stringify(out, "  "))
	fa.close()
	var chars := {}
	for e in out:
		chars[e["speaker"]] = int(chars.get(e["speaker"], 0)) + str(e["text"]).length()
	print("voice lines: ", out.size(), " chars by speaker: ", chars)
	quit()
