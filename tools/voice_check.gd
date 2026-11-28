extends SceneTree
## Every voiced line in CampDialogue resolves to a clip through VoiceBank (by speaker + text).
## godot --headless --path . -s tools/voice_check.gd

func _initialize() -> void:
	var ok := 0
	var miss: Array[String] = []
	var total_len := 0.0
	for sc in CampDialogue.SCENES:
		var lines: Array = sc["lines"]
		for i in lines.size():
			var s := VoiceBank.stream_for(int(lines[i][0]), str(lines[i][1]))
			if s != null:
				ok += 1
				total_len += s.get_length()
			else:
				miss.append("%s_%02d" % [sc["id"], i])
	for f in CampDialogue.BARKS.size():
		var pools: Dictionary = CampDialogue.BARKS[f]
		for key in pools:
			for t in pools[key]:
				if VoiceBank.stream_for(f, str(t)) != null:
					ok += 1
				else:
					miss.append("bark_%d_%s" % [f, key])
	var ep := 0
	for k in 5:
		if VoiceBank.stream_by_id("epilogue_%02d" % k) != null:
			ep += 1
	print("VOICE CHECK: %d voiced, %d missing %s, scenes %.0f s of speech, epilogue %d/5" % [ok, miss.size(), str(miss), total_len, ep])
	quit()
